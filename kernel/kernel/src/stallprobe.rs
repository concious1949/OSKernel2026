//! BuildStorm stall probe (diagnostic only, `stallprobe` feature).
//!
//! Attributes the systematic ax-posix-api build stall: every task's in-flight
//! syscall is recorded in a lock-free per-task u64, and the pipe lifecycle
//! (create/close) in a bounded log, so a heartbeat dump can answer who holds
//! the cargo jobserver pipe write ends and what each holder is blocked on.
//! The dump path uses only try_lock and one-shot output (C243-20 rule).
//! Never compiled into an official candidate (feature off).

use alloc::{collections::VecDeque, string::{String, ToString}, sync::Arc, vec::Vec};
use core::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use executor::AsyncTask;
use fs::file::File;
use fs::pipe::{PipeReceiver, PipeSender};
use libc_types::poll::PollFd;
use polyhal_trap::trapframe::{TrapFrame, TrapFrameArgs};
use sync::Mutex;
use syscalls::Errno;

use crate::tasks::UserTask;

/// Sentinel: no syscall is in flight for this task.
pub const SYS_NONE: u64 = u64::MAX;

/// Pack (call_id, arg0, arg1) into one u64: [call_id:16][arg0:24][arg1:24].
#[inline]
pub fn pack_syscall(call_id: usize, arg0: usize, arg1: usize) -> u64 {
    ((call_id as u64 & 0xFFFF) << 48)
        | ((arg0 as u64 & 0xFF_FFFF) << 24)
        | (arg1 as u64 & 0xFF_FFFF)
}

/// Pipe lifecycle events; bounded so the dump stays cheap and complete
/// enough to attribute token-pipe ownership at the stall.
const PIPE_LOG_CAP: usize = 4096;

pub enum PipeEv {
    Create { pid: usize, rx: usize, tx: usize },
    Close { pid: usize, fd: usize },
}

static PIPE_LOG: Mutex<VecDeque<PipeEv>> = Mutex::new(VecDeque::new());

pub fn record_pipe_create(pid: usize, rx: usize, tx: usize) {
    push(PipeEv::Create { pid, rx, tx });
}

pub fn record_pipe_close(pid: usize, fd: usize) {
    push(PipeEv::Close { pid, fd });
}

fn push(ev: PipeEv) {
    let mut log = PIPE_LOG.lock();
    if log.len() >= PIPE_LOG_CAP {
        log.pop_front();
    }
    log.push_back(ev);
}

/// C15 branch-4 probe: ANY write error that reaches userspace, with the
/// fd's file type + NONBLOCK flag in `ctx`.  A blocking pipe fd should
/// never produce one (EWOULDBLOCK becomes Pending; there is no EPIPE in
/// the current implementation), so ANY hit is the rustc-assertion-abort
/// mechanism or a new class.  Bounded, prints immediately (the abort is
/// instantaneous, a heartbeat dump would miss it).
const PIPE_WRITE_ERR_CAP: u32 = 16;
static PIPE_WRITE_ERR_N: AtomicU32 = AtomicU32::new(0);

pub fn log_write_err(pid: usize, fd: usize, err: Errno, ctx: &str, count: usize) {
    let n = PIPE_WRITE_ERR_N.fetch_add(1, Ordering::Relaxed);
    if n < PIPE_WRITE_ERR_CAP {
        println!(
            "[stallprobe] write-err pid={} fd={} err={:?} count={} ctx={}",
            pid, fd, err, count, ctx
        );
    }
}

/// Extended one-shot write-error record WITH the failing file's identity —
/// the LA second-pass `output.write` EPERM class (captured 2026-08-16:
/// `write-err pid=419 fd=24 err=EPERM count=8 ctx=write:async ft=None`;
/// the file-type query itself failed, so the path + flags + aliases are
/// the last missing datums).  Prints pid/tid/fd/errno/count/file_type/
/// flags_bits/offset/path plus a bounded list of the current process's fd
/// aliases sharing this File's Arc (the same table entry / a dup reference)
/// or its inner object (a dup with separate flags+offset — the fd-flag
/// divergence class).  Task context only (may allocate); bounded like
/// `log_write_err`.
pub fn log_write_err_file(
    pid: usize,
    tid: usize,
    fd: usize,
    err: Errno,
    ctx: &str,
    count: usize,
    file: &Arc<File>,
    task: &UserTask,
) {
    let n = PIPE_WRITE_ERR_N.fetch_add(1, Ordering::Relaxed);
    if n >= PIPE_WRITE_ERR_CAP {
        return;
    }
    let flags_bits = file.flags.try_lock().map(|f| f.bits()).unwrap_or(usize::MAX);
    let offset = file.offset.try_lock().map(|o| *o).unwrap_or(usize::MAX);
    println!(
        "[stallprobe] write-err pid={} tid={} fd={} err={:?} count={} ctx={} ft={:?} flags_bits={:#x} offset={} path={}",
        pid,
        tid,
        fd,
        err,
        count,
        ctx,
        file.file_type().ok(),
        flags_bits,
        offset,
        file.path(),
    );
    let Some(pcb) = task.pcb.try_lock() else {
        println!("[stallprobe]   aliases: pcb busy; skip");
        return;
    };
    let mut same_arc = Vec::new();
    let mut same_inner = Vec::new();
    for (i, entry) in pcb.fd_table.iter().enumerate() {
        if i == fd {
            continue;
        }
        let Some(f) = entry else { continue };
        if Arc::ptr_eq(f, file) {
            same_arc.push(i);
        } else if Arc::ptr_eq(&f.inner, &file.inner) {
            same_inner.push(i);
        }
    }
    println!(
        "[stallprobe]   aliases fd={} same_arc={:?} same_inner={:?}",
        fd,
        &same_arc[..same_arc.len().min(8)],
        &same_inner[..same_inner.len().min(8)],
    );
    // C16 fd-identity capture: dump the whole fd table (bounded to the
    // first 32 slots) so the failing fd's type is visible even when the
    // probe could not record its creation (pipe2/socketpair/eventfd/
    // epoll do not go through openat).
    let mut dump = String::new();
    for (i, entry) in pcb.fd_table.iter().enumerate().take(32) {
        let Some(f) = entry else { continue };
        let fbits = f.flags.try_lock().map(|g| g.bits()).unwrap_or(usize::MAX);
        let fty = f.file_type().ok().map(|t| format!("{:?}", t)).unwrap_or_else(|| String::from("None"));
        dump.push_str(&format!(" {}={}/{:x}/{}", i, fty, fbits, f.path()));
    }
    println!("[stallprobe]   fdtable:{}", dump);
}

/// SIGSEGV deliveries (bounded); records pc/fault_addr/sp per delivery so a
/// rustc SIGSEGV storm can be attributed (stack overflow vs bad address).
pub struct SegvEv {
    task_id: usize,
    pc: usize,
    fault_addr: usize,
    sp: usize,
}

const SEGV_LOG_CAP: usize = 64;
static SEGV_LOG: Mutex<VecDeque<SegvEv>> = Mutex::new(VecDeque::new());

pub fn record_segv(task_id: usize, pc: usize, fault_addr: usize, sp: usize) {
    let mut log = SEGV_LOG.lock();
    if log.len() >= SEGV_LOG_CAP {
        log.pop_front();
    }
    log.push_back(SegvEv {
        task_id,
        pc,
        fault_addr,
        sp,
    });
}

/// statx paths (bounded); the stalled rustc alternates statx<->idle, and
/// the path reveals which file the wait chain depends on.
pub struct StatxEv {
    pid: usize,
    path: String,
}

const STATX_LOG_CAP: usize = 64;
static STATX_LOG: Mutex<VecDeque<StatxEv>> = Mutex::new(VecDeque::new());

pub fn record_statx(pid: usize, path: &str) {
    let mut log = STATX_LOG.lock();
    if log.len() >= STATX_LOG_CAP {
        log.pop_front();
    }
    log.push_back(StatxEv {
        pid,
        path: String::from(path),
    });
}

/// Last ppoll fd sets (bounded); the cargo jobserver waits on ppoll with a
/// 2-fd set, and the fd numbers identify what event the stall waits on.
pub struct PpollEv {
    pid: usize,
    fds: [i32; 4],
    nfds: usize,
}

const PPOLL_LOG_CAP: usize = 256;
static PPOLL_LOG: Mutex<VecDeque<PpollEv>> = Mutex::new(VecDeque::new());

pub fn record_ppoll(pid: usize, nfds: usize, fds: &[PollFd]) {
    let mut fds4 = [0i32; 4];
    for (i, f) in fds.iter().take(4).enumerate() {
        fds4[i] = f.fd as i32;
    }
    let mut log = PPOLL_LOG.lock();
    if log.len() >= PPOLL_LOG_CAP {
        log.pop_front();
    }
    log.push_back(PpollEv {
        pid,
        fds: fds4,
        nfds,
    });
}

/// Dump once per 4th initproc heartbeat (120 s) while the probe is enabled.
pub fn heartbeat_dump(elapsed_s: u64, heartbeat: u64) {
    if heartbeat % 4 != 0 {
        return;
    }
    dump(elapsed_s);
}

/// C9 kernel-side freeze detector: the user-level heartbeat stops when the
/// initproc joins the wait chain, so the timer hook below catches it.
static LAST_HEARTBEAT_S: AtomicU64 = AtomicU64::new(0);
static FREEZE_DUMPED: AtomicBool = AtomicBool::new(false);

pub fn note_heartbeat(elapsed_s: u64) {
    LAST_HEARTBEAT_S.store(elapsed_s, Ordering::Relaxed);
}

/// Called from the timer IRQ (stallprobe feature only). If the initproc
/// heartbeat has been silent for >= 60 s, dump the frozen task state once.
/// The IRQ path is ZERO-ALLOCATION and never calls `current_task()` —
/// 2026-08-16 182906Z: that unwrap PANICKED on an empty slot from the IRQ
/// path, self-triggering the capture (a probe artifact, not a production
/// empty-slot panic).  The interrupted hart's slot class + trapframe are
/// recorded instead; try_locks avoid the interrupted-task deadlock.
pub fn freeze_check(now_s: u64, cx: &TrapFrame) {
    if FREEZE_DUMPED.load(Ordering::Relaxed) {
        return;
    }
    // C13: a wedge can strike before the first initproc heartbeat (the
    // cagent-sh exit wedge spins the poll inside the first 30 s of the
    // first group), leaving `last == 0` forever.  Treat that as frozen
    // too once the kernel has been up >= 60 s.
    let last = LAST_HEARTBEAT_S.load(Ordering::Relaxed);
    if now_s < 60 {
        return;
    }
    if last != 0 && now_s.saturating_sub(last) < 60 {
        return;
    }
    FREEZE_DUMPED.store(true, Ordering::Relaxed);
    println!(
        "[stallprobe] KERNEL-FREEZE-DETECTED last_heartbeat={}s now={}s",
        last, now_s
    );
    // No current_task() from the IRQ path; the allocation-free slot
    // snapshot + the interrupted hart's own trapframe stand in.
    let slot = executor::current_task_slot_snapshot();
    println!(
        "[stallprobe]   hart={} slot={:?} from_user={} sepc={:#x} sp={:#x}",
        polyhal::hart_id(),
        slot,
        cx.from_user(),
        cx[TrapFrameArgs::SEPC],
        cx[TrapFrameArgs::SP],
    );
    // Task-state dump: allocation-free columns only (pid/tid/sys/exit/
    // sig_pending).  The rich exe/pipes columns are heartbeat-dump-only
    // (they allocate).  Runs even when the slot is Empty — the frozen
    // wait chain is in TASK_MAP, not the slots.
    let Some(map) = executor::TASK_MAP.try_lock() else {
        println!("[stallprobe]   TASK_MAP busy; skip");
        return;
    };
    for (_, weak) in map.iter() {
        let Some(task) = weak.upgrade() else { continue };
        let Ok(ut) = task.downcast_arc::<UserTask>() else {
            continue;
        };
        let cur = ut.cur_syscall.load(Ordering::Relaxed);
        // signal-state diagnostic (sigpp-la stall triage, 2026-08-10):
        // the same is_empty(None) predicate the ppoll EINTR check uses —
        // false means a signal (e.g. SIGCHLD) is pending for the task.
        let sig_pending = ut.tcb.try_read().map(|t| t.signal.is_empty(None));
        let exit = ut.pcb.try_lock().and_then(|p| p.exit_code);
        if cur == SYS_NONE {
            println!(
                "[stallprobe]   pid={} tid={} sys=none exit={:?} sig_pending_empty={:?}",
                ut.process_id, ut.task_id, exit, sig_pending,
            );
        } else {
            println!(
                "[stallprobe]   pid={} tid={} sys={} a0={} a1={} exit={:?} sig_pending_empty={:?}",
                ut.process_id,
                ut.task_id,
                cur >> 48,
                (cur >> 24) & 0xFF_FFFF,
                cur & 0xFF_FFFF,
                exit,
                sig_pending,
            );
        }
    }
}

pub fn dump(elapsed_s: u64) {
    let (q_avail, q_ids, core_ids) = executor::diagnostic_snapshot();
    println!(
        "[stallprobe] t={}s queue_available={} queue_ids={:?} cores={:?}",
        elapsed_s, q_avail, q_ids, core_ids
    );
    let Some(map) = executor::TASK_MAP.try_lock() else {
        println!("[stallprobe]   TASK_MAP busy; skip");
        return;
    };
    for (_, weak) in map.iter() {
        let Some(task) = weak.upgrade() else { continue };
        let Ok(ut) = task.downcast_arc::<UserTask>() else {
            continue;
        };
        let cur = ut.cur_syscall.load(Ordering::Relaxed);
        let (exe, exit, pipes) = match ut.pcb.try_lock() {
            Some(pcb) => {
                let mut pipes = Vec::new();
                for (fd, entry) in pcb.fd_table.iter().enumerate() {
                    if let Some(file) = entry {
                        if file.inner.clone().downcast_arc::<PipeSender>().is_ok() {
                            pipes.push((fd, "tx"));
                        } else if file.inner.clone().downcast_arc::<PipeReceiver>().is_ok() {
                            pipes.push((fd, "rx"));
                        }
                    }
                }
                (pcb.exe_path.clone(), pcb.exit_code, pipes)
            }
            None => (String::new(), None, Vec::new()),
        };
        if cur == SYS_NONE {
            println!(
                "[stallprobe]   pid={} tid={} sys=- exit={:?} exe={}",
                ut.process_id,
                ut.task_id,
                exit,
                if exe.is_empty() { "-" } else { exe.as_str() }
            );
        } else {
            println!(
                "[stallprobe]   pid={} tid={} sys={} a0={} a1={} exit={:?} exe={}",
                ut.process_id,
                ut.task_id,
                cur >> 48,
                (cur >> 24) & 0xFF_FFFF,
                cur & 0xFF_FFFF,
                exit,
                if exe.is_empty() { "-" } else { exe.as_str() }
            );
        }
        if !pipes.is_empty() {
            let mut s = alloc::string::String::new();
            for (fd, kind) in &pipes {
                if !s.is_empty() {
                    s.push(' ');
                }
                s.push_str(&alloc::format!("{}={}", fd, kind));
            }
            println!("[stallprobe]   pid={} pipes: {}", ut.process_id, s);
        }
    }
    drop(map);
    println!("[stallprobe] statx paths:");
    if let Some(log) = STATX_LOG.try_lock() {
        for ev in log.iter().rev().take(8).rev() {
            println!("[stallprobe]   pid={} path={}", ev.pid, ev.path);
        }
    }
    println!("[stallprobe] segv deliveries:");
    if let Some(log) = SEGV_LOG.try_lock() {
        for ev in log.iter().rev().take(8).rev() {
            println!(
                "[stallprobe]   task={} pc={:#x} fault_addr={:#x} sp={:#x}",
                ev.task_id, ev.pc, ev.fault_addr, ev.sp
            );
        }
    }
    println!("[stallprobe] ppoll fds:");
    if let Some(log) = PPOLL_LOG.try_lock() {
        for ev in log.iter().rev().take(16).rev() {
            println!(
                "[stallprobe]   pid={} nfds={} fds=[{},{},{},{}]",
                ev.pid, ev.nfds, ev.fds[0], ev.fds[1], ev.fds[2], ev.fds[3]
            );
        }
    }
    println!("[stallprobe] pipe events:");
    let Some(log) = PIPE_LOG.try_lock() else {
        println!("[stallprobe]   pipe log busy");
        return;
    };
    for ev in log.iter() {
        match ev {
            PipeEv::Create { pid, rx, tx } => {
                println!("[stallprobe]   create pid={} rx={} tx={}", pid, rx, tx)
            }
            PipeEv::Close { pid, fd } => {
                println!("[stallprobe]   close pid={} fd={}", pid, fd)
            }
        }
    }
}

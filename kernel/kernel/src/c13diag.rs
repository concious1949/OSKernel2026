//! C13 group-boundary snapshot diagnostics (feature `c13diag` only).
//!
//! NEVER enabled in an official candidate build.  Behavior-invariant:
//! bounded serial output through polyhal `println!`, no locks added to
//! I/O paths, no allocation in trap/IRQ context.  The only call sites are
//! in initproc's group dispatch (kernel context, initproc task), so a
//! small Vec for the snapshot is acceptable there.
//!
//! Snapshot content: TASK_MAP membership (id + exit state), TASK_QUEUE
//! ids, executor core slots (try_locks only — never blocks a hart), and
//! the last cagent group result line (passed in by the caller).  The
//! buddy heap FREE-RANGE / FREE-REPEAT checks live in the runtime crate
//! under `c11diag`; execslotdiag captures RV empty-slot traps.  All three
//! features are enabled together in the C13 diag build.

use alloc::{format, string::String, string::ToString, vec::Vec};
use core::fmt::Write as _;
use executor::{diagnostic_snapshot, task::TaskType, TASK_MAP};

/// Print one bounded group-boundary snapshot.
///
/// `phase` is a short label the caller composes, e.g.
/// "cagent-after-script-exit", "cagent-after-kill-all", "next-group-before".
/// Uses `diagnostic_snapshot`'s try_locks for the queue and core slots so
/// this never blocks a hart; TASK_MAP is taken with a normal lock (initproc
/// context only).
pub fn group_boundary(phase: &str) {
    let (queue_available, queue_ids, _core_ids) = diagnostic_snapshot();
    let map: Vec<(usize, bool)> = TASK_MAP
        .lock()
        .iter()
        .filter_map(|(tid, task)| {
            let t = task.upgrade()?;
            // The initproc itself is a BlankKernelTask. Its exit_code()
            // intentionally remains unreachable, so only inspect user-task
            // lifecycle state here.
            if t.get_task_type() == TaskType::BlankKernel {
                return None;
            }
            Some((*tid, t.exit_code().is_some()))
        })
        .collect();
    let exited = map.iter().filter(|(_, e)| *e).count();
    let ids: String = map
        .iter()
        .map(|(tid, e)| {
            if *e {
                format!("{tid}*")
            } else {
                format!("{tid}")
            }
        })
        .collect::<Vec<_>>()
        .join(",");
    println!(
        "[C13S] boundary={} map={} exited={} queue_avail={} queue=[{}] ids=[{}]",
        phase,
        map.len(),
        exited,
        queue_available,
        queue_ids
            .iter()
            .map(|id| id.to_string())
            .collect::<Vec<_>>()
            .join(","),
        ids
    );
}

/// C13 wedge probe: bounded raw-console marker when the script task's pcb
/// spin lock is busy at the command poll.
///
/// `command_in_dir` polls `task.exit_code()` -> `pcb.lock()` (spin) every
/// iteration.  The cagent-sh exit wedge (C12 `…055322Z` / C13 dma-bounce-rv
/// 2x) shows the script printing its own END and then the poll never
/// producing another heartbeat — consistent with initproc spinning on the
/// script task's pcb held by a task blocked in a syscall.  This probe
/// reports (bounded) when that lock is busy, and falls through so the poll
/// proceeds exactly as production.  The marker writes straight to the UART
/// without the console spin lock, so it prints even if the console lock is
/// the contended one.
pub fn command_pcb_busy(
    script_task: Option<&crate::tasks::UserTask>,
    limit: u32,
    busy_count: &mut u32,
) {
    let Some(ut) = script_task else {
        return;
    };
    if ut.pcb.try_lock().is_some() {
        return;
    }
    if *busy_count >= limit {
        return;
    }
    *busy_count += 1;
    #[cfg(feature = "stallprobe")]
    let sys = ut.cur_syscall.load(core::sync::atomic::Ordering::Relaxed);
    #[cfg(feature = "stallprobe")]
    let sys_txt = if sys == crate::stallprobe::SYS_NONE {
        alloc::string::String::from("-")
    } else {
        alloc::format!("{}", (sys >> 48) & 0xffff)
    };
    #[cfg(not(feature = "stallprobe"))]
    let sys_txt = alloc::string::String::new();
    let _ = write!(
        polyhal::debug_console::DebugConsole,
        "[C13W] script-task={} pcb-busy #{} sys={}\n",
        ut.task_id,
        *busy_count,
        sys_txt
    );
}

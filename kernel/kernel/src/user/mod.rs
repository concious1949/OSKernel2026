use crate::tasks::exec::loader_trace_enabled;
use crate::tasks::UserTaskControlFlow;
use crate::tasks::{MapTrack, MemType, UserTask};
use alloc::sync::Arc;
use core::sync::atomic::{AtomicBool, Ordering};
use devices::PAGE_SIZE;
use executor::{yield_now, AsyncTask, TaskId};
use libc_types::internal::SigAction;
use libc_types::signal::{PendingSignalInfo, SignalNum, ILL_ILLOPC, SEGV_ACCERR, SEGV_MAPERR};
use log::debug;
use polyhal::timer::get_ticks;
use polyhal::{MappingFlags, PhysAddr, VirtAddr};
use polyhal_trap::trap::{run_user_task, EscapeReason};
use polyhal_trap::trapframe::{TrapFrame, TrapFrameArgs};
use runtime::frame::{FrameReleaseClass, frame_alloc};

pub mod entry;
pub mod signal;
pub mod socket_pair;

static FIRST_LOADER_FAULT_RECORDED: AtomicBool = AtomicBool::new(false);

pub struct UserTaskContainer {
    pub task: Arc<UserTask>,
    pub tid: TaskId,
}

#[cfg(target_arch = "loongarch64")]
fn read_fault_csrs() -> (usize, usize, usize) {
    let estat: usize;
    let era: usize;
    let badv: usize;
    unsafe {
        core::arch::asm!("csrrd {0}, 0x5", out(reg) estat, options(nomem, nostack));
        core::arch::asm!("csrrd {0}, 0x6", out(reg) era, options(nomem, nostack));
        core::arch::asm!("csrrd {0}, 0x7", out(reg) badv, options(nomem, nostack));
    }
    (estat, era, badv)
}

#[cfg(not(target_arch = "loongarch64"))]
fn read_fault_csrs() -> (usize, usize, usize) {
    (0, 0, 0)
}

/// Copy on write.
/// call this function when trigger store/instruction page fault.
/// copy page or remap page.
pub fn user_cow_int(
    task: Arc<UserTask>,
    cx_ref: &mut TrapFrame,
    vaddr: VirtAddr,
    required: MappingFlags,
) {
    let page = vaddr.floor();
    let is_private_write = {
        let pcb = task.pcb.lock();
        // C10c: binary search with a linear fallback — the areas are not
        // strictly sorted (the stack area is created at task creation ahead
        // of the lower exec mappings), and the linear find made the round-2
        // fault storm scan ~254K areas per fault.
        let first = {
            let pp = pcb
                .memset
                .partition_point(|area| area.start + area.len <= page.raw());
            if pcb
                .memset
                .get(pp)
                .is_some_and(|a| a.contains(page.raw()))
            {
                pp
            } else {
                pcb.memset
                    .iter()
                    .position(|a| a.contains(page.raw()))
                    .unwrap_or(usize::MAX)
            }
        };
        pcb.memset
            .get(first)
            .filter(|area| area.contains(page.raw()))
            .is_some_and(|area| {
                required == MappingFlags::W
                    && area.flags().contains(MappingFlags::U | MappingFlags::W)
                    && !matches!(area.mtype(), MemType::Shared | MemType::ShareFile)
            })
    };

    if is_private_write && task.resolve_cow_write(page).is_ok() {
        #[cfg(target_arch = "loongarch64")]
        {
            polyhal::pagetable::TLB::flush_vaddr(page);
            polyhal::pagetable::TLB::flush_user();
        }
        return;
    }

    let resolved: Result<(PhysAddr, MappingFlags), syscalls::Errno> = (|| {
        let mut pcb = task.pcb.lock();
        // C10c: binary search with a linear fallback (see is_private_write).
        let first = {
            let pp = pcb
                .memset
                .partition_point(|area| area.start + area.len <= page.raw());
            if pcb
                .memset
                .get(pp)
                .is_some_and(|a| a.contains(page.raw()))
            {
                pp
            } else {
                let pos = pcb.memset.iter().position(|a| a.contains(page.raw()));
                pos.ok_or(syscalls::Errno::EFAULT)?
            }
        };
        let area = &mut pcb.memset[first];
        if !area.flags().contains(MappingFlags::U | required) {
            return Err(syscalls::Errno::EFAULT);
        }

        let paddr = if let Some(tracker) = area.mtrackers.get(&page.raw()) {
            tracker.tracker.0
        } else {
            let tracker = match frame_alloc() {
                Some(f) => Arc::new(f.with_release_class(FrameReleaseClass::UserFault)),
                None => return Err(syscalls::Errno::ENOMEM),
            };
            tracker.clear();
            if let Some(file) = area.file() {
                let offset = page.raw() + area.file_offset() - area.start;
                file.readat(offset, tracker.0.slice_mut_with_len(PAGE_SIZE))?;
            }
            let paddr = tracker.0;
            area.tracker_insert(MapTrack {
                vaddr: page,
                tracker,
            });
            paddr
        };
        Ok((paddr, area.flags()))
    })();

    if let Ok((paddr, flags)) = resolved {
        task.map(paddr, page, flags);
        #[cfg(target_arch = "loongarch64")]
        {
            polyhal::pagetable::TLB::flush_vaddr(page);
            polyhal::pagetable::TLB::flush_user();
        }
    } else {
        // Diagnose the C5 rustc SIGSEGV storm: print the first few
        // deliveries unconditionally (mirrors the [SIGILL] record).
        {
            use core::sync::atomic::AtomicUsize;
            static SIGSEGV_PRINTED: AtomicUsize = AtomicUsize::new(0);
            if SIGSEGV_PRINTED.fetch_add(1, Ordering::Relaxed) < 8 {
                let exe = task.pcb.lock().exe_path.clone();
                println!(
                    "[SIGSEGV] task={} exe={} pc={:#x} fault_addr={:#x} sp={:#x}",
                    task.get_task_id(),
                    exe,
                    cx_ref[TrapFrameArgs::SEPC],
                    vaddr.raw(),
                    cx_ref[TrapFrameArgs::SP],
                );
            }
        }
        if loader_trace_enabled() {
            let exe = task.pcb.lock().exe_path.clone();
            println!(
                "[SIGSEGV] task={} exe={} pc={:#x} fault_addr={:#x} sp={:#x}",
                task.get_task_id(),
                exe,
                cx_ref[TrapFrameArgs::SEPC],
                vaddr.raw(),
                cx_ref[TrapFrameArgs::SP],
            );
            if FIRST_LOADER_FAULT_RECORDED
                .compare_exchange(false, true, Ordering::AcqRel, Ordering::Acquire)
                .is_ok()
            {
                let (estat, era, badv) = read_fault_csrs();
                let ecode = (estat >> 16) & 0x3f;
                let esubcode = (estat >> 22) & 0x1ff;
                let raw_pte = task.page_table.get_raw_pte(page);
                let translated = task.page_table.translate(page);
                let pcb = task.pcb.lock();
                let area = pcb.memset.iter().find(|area| area.contains(page.raw()));
                if let Some(area) = area {
                    let reason = if area.flags().contains(MappingFlags::U | required) {
                        "resolve-or-allocation-failed"
                    } else {
                        "vma-permission-denied"
                    };
                    let tracker = area.mtrackers.get(&page.raw());
                    let file_present = area.file().is_some();
                    let file_offset = page.raw() + area.file_offset() - area.start;
                    println!(
                        "[first-fault] reason={} task={} pid={} exe={} required={:?} \
                         ecode={:#x} esubcode={:#x} estat={:#x} era={:#x} badv={:#x} \
                         pc={:#x} sp={:#x} fault_va={:#x} page={:#x} raw_pte={:#x} \
                         translated={:?} vma=[{:#x},{:#x}) vma_flags={:?} mtype={:?} \
                         file_present={} file_offset={:#x} tracker_present={} tracker_count={}",
                        reason,
                        task.get_task_id(),
                        task.process_id,
                        pcb.exe_path,
                        required,
                        ecode,
                        esubcode,
                        estat,
                        era,
                        badv,
                        cx_ref[TrapFrameArgs::SEPC],
                        cx_ref[TrapFrameArgs::SP],
                        vaddr.raw(),
                        page.raw(),
                        raw_pte,
                        translated,
                        area.start,
                        area.start + area.len,
                        area.flags(),
                        area.mtype(),
                        file_present,
                        file_offset,
                        tracker.is_some(),
                        area.mtrackers.len(),
                    );
                } else {
                    println!(
                        "[first-fault] reason=vma-missing task={} pid={} exe={} required={:?} \
                         ecode={:#x} esubcode={:#x} estat={:#x} era={:#x} badv={:#x} \
                         pc={:#x} sp={:#x} fault_va={:#x} page={:#x} raw_pte={:#x} \
                         translated={:?}",
                        task.get_task_id(),
                        task.process_id,
                        pcb.exe_path,
                        required,
                        ecode,
                        esubcode,
                        estat,
                        era,
                        badv,
                        cx_ref[TrapFrameArgs::SEPC],
                        cx_ref[TrapFrameArgs::SP],
                        vaddr.raw(),
                        page.raw(),
                        raw_pte,
                        translated,
                    );
                }
            }
        }
        #[cfg(feature = "stallprobe")]
        crate::stallprobe::record_segv(
            task.get_task_id(),
            cx_ref[TrapFrameArgs::SEPC],
            vaddr.raw(),
            cx_ref[TrapFrameArgs::SP],
        );
        // Carry si_code/si_addr to the pending SIGSEGV: VMA present but
        // resolution failed (permission/COW/ENOMEM) -> SEGV_ACCERR, else
        // no mapping -> SEGV_MAPERR (mirrors Linux).
        let accerr = task
            .pcb
            .lock()
            .memset
            .iter()
            .any(|area| area.contains(page.raw()));
        {
            let mut tcb = task.tcb.write();
            tcb.signal.insert(SignalNum::SEGV);
            tcb.pending_siginfo = Some(PendingSignalInfo {
                signo: SignalNum::SEGV.num() as u8,
                code: if accerr { SEGV_ACCERR } else { SEGV_MAPERR },
                addr: vaddr.raw(),
                pid: 0,
                uid: 0,
            });
        }
        let sigaction = task.pcb.lock().sigaction[SignalNum::SEGV.num()].clone();
        if sigaction.handler == 0 || sigaction.handler == SigAction::SIG_DFL {
            task.exit_with_signal(SignalNum::SEGV.num());
        }
    }
}

impl UserTaskContainer {
    /// Handle user interrupt.
    pub async fn handle_syscall(&self, cx_ref: &mut TrapFrame) -> UserTaskControlFlow {
        let ustart = get_ticks();
        #[cfg(target_arch = "loongarch64")]
        {
            cx_ref.prmd = (cx_ref.prmd & !0b111) | 0b111;
        }
        let reason = run_user_task(cx_ref);
        self.task.check_wall_deadline();
        if self.task.exit_code().is_some() {
            return UserTaskControlFlow::Break;
        }
        if matches!(reason, EscapeReason::Timer) && self.task.wall_deadline_fired() {
            yield_now().await;
            return UserTaskControlFlow::Break;
        }
        if matches!(reason, EscapeReason::SysCall) {
            self.task
                .inner_map(|inner| inner.tms.utime += (get_ticks() - ustart) as u64);

            let sstart = get_ticks();

            cx_ref.syscall_ok();
            self.task.check_wall_deadline();
            if self.task.exit_code().is_some() {
                return UserTaskControlFlow::Break;
            }
            let result = self
                .syscall(cx_ref[TrapFrameArgs::SYSCALL], cx_ref.args())
                .await
                .map_or_else(|e| -e.into_raw() as isize, |x| x as isize)
                as usize;
            self.task.check_wall_deadline();
            if self.task.exit_code().is_some() {
                return UserTaskControlFlow::Break;
            }

            debug!(
                "[task {}] syscall result: {}",
                self.task.get_task_id(),
                result as isize
            );

            cx_ref[TrapFrameArgs::RET] = result;
            self.task
                .inner_map(|inner| inner.tms.stime += (get_ticks() - sstart) as u64);
        }

        // let trap_type = trap_pre_handle(cx_ref);
        // match trap_type {
        //     arch::TrapType::Time => {
        //         // debug!("time interrupt from user");
        //     }
        //     arch::TrapType::Unknown => {
        //         debug!("unknown trap: {:#x?}", cx_ref);
        //         panic!("");
        //     }
        //     arch::TrapType::SupervisorExternal => {
        //         get_int_device().try_handle_interrupt(u32::MAX);
        //     }
        // }
        UserTaskControlFlow::Continue
    }
}

pub fn task_ilegal(task: &Arc<UserTask>, fault_addr: usize) {
    let mut tcb = task.tcb.write();
    tcb.signal.insert(SignalNum::ILL);
    tcb.pending_siginfo = Some(PendingSignalInfo {
        signo: SignalNum::ILL.num() as u8,
        code: ILL_ILLOPC,
        addr: fault_addr,
        pid: 0,
        uid: 0,
    });
}

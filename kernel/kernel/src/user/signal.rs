use crate::syscall::types::signal::SignalUserContext;
use crate::tasks::current_user_task;
use crate::tasks::exec::loader_trace_enabled;
use core::mem::size_of;
use core::sync::atomic::{AtomicBool, Ordering};
use executor::AsyncTask;
use libc_types::internal::SigAction;
use libc_types::signal::{SigInfo, SigInfoPidUid, SignalNum, SIGINFO_BYTES, SI_USER};
use libc_types::types::SigMaskHow;
use log::debug;
use polyhal_trap::trapframe::TrapFrameArgs;

use super::UserTaskContainer;

static FIRST_SEGV_FRAME_RECORDED: AtomicBool = AtomicBool::new(false);

#[cfg(target_arch = "riscv64")]
const SIGNAL_RESTORER_CODE: [u8; 8] = [
    0x93, 0x08, 0xb0, 0x08, // li a7, 139
    0x73, 0x00, 0x00, 0x00, // ecall
];

#[cfg(target_arch = "loongarch64")]
const SIGNAL_RESTORER_CODE: [u8; 8] = [
    0x0b, 0x2c, 0x82, 0x03, // li.w $a7, 139
    0x00, 0x00, 0x2b, 0x00, // syscall 0
];

#[cfg(not(any(target_arch = "riscv64", target_arch = "loongarch64")))]
const SIGNAL_RESTORER_CODE: [u8; 0] = [];

#[cfg(target_arch = "riscv64")]
const SA_RESTORER: usize = 0x0400_0000;
/// SA_SIGINFO: deliver a real siginfo_t in a1.
const SA_SIGINFO: usize = 0x4;
/// SA_NODEFER: do not block the currently delivered signal in the handler.
const SA_NODEFER: usize = 0x4000_0000;

fn install_signal_restorer(sp: usize) -> usize {
    let restorer = sp + SIGINFO_BYTES + size_of::<SignalUserContext>();
    va!(restorer)
        .slice_mut_with_len(SIGNAL_RESTORER_CODE.len())
        .copy_from_slice(&SIGNAL_RESTORER_CODE);
    #[cfg(target_arch = "riscv64")]
    unsafe {
        core::arch::asm!("fence.i");
    }
    restorer
}

impl UserTaskContainer {
    pub async fn handle_signal(&self, signal: SignalNum) {
        debug!(
            "handle signal: {:?} task_id: {}",
            signal,
            self.task.get_task_id()
        );

        // get the signal action for the signal.
        let sigaction = self.task.pcb.lock().sigaction[signal.num()].clone();

        if sigaction.handler == SigAction::SIG_IGN {
            // ignore signal if the handler of is SIG_IGN(1)
            return;
        } else if sigaction.handler == 0 || sigaction.handler == SigAction::SIG_DFL {
            // if there doesn't have signal handler.
            // Then use default handler. Exit or do nothing.
            if matches!(signal, SignalNum::CANCEL | SignalNum::SEGV | SignalNum::ILL) {
                let task = current_user_task();
                if loader_trace_enabled() {
                    println!(
                        "[fatal signal] task={} signal={:?} pid={}",
                        task.get_task_id(),
                        signal,
                        task.process_id
                    );
                }
                task.exit_with_signal(signal.num());
            }
            return;
        }

        let cx_ref = self.task.force_cx_ref();
        let trace_frame = signal == SignalNum::SEGV
            && loader_trace_enabled()
            && FIRST_SEGV_FRAME_RECORDED
                .compare_exchange(false, true, Ordering::AcqRel, Ordering::Acquire)
                .is_ok();
        let old_sp = cx_ref[TrapFrameArgs::SP];
        let old_pc = cx_ref[TrapFrameArgs::SEPC];
        // store task_mask and context.
        // rt_sigframe layout (Linux convention): siginfo_t at sp (a1),
        // ucontext after it (a2 = sp + SIGINFO_BYTES), restorer stub above.
        // alloc space at stack and align with 16 bytes.
        let sp = (cx_ref[TrapFrameArgs::SP]
            - SIGINFO_BYTES
            - size_of::<SignalUserContext>()
            - SIGNAL_RESTORER_CODE.len())
            & !0xF;
        if trace_frame {
            println!(
                "[signal-frame-before] task={} signal={:?} old_pc={:#x} old_sp={:#x} \
                 frame_sp={:#x} frame_size={:#x} handler={:#x} flags={:#x} \
                 sa_siginfo={} action_restorer={:#x} action_mask={:?}",
                self.task.get_task_id(),
                signal,
                old_pc,
                old_sp,
                sp,
                size_of::<SignalUserContext>(),
                sigaction.handler,
                sigaction.flags,
                sigaction.flags & 0x4 != 0,
                sigaction.restorer,
                sigaction.mask,
            );
        }
        let cx = unsafe {
            ((sp + SIGINFO_BYTES) as *mut SignalUserContext)
                .as_mut()
                .unwrap()
        };
        #[cfg(target_arch = "riscv64")]
        let restorer = if sigaction.flags & SA_RESTORER != 0 && sigaction.restorer > 1 {
            sigaction.restorer
        } else {
            install_signal_restorer(sp)
        };
        #[cfg(not(target_arch = "riscv64"))]
        let restorer = match sigaction.restorer {
            0 | 1 => install_signal_restorer(sp),
            restorer => restorer,
        };

        // change task context to do the signal.
        let mut tcb = self.task.tcb.write();
        let old_mask = tcb.sigmask;
        let pending = tcb.pending_siginfo;
        cx.store_ctx(&cx_ref);
        // The frame keeps the OLD mask; sys_sigreturn restores it.
        cx.set_sig_mask(old_mask);

        // Build the on-stack siginfo_t (a1). Trap-generated signals carry
        // si_code/si_addr from the pending slot; kill/tkill carry
        // si_pid/si_uid; anything else degrades to SI_USER defaults.
        let mut info = SigInfo::empty();
        info.si_signo = signal.num() as i32;
        if let Some(p) = pending.filter(|p| p.signo as usize == signal.num()) {
            info.si_code = p.code;
            unsafe {
                if p.addr != 0 {
                    info.info.addr = p.addr;
                } else {
                    info.info.pid_uid = SigInfoPidUid {
                        pid: p.pid,
                        uid: p.uid,
                    };
                }
            }
            tcb.pending_siginfo = None;
        } else {
            info.si_code = SI_USER;
        }
        unsafe {
            (sp as *mut SigInfo).write(info);
        }

        // Handler mask: old mask | sa_mask | {current signal}, unless
        // SA_NODEFER keeps the current signal unblocked.
        let mut new_mask = old_mask;
        new_mask.handle(SigMaskHow::Block, &sigaction.mask);
        if sigaction.flags & SA_NODEFER == 0 {
            new_mask.insert(signal);
        }
        tcb.sigmask = new_mask;
        tcb.cx[TrapFrameArgs::SP] = sp;
        tcb.cx[TrapFrameArgs::SEPC] = sigaction.handler;
        tcb.cx[TrapFrameArgs::RA] = restorer;
        tcb.cx[TrapFrameArgs::ARG0] = signal.num();
        tcb.cx[TrapFrameArgs::ARG1] = if sigaction.flags & SA_SIGINFO != 0 {
            sp
        } else {
            0
        };
        tcb.cx[TrapFrameArgs::ARG2] = sp + SIGINFO_BYTES;
        if trace_frame {
            println!(
                "[signal-frame-after] task={} new_pc={:#x} new_sp={:#x} ra={:#x} \
                 arg0={:#x} arg1={:#x} arg2={:#x} new_mask={:?}",
                self.task.get_task_id(),
                tcb.cx[TrapFrameArgs::SEPC],
                tcb.cx[TrapFrameArgs::SP],
                tcb.cx[TrapFrameArgs::RA],
                tcb.cx[TrapFrameArgs::ARG0],
                tcb.cx[TrapFrameArgs::ARG1],
                tcb.cx[TrapFrameArgs::ARG2],
                tcb.sigmask,
            );
        }
        drop(tcb);
    }
}

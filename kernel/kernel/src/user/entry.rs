use alloc::boxed::Box;
use async_recursion::async_recursion;
use executor::{boot_page_table, yield_now, AsyncTask};
use futures_lite::future;
use libc_types::{internal::SigAction, signal::SignalNum, types::TimeVal};
use log::debug;
use polyhal::timer::current_time;
use polyhal_trap::trapframe::{TrapFrame, TrapFrameArgs};
use syscalls::Errno;

use crate::tasks::{current_user_task, UserTaskControlFlow};

use super::UserTaskContainer;

impl UserTaskContainer {
    pub fn check_thread_exit(&self) -> Option<usize> {
        self.task
            .exit_code()
            .or(self.task.tcb.read().thread_exit_code.map(|x| x as usize))
    }

    /// True when a pending unmasked signal would actually be delivered and
    /// thus must interrupt an in-flight blocking syscall: a caught handler
    /// (non-default, non-ignored) or a terminating default (the C7-era
    /// kernel exits on SEGV/ILL/CANCEL defaults). Ignored and no-op-default
    /// signals (e.g. the default SIGCHLD) must NOT interrupt — the wait4
    /// focused tests rely on the default SIGCHLD never EINTR-ing the wait.
    /// Non-consuming: the signal stays pending; the outer loop's
    /// check_signal consumes and installs it after the syscall is dropped.
    fn pending_interrupt_signal(&self) -> bool {
        let tcb = self.task.tcb.read();
        if tcb.signal.is_empty(Some(tcb.sigmask)) {
            return false;
        }
        let actions = self.task.pcb.lock().sigaction.clone();
        for n in 1..65usize {
            let Some(sig) = SignalNum::from_num(n) else {
                continue;
            };
            if !tcb.signal.contains(sig) || tcb.sigmask.contains(sig) {
                continue;
            }
            let handler = actions[sig.num()].handler;
            if handler != SigAction::SIG_DFL && handler != SigAction::SIG_IGN {
                return true;
            }
            if handler == SigAction::SIG_DFL
                && matches!(sig, SignalNum::CANCEL | SignalNum::SEGV | SignalNum::ILL)
            {
                return true;
            }
        }
        false
    }

    pub fn check_timer(&self) {
        let mut pcb = self.task.pcb.lock();
        let timer = &mut pcb.timer[0];
        if timer.next > timer.last {
            let now: TimeVal = current_time().into();
            if now >= timer.next {
                self.task.tcb.write().signal.insert(SignalNum::ALRM);
                timer.last = timer.next;
            }
        }
    }

    pub async fn check_signal(&self) {
        loop {
            let sig_mask = self.task.tcb.read().sigmask;
            let signal = self.task.tcb.read().signal.clone().pop_one(Some(sig_mask));
            if let Some(signal) = signal {
                debug!("mask: {:?}", sig_mask);
                self.handle_signal(signal).await;
                let mut tcb = self.task.tcb.write();
                tcb.signal.remove(signal);
                // check if it is a real time signal
                if let Some(index) = signal.real_time_index()
                    && tcb.signal_queue[index] > 0
                {
                    tcb.signal.insert(signal);
                    tcb.signal_queue[index] -= 1;
                }
            } else {
                break;
            }
        }
    }

    pub async fn entry_point(&mut self, cx_ref: &mut TrapFrame) {
        let mut times: i32 = 0;

        loop {
            self.check_timer();
            self.check_signal().await;

            // check for task exit status.
            if let Some(exit_code) = self.check_thread_exit() {
                debug!(
                    "program exit with code: {}  task_id: {}  with  inner",
                    exit_code,
                    self.task.get_task_id()
                );
                break;
            }

            let res = future::or(self.handle_syscall(cx_ref), async {
                loop {
                    // Detection only: while a syscall is in flight, a
                    // pending UNMASKED signal with a delivery that would DO
                    // something (a caught handler, or a terminating
                    // default) must interrupt the syscall (EINTR) but must
                    // NOT be consumed or have its handler installed here.
                    // Consuming it (the old check_signal call) starves the
                    // syscall's own EINTR check: ppoll sees an empty
                    // pending set and stays blocked while the handler can
                    // never run in user space (the sigpp-la hang). Ignored
                    // and no-op-default signals (e.g. the default SIGCHLD)
                    // must NOT interrupt the syscall (the wait4 tests).
                    // The syscall future is dropped via the Interrupted
                    // control flow; the outer loop's check_signal then
                    // installs the handler.
                    if self.pending_interrupt_signal() {
                        return UserTaskControlFlow::Interrupted;
                    }

                    if let Some(_exit_code) = self.check_thread_exit() {
                        return UserTaskControlFlow::Break;
                    }
                    self.check_timer();
                    yield_now().await;
                }
            });

            match res.await {
                UserTaskControlFlow::Break => break,
                UserTaskControlFlow::Interrupted => {
                    // The syscall's future was dropped mid-await; its
                    // result was never written. Report -EINTR so the user
                    // wrapper sees the interrupt, then fall through: the
                    // outer loop's check_signal installs the handler and
                    // the next run_user_task returns to user space where
                    // it runs.
                    cx_ref[TrapFrameArgs::RET] = (-(Errno::EINTR.into_raw()) as isize) as usize;
                }
                UserTaskControlFlow::Continue => {}
            }

            if let Some(exit_code) = self.check_thread_exit() {
                debug!(
                    "program exit with code: {}  task_id: {}  with  inner",
                    exit_code,
                    self.task.get_task_id()
                );
                break;
            }

            times += 1;
            if times >= 50 {
                times = 0;
                yield_now().await;
            }
        }

        debug!("exit_task: {}", self.task.get_task_id());
        if let Some(exit_code) = self.task.exit_code() {
            self.task.exit(exit_code);
        }
        boot_page_table().change();
    }
}

#[async_recursion(Sync)]
pub async fn user_entry() {
    let task = current_user_task();
    let cx_ref = task.force_cx_ref();
    let tid = task.get_task_id();
    UserTaskContainer { task, tid }.entry_point(cx_ref).await;
}

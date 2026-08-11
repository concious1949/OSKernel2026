use core::{cmp, future::Future, pin::Pin, task::Poll};

use alloc::{sync::Arc, vec::Vec};
use sync::Mutex;
use syscalls::Errno;

use super::{
    current_user_task,
    task::{FutexTable, FutexWaiter, UserTask},
};

pub struct WaitPid(pub Arc<UserTask>, pub isize);

impl Future for WaitPid {
    type Output = Result<Arc<UserTask>, Errno>;

    fn poll(self: Pin<&mut Self>, _cx: &mut core::task::Context<'_>) -> Poll<Self::Output> {
        if self.0.is_killed() {
            return Poll::Ready(Err(Errno::EINTR));
        }
        let inner = self.0.pcb.lock();
        let res = inner
            .children
            .iter()
            .find(|x| {
                (self.1 == -1 || x.task_id == self.1 as usize) && x.final_exit_code().is_some()
            })
            .cloned();
        drop(inner);
        match res {
            Some(task) => Poll::Ready(Ok(task.clone())),
            None => Poll::Pending,
        }
    }
}

pub struct WaitSignal(pub Arc<UserTask>);

impl Future for WaitSignal {
    type Output = ();

    fn poll(self: Pin<&mut Self>, _cx: &mut core::task::Context<'_>) -> Poll<Self::Output> {
        if self.0.is_killed() {
            return Poll::Ready(());
        }
        // Wake only on an UNMASKED pending signal; the WaitSignal poll
        // runs before the entry companion, so a mask-less check would
        // return for a blocked signal.
        match self
            .0
            .tcb
            .read()
            .signal
            .is_empty(Some(self.0.tcb.read().sigmask))
        {
            false => Poll::Ready(()),
            true => Poll::Pending,
        }
    }
}

fn remove_from_futex(futex_table: &Arc<Mutex<FutexTable>>, task_id: usize) {
    let mut futex_table = futex_table.lock();
    for queue in futex_table.values_mut() {
        queue.retain(|waiter| waiter.task_id != task_id);
    }
}

pub struct WaitFutex(pub Arc<Mutex<FutexTable>>, pub usize);

impl Future for WaitFutex {
    type Output = Result<usize, Errno>;

    fn poll(self: Pin<&mut Self>, _cx: &mut core::task::Context<'_>) -> Poll<Self::Output> {
        let task = current_user_task();
        if task.is_killed() {
            remove_from_futex(&self.0, self.1);
            return Poll::Ready(Err(Errno::EINTR));
        }
        let signal = task.tcb.read().signal.clone();
        // EINTR only for UNMASKED pending signals (POSIX); the futex
        // poll runs before the entry companion, so a mask-less check
        // would interrupt the wait for a blocked signal.
        let sigmask = task.tcb.read().sigmask;
        let futex_table = self.0.lock();
        let waiting = futex_table
            .values()
            .any(|queue| queue.iter().any(|waiter| waiter.task_id == self.1));
        drop(futex_table);
        match waiting {
            true => {
                if !signal.is_empty(Some(sigmask)) {
                    remove_from_futex(&self.0, self.1);
                    Poll::Ready(Err(Errno::EINTR))
                } else {
                    Poll::Pending
                }
            }
            false => Poll::Ready(Ok(0)),
        }
    }
}

impl Drop for WaitFutex {
    fn drop(&mut self) {
        remove_from_futex(&self.0, self.1);
    }
}

pub struct WaitHandleAbleSignal(pub Arc<UserTask>);

impl Future for WaitHandleAbleSignal {
    type Output = ();

    fn poll(self: Pin<&mut Self>, _cx: &mut core::task::Context<'_>) -> Poll<Self::Output> {
        let task = &self.0;
        if task.is_killed() {
            return Poll::Ready(());
        }
        let sig_mask = task.tcb.read().sigmask;
        let has_signal = !task.tcb.read().signal.is_empty(Some(sig_mask));

        match has_signal {
            true => Poll::Ready(()),
            false => Poll::Pending,
        }
    }
}

pub fn futex_wake(futex_table: Arc<Mutex<FutexTable>>, uaddr: usize, wake_count: usize) -> usize {
    futex_wake_bitset(futex_table, uaddr, wake_count, u32::MAX)
}

pub fn futex_wake_bitset(
    futex_table: Arc<Mutex<FutexTable>>,
    uaddr: usize,
    wake_count: usize,
    wake_bitset: u32,
) -> usize {
    let mut futex_table = futex_table.lock();
    let Some(queue) = futex_table.get_mut(&uaddr) else {
        return 0;
    };
    let mut index = 0;
    let mut woken = 0;
    while index < queue.len() && woken < wake_count {
        if queue[index].bitset & wake_bitset != 0 {
            queue.remove(index);
            woken += 1;
        } else {
            index += 1;
        }
    }
    woken
}

pub fn futex_requeue(
    futex_table: Arc<Mutex<FutexTable>>,
    uaddr: usize,
    wake_count: usize,
    uaddr2: usize,
    reque_count: usize,
) -> usize {
    let mut futex_table = futex_table.lock();

    let (waked_size, requeued): (usize, Vec<FutexWaiter>) =
        if let Some(queue) = futex_table.get_mut(&uaddr) {
            let wake_len = cmp::min(wake_count, queue.len());
            let waked_size = queue.drain(..wake_len).count();
            let requeue_len = cmp::min(reque_count, queue.len());
            let requeued = queue.drain(..requeue_len).collect();
            (waked_size, requeued)
        } else {
            (0, Vec::new())
        };

    if !requeued.is_empty() {
        futex_table.entry(uaddr2).or_default().extend(requeued);
    }

    waked_size
}

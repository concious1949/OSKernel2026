use core::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use core::time::Duration;

use crate::shutdown::shutdown;
use polyhal::timer::current_time;

const NANOS_PER_SEC: u64 = 1_000_000_000;

static GLOBAL_DEADLINE_NS: AtomicU64 = AtomicU64::new(0);
static GLOBAL_DEADLINE_FIRED: AtomicBool = AtomicBool::new(false);
static CHILD_TASK_BUDGET_NS: AtomicU64 = AtomicU64::new(0);

pub fn duration_to_ns(duration: Duration) -> u64 {
    duration
        .as_secs()
        .saturating_mul(NANOS_PER_SEC)
        .saturating_add(duration.subsec_nanos() as u64)
}

pub fn current_time_ns() -> u64 {
    duration_to_ns(current_time())
}

pub fn arm_global_deadline_after(duration: Duration) {
    let deadline = duration_to_ns(current_time().saturating_add(duration));
    GLOBAL_DEADLINE_FIRED.store(false, Ordering::SeqCst);
    GLOBAL_DEADLINE_NS.store(deadline, Ordering::SeqCst);
}

pub fn disarm_global_deadline() {
    GLOBAL_DEADLINE_NS.store(0, Ordering::SeqCst);
}

pub fn set_child_task_budget(duration: Duration) {
    CHILD_TASK_BUDGET_NS.store(duration_to_ns(duration), Ordering::SeqCst);
}

pub fn clear_child_task_budget() {
    CHILD_TASK_BUDGET_NS.store(0, Ordering::SeqCst);
}

pub fn new_child_task_deadline_ns() -> u64 {
    let budget = CHILD_TASK_BUDGET_NS.load(Ordering::Relaxed);
    if budget == 0 {
        0
    } else {
        current_time_ns().saturating_add(budget)
    }
}


pub fn check_global_deadline_from_timer() {
    let deadline = GLOBAL_DEADLINE_NS.load(Ordering::Relaxed);
    if deadline == 0 {
        return;
    }
    if duration_to_ns(current_time()) < deadline {
        return;
    }
    if GLOBAL_DEADLINE_FIRED.swap(true, Ordering::SeqCst) {
        return;
    }

    println!("kernel watchdog: global deadline reached from timer interrupt; forcing shutdown");
    shutdown();
}

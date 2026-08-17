//! Executor-slot trap diagnostics (feature `execslotdiag` only).
//!
//! NEVER enabled in an official candidate build. Emits a fixed, rate-limited
//! (16 lines max) `[EXEC-SLOT-TRAP]` line for every synchronous trap whose
//! kernel_interrupt path may call `current_task()` (page faults + illegal
//! instruction), plus `[EXEC-SLOT-MISS]` when the current hart's executor
//! slot is abnormal. No allocation; the only lock touched is the slot
//! `try_lock` inside `executor::current_task_slot_snapshot()`; never calls
//! the Vec-allocating `diagnostic_snapshot()`.

use core::sync::atomic::{AtomicU32, Ordering};

use executor::{current_task_slot_snapshot, TaskSlotSnapshot};
use polyhal_trap::trap::TrapType;
use polyhal_trap::trapframe::{TrapFrame, TrapFrameArgs};

const TRAP_LINES: u32 = 16;
const MISS_LINES: u32 = 16;
static TRAP_COUNT: AtomicU32 = AtomicU32::new(0);
static MISS_COUNT: AtomicU32 = AtomicU32::new(0);

#[inline]
fn hart_id() -> usize {
    polyhal::hart_id()
}

/// Raw exception/interrupt code of the trap that entered the kernel, read
/// from the arch CSR (scause on RISC-V, ESTAT on LoongArch). Same shape as
/// `crate::raw_exception_code` but lives in this module to stay self-contained.
#[inline]
fn raw_cause() -> usize {
    #[cfg(target_arch = "loongarch64")]
    unsafe {
        let mut code: usize;
        core::arch::asm!("csrrd {}, 0x5", out(reg) code, options(nostack)); // ESTAT
        code
    }
    #[cfg(not(target_arch = "loongarch64"))]
    unsafe {
        let mut code: usize;
        core::arch::asm!("csrr {}, scause", out(reg) code, options(nostack));
        code
    }
}

/// Call at kernel_interrupt entry, before any current_task() call, for every
/// synchronous trap whose handler may call current_task().
pub fn trap_diag(cx: &TrapFrame, trap_type: TrapType) {
    let slot = current_task_slot_snapshot();
    // Budget policy: routine demand-fill/COW page faults from a live user
    // task (slot=Task) are expected and uninteresting — they would exhaust
    // the 16-line budget before any group boundary. Print only the
    // panic-prone cases: an abnormal slot (current_task() would unwrap
    // None) or an IllegalInstruction (the addr-classification suspect).
    // The v3 SysCall-tracing arm (a7 for hang investigation) is REMOVED for
    // the OJ-shape capture (2026-08-14): the first 16 routine syscalls
    // consumed the whole TRAP budget before the cagent group boundary, and
    // the serial lines also matched the runner watcher's "panic:|EXEC-SLOT-"
    // pattern, killing the run early.  The MISS budget (separate, 16 lines)
    // still captures any abnormal-slot trap unconditionally.
    if !matches!(slot, TaskSlotSnapshot::Task(_))
        || matches!(trap_type, TrapType::IllegalInstruction(_))
    {
        let n = TRAP_COUNT.fetch_add(1, Ordering::Relaxed);
        if n < TRAP_LINES {
            println!(
                "[EXEC-SLOT-TRAP] hart={} cause={:#x} type={:?} from_user={} sepc={:#x} sp={:#x} a0={:#x} a1={:#x} a2={:#x} a7={:#x} slot={:?}",
                hart_id(),
                raw_cause(),
                trap_type,
                cx.from_user(),
                cx[TrapFrameArgs::SEPC],
                cx[TrapFrameArgs::SP],
                cx[TrapFrameArgs::ARG0],
                cx[TrapFrameArgs::ARG1],
                cx[TrapFrameArgs::ARG2],
                cx[TrapFrameArgs::SYSCALL],
                slot,
            );
        }
    }
    if !matches!(slot, TaskSlotSnapshot::Task(_)) {
        let m = MISS_COUNT.fetch_add(1, Ordering::Relaxed);
        if m < MISS_LINES {
            println!(
                "[EXEC-SLOT-MISS] hart={} cause={:#x} type={:?} from_user={} sepc={:#x} slot={:?}",
                hart_id(),
                raw_cause(),
                trap_type,
                cx.from_user(),
                cx[TrapFrameArgs::SEPC],
                slot,
            );
        }
    }
}

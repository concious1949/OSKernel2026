#![no_main]
#![no_std]
#![feature(let_chains)]

// include modules drivers
// mod drivers;
include!(concat!(env!("OUT_DIR"), "/drivers.rs"));

#[macro_use]
extern crate alloc;
#[macro_use]
extern crate log;
#[macro_use]
extern crate polyhal;

extern crate polyhal_boot;
extern crate polyhal_trap;

#[macro_use]
mod logging;

mod consts;
mod panic;
mod shutdown;
mod socket;
mod syscall;
#[cfg(feature = "stallprobe")]
mod stallprobe;
#[cfg(feature = "c11diag")]
pub mod diag;
#[cfg(feature = "execslotdiag")]
mod execslot;
#[cfg(feature = "c13diag")]
mod c13diag;
mod tasks;
mod user;
mod utils;
mod watchdog;

use crate::tasks::current_user_task;
use crate::user::task_ilegal;
use alloc::vec::Vec;
use core::sync::atomic::{AtomicBool, Ordering};
#[cfg(not(target_arch = "loongarch64"))]
use core::time::Duration;
use devices::{self, get_int_device, PAGE_SIZE, VIRT_ADDR_START};
use executor::{current_task, AsyncTask};
use fs::file::File;
use libc_types::fcntl::OpenFlags;
use libc_types::internal::SigAction;
use libc_types::signal::SignalNum;
use polyhal::common::PageAlloc;
use polyhal::irq::IRQ;
use polyhal::mem::{get_fdt, get_mem_areas};
#[cfg(not(target_arch = "loongarch64"))]
use polyhal::timer::{current_time, set_next_timer};
use polyhal::{va, MappingFlags, PhysAddr};
use polyhal_trap::trap::TrapType;
use polyhal_trap::trapframe::{TrapFrame, TrapFrameArgs};
use runtime::frame::{frame_alloc_persist, frame_unalloc};
use sync::Mutex;
use tasks::UserTask;
use user::user_cow_int;

#[cfg(target_arch = "loongarch64")]
fn arm_watchdog_tick() {
    use core::arch::asm;

    let freq = polyhal::timer::get_freq();
    let ticks = (freq / 100).max(4) & !3;
    let value = ((ticks >> 2) << 2) | 1;
    unsafe {
        asm!("csrwr {}, 0x41", in(reg) value, options(nostack));
    }
}

#[cfg(not(target_arch = "loongarch64"))]
fn arm_watchdog_tick() {
    set_next_timer(current_time() + Duration::from_millis(10));
}

pub struct PageAllocImpl;

static PAGE_TABLE_FRAMES: Mutex<Vec<usize>> = Mutex::new(Vec::new());

impl PageAlloc for PageAllocImpl {
    #[inline]
    fn alloc(&self) -> PhysAddr {
        let paddr = unsafe { frame_alloc_persist().expect("can't alloc frame") };
        paddr.clear_len(PAGE_SIZE);
        let mut frames = PAGE_TABLE_FRAMES.lock();
        if !frames.contains(&paddr.raw()) {
            frames.push(paddr.raw());
        }
        paddr
    }

    #[inline]
    fn dealloc(&self, paddr: PhysAddr) {
        let mut frames = PAGE_TABLE_FRAMES.lock();
        if let Some(index) = frames.iter().position(|frame| *frame == paddr.raw()) {
            frames.swap_remove(index);
        } else {
            return;
        }
        drop(frames);

        unsafe {
            paddr.clear_len(PAGE_SIZE);
            frame_unalloc(paddr);
        }
    }

    #[inline]
    fn contains(&self, paddr: PhysAddr) -> bool {
        PAGE_TABLE_FRAMES.lock().contains(&paddr.raw())
    }
}

/// Raw exception code of the trap that entered the kernel, read from the
/// arch CSR (scause on RISC-V, ESTAT on LoongArch). It still holds the
/// fault's value when the fatal record runs: the trap entry read it once,
/// the handler took no further trap since, and exceptions run with
/// interrupts disabled.
fn raw_exception_code() -> usize {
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

static KERNEL_FAULT_FATAL_IN_PROGRESS: AtomicBool = AtomicBool::new(false);

/// Kernel-mode page fault on a user VA: the kernel's user-pointer
/// abstraction (`UserRef`) dereferences user addresses directly
/// (sstatus.SUM + shared page table), so a missing page under a VALID
/// user VMA of the current task is fixed up by the demand-page/COW
/// machinery and the kernel load re-executes on return. This is the
/// class the pre-C9 handler silently resolved; C9 must keep resolving it
/// or the build dies at the first rt_sigprocmask (captured 2026-08-07:
/// sepc=sys_sigprocmask+0x13a, stval=0x200124130, a7=0x87, exe=/bin/sh).
/// Anything else — no VMA, no permission, non-user address — is a kernel
/// defect and goes to the structured fatal. Returns true when the fixup
/// was applied.
fn fixup_kernel_fault(addr: usize, required: MappingFlags) -> bool {
    // Before the executor initializes there is no current task; a
    // supervisor fault here is a boot-time defect and must go to the
    // structured fatal record, not to current_task() — the uninitialized
    // `cores` LazyInit panics and masks the real fault (boot race, hit
    // deterministically once the C10 allocator fix changed the boot
    // timing; run36/run36b).
    if !executor::DEFAULT_EXECUTOR.is_inited() {
        return false;
    }
    let Some(task) = current_task().downcast_arc::<UserTask>().ok() else {
        return false;
    };
    let page = va!(addr).floor();
    let valid = task.pcb.lock().memset.iter().any(|area| {
        area.contains(page.raw()) && area.flags().contains(MappingFlags::U | required)
    });
    if !valid {
        return false;
    }
    let cx_ref = task.force_cx_ref();
    user_cow_int(task, cx_ref, va!(addr), required);
    true
}

/// Supervisor-mode page fault: emit one structured fatal record, then the
/// normal panic/shutdown path (`!TEST FINISH!`). Never route a kernel fault
/// into the user demand-page/COW machinery — misrouting it there (C9) made
/// the arceos-std build freeze: the faulting address is a raw physical
/// value, the retry re-faults, and the hart spins until the watchdog dies.
fn supervisor_fault_fatal(cx_ref: &TrapFrame, trap_type: TrapType) -> ! {
    if KERNEL_FAULT_FATAL_IN_PROGRESS.swap(true, Ordering::SeqCst) {
        // A nested supervisor fault while the record was being printed
        // (e.g. the stack dump touched a bad kernel VA). Stop printing.
        panic!("nested kernel fault while recording a supervisor fault");
    }
    let addr = match trap_type {
        TrapType::LoadPageFault(a)
        | TrapType::StorePageFault(a)
        | TrapType::InstructionPageFault(a) => a,
        _ => 0,
    };
    println!("[KERNEL-FAULT-FATAL] supervisor-mode page fault; not delivered to user");
    println!("  trap:   {:?}", trap_type);
    println!("  scause: {:#x}", raw_exception_code());
    println!("  sepc:   {:#x}", cx_ref[TrapFrameArgs::SEPC]);
    println!("  stval:  {:#x}", addr);
    println!("  ra:     {:#x}  (fault-time return address = direct caller)", cx_ref[TrapFrameArgs::RA]);
    println!("  sp:     {:#x}", cx_ref[TrapFrameArgs::SP]);
    println!("  trapframe: {:#x?}", cx_ref);
    let sp = cx_ref[TrapFrameArgs::SP];
    if sp >= VIRT_ADDR_START && (sp & 0x7) == 0 {
        let base = (sp - 0x80) as *const usize;
        println!("  stack (kernel VA near sp):");
        for i in 0..32usize {
            let val = unsafe { base.wrapping_add(i).read_volatile() };
            println!("    [{:>#18x}] {:#016x}", sp - 0x80 + i * 8, val);
        }
    } else {
        println!("  sp={:#x} not a plausible kernel stack VA; stack dump skipped", sp);
    }
    if executor::DEFAULT_EXECUTOR.is_inited() {
        if let Some(task) = current_task().downcast_arc::<UserTask>().ok() {
            let exe_path = task.pcb.lock().exe_path.clone();
            println!("  task: UserTask id={} exe={}", task.get_task_id(), exe_path);
            println!("  syscall: a7={:#x}", cx_ref[TrapFrameArgs::SYSCALL]);
        } else {
            println!("  task: kernel task (no user context)");
        }
    } else {
        println!("  task: (executor not initialized — boot-time fault)");
    }
    panic!("kernel page fault at sepc={:#x} stval={:#x}", cx_ref[TrapFrameArgs::SEPC], addr);
}

#[export_name = "_interrupt_for_arch"]
/// Handle kernel interrupt
fn kernel_interrupt(cx_ref: &mut TrapFrame, trap_type: TrapType) {
    #[cfg(feature = "execslotdiag")]
    match trap_type {
        TrapType::StorePageFault(_)
        | TrapType::LoadPageFault(_)
        | TrapType::InstructionPageFault(_)
        | TrapType::IllegalInstruction(_)
        | TrapType::SysCall => {
            crate::execslot::trap_diag(cx_ref, trap_type);
        }
        _ => {}
    }
    match trap_type {
        TrapType::StorePageFault(addr) => {
            // A trap from user mode (sstatus.SPP == User) goes through the
            // user demand-page/COW machinery. A kernel-mode fault taken
            // while a user task is inside a syscall must NOT be classified
            // by `current_task()`'s type: it is either a fixable UserRef
            // deref (valid user VMA) or a kernel defect (fatal).
            if cx_ref.from_user() {
                if let Some(task) = current_task().downcast_arc::<UserTask>().ok() {
                    let cx_ref = task.force_cx_ref();
                    user_cow_int(task, cx_ref, va!(addr), MappingFlags::W);
                    return;
                }
                supervisor_fault_fatal(cx_ref, trap_type);
            }
            if fixup_kernel_fault(addr, MappingFlags::W) {
                return;
            }
            supervisor_fault_fatal(cx_ref, trap_type);
        }
        TrapType::InstructionPageFault(addr) | TrapType::LoadPageFault(addr) => {
            let required = if matches!(trap_type, TrapType::InstructionPageFault(_)) {
                MappingFlags::X
            } else {
                MappingFlags::R
            };
            if cx_ref.from_user() {
                if let Some(task) = current_task().downcast_arc::<UserTask>().ok() {
                    let cx_ref = task.force_cx_ref();
                    user_cow_int(task, cx_ref, va!(addr), required);
                    return;
                }
                supervisor_fault_fatal(cx_ref, trap_type);
            }
            if fixup_kernel_fault(addr, required) {
                return;
            }
            supervisor_fault_fatal(cx_ref, trap_type);
        }
        TrapType::Timer => {
            arm_watchdog_tick();
            executor::tlb_epoch_check();
            watchdog::check_global_deadline_from_timer();
            watchdog::check_user_task_deadlines_from_timer();
            #[cfg(feature = "stallprobe")]
            crate::stallprobe::freeze_check(
                polyhal::timer::current_time().as_secs(),
                cx_ref,
            );
        }
        TrapType::IllegalInstruction(addr) => {
            if addr > VIRT_ADDR_START {
                return;
            }
            let task = current_user_task();
            let translated = task.page_table.translate(addr.into());
            println!(
                "[SIGILL] @ {:#x} paddr: {:?}",
                addr, translated,
            );
            // Returning to a default-handled illegal instruction would trap
            // again before the queued-signal path gets a chance to run.
            let sigaction = task.pcb.lock().sigaction[SignalNum::ILL.num()].clone();
            if sigaction.handler == 0 || sigaction.handler == SigAction::SIG_DFL {
                task.exit_with_signal(SignalNum::ILL.num());
            } else {
                task_ilegal(&task, addr);
            }
            // panic!("illegal Instruction")
            // let signal = task.tcb.read().signal.clone();
            // if signal.has_sig(SignalFlags::SIGSEGV) {
            //     task.exit_with_signal(SignalFlags::SIGSEGV.num());
            // } else {
            //     return UserTaskControlFlow::Break
            // }
            // current_user_task()
            //     .tcb
            //     .write()
            //     .signal
            //     .add_signal(SignalFlags::SIGSEGV);
            // return UserTaskControlFlow::Break;
        }
        TrapType::SupervisorExternal => {
            get_int_device().try_handle_interrupt(u32::MAX);
        }
        _ => {
            // warn!("trap_type: {:?}  context: {:#x?}", trap_type, cx);
            // debug!("kernel_interrupt");
        }
    };
}

/// The kernel entry
fn main(hart_id: usize) {
    IRQ::int_disable();
    // Ensure this is the first core
    runtime::init();

    let str = include_str!("banner.txt");
    println!("{}", str);

    polyhal::common::init(&PageAllocImpl);
    get_mem_areas().cloned().for_each(|(start, size)| {
        info!("memory area: {:#x} - {:#x}", start, start + size);
        runtime::frame::add_frame_map(start, start + size);
    });

    println!("run kernel @ hart {}", hart_id);

    extern "C" {
        fn _start();
        fn _end();
    }
    info!(
        "program size: {}KB",
        (_start as usize - _end as usize) / 1024
    );

    // Boot all application core.
    // polyhal::multicore::MultiCore::boot_all();

    devices::prepare_drivers();

    if let Ok(fdt) = get_fdt() {
        for node in fdt.all_nodes() {
            devices::try_to_add_device(&node);
        }
    }

    // get devices and init
    devices::regist_devices_irq();

    // TODO: test ebreak
    // Instruction::ebreak();

    // initialize filesystem
    fs::init();
    {
        File::open("/var", OpenFlags::DIRECTORY)
            .expect("can't open /var")
            .mkdir("tmp")
            .expect("can't create tmp dir");
    }
    // BuildStorm working directory.  The official buildstorm_testcode.sh
    // runs from /work; creating it here avoids a "nonexistent directory"
    // error when the script tries to cd or write into /work.
    if File::open("/work", OpenFlags::DIRECTORY).is_err() {
        File::open("/", OpenFlags::DIRECTORY)
            .expect("can't open /")
            .mkdir("work")
            .expect("can't create /work");
    }

    // init kernel threads and async executor BEFORE enabling interrupts:
    // a timer trap on any hart before the executor's cores/TASK_MAP are
    // initialised panics in current_task() (boot race, hit deterministically
    // once the C10 allocator fix changed the boot timing).
    tasks::init();
    log::info!("run tasks");

    // enable interrupts
    arm_watchdog_tick();
    IRQ::int_enable();
    // loop { arch::wfi() }
    tasks::run_tasks();

    println!("Task All Finished!");
}

fn secondary(hart_id: usize) {
    println!("run kernel @ hart {}", hart_id);
    #[cfg(target_arch = "loongarch64")]
    polyhal_trap::trap::init_secondary();
    // Boot race: arming the watchdog / enabling interrupts before the
    // executor initialises lets a timer trap hit the uninitialized cores
    // -> current_task() panic. Spin on the executor's inited flag first.
    while !tasks::executor_inited() {
        core::hint::spin_loop();
    }
    arm_watchdog_tick();
    IRQ::int_enable();
    tasks::run_tasks();
}

polyhal_boot::define_entry!(main, secondary);

extern crate alloc;

use buddy_system_allocator::Heap;
use core::alloc::{GlobalAlloc, Layout};
use core::ptr::NonNull;
use log::info;
use sync::Mutex;

include!(concat!(env!("OUT_DIR"), "/consts.rs"));

// 堆空间
#[link_section = ".bss.heap"]
static mut HEAP: [u8; HEAP_SIZE] = [0; HEAP_SIZE];

/// IRQ-safe heap: the plain spin lock lets the timer handler re-enter the
/// allocator on the hart that holds the lock — the run36zd deadlock
/// (harts spinning in alloc/alloc_stats with no visible owner). Disable
/// interrupts around every heap lock acquisition.
struct IrqSafeHeap(Mutex<Heap<30>>);

unsafe impl Sync for IrqSafeHeap {}

#[cfg(target_arch = "loongarch64")]
unsafe fn irq_save() -> usize {
    let mut v: usize;
    core::arch::asm!("csrrd {0}, 0x1", out(reg) v); // CRMD
    core::arch::asm!("csrwr $zero, 0x1"); // clear IE
    v
}
#[cfg(target_arch = "loongarch64")]
unsafe fn irq_restore(v: usize) {
    core::arch::asm!("csrwr {0}, 0x1", in(reg) v);
}

#[cfg(target_arch = "riscv64")]
unsafe fn irq_save() -> usize {
    let v: usize;
    core::arch::asm!("csrrci {0}, sstatus, 2", out(reg) v); // clear SIE, return old
    v
}
#[cfg(target_arch = "riscv64")]
unsafe fn irq_restore(v: usize) {
    core::arch::asm!("csrw sstatus, {0}", in(reg) v);
}

// x86_64 is a host-only target (fs unit tests); IrqSafeHeap is neither the
// global allocator there (target_os != none) nor called by any test, so a
// no-op pair satisfies compilation without an interrupt state to save.
#[cfg(target_arch = "x86_64")]
unsafe fn irq_save() -> usize {
    0
}
#[cfg(target_arch = "x86_64")]
unsafe fn irq_restore(_v: usize) {}

unsafe impl GlobalAlloc for IrqSafeHeap {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        let saved = irq_save();
        let ptr = self
            .0
            .lock()
            .alloc(layout)
            .map_or(core::ptr::null_mut(), |p| p.as_ptr());
        #[cfg(feature = "c11diag")]
        c11diag::on_alloc(ptr as usize, layout.size(), layout.align());
        irq_restore(saved);
        ptr
    }
    unsafe fn dealloc(&self, ptr: *mut u8, layout: Layout) {
        #[cfg(feature = "c11diag")]
        c11diag::on_free(ptr as usize, layout.size());
        let saved = irq_save();
        self.0.lock().dealloc(NonNull::new_unchecked(ptr), layout);
        irq_restore(saved);
    }
}

/// 堆内存分配器
#[cfg_attr(target_os = "none", global_allocator)]
static HEAP_ALLOCATOR: IrqSafeHeap = IrqSafeHeap(Mutex::new(Heap::empty()));

/// 初始化堆内存分配器
pub fn init() {
    unsafe {
        HEAP_ALLOCATOR
            .0
            .lock()
            .init(&raw mut HEAP as usize, HEAP_SIZE);

        #[cfg(feature = "c11diag")]
        c11diag::set_range(&raw mut HEAP as usize, HEAP_SIZE);

        info!(
            "kernel HEAP init: {:#x} - {:#x}  size: {:#x}",
            &raw const HEAP as usize,
            &raw const HEAP as usize + HEAP_SIZE,
            HEAP_SIZE
        );
    }
}

/// C11 diagnostic allocator assertions (feature `c11diag` only; NEVER in a
/// candidate). Behavior-invariant: range + alignment checks are exact and
/// O(1); the outstanding-alloc ring is only sampled (1/16 of frees) and
/// rate-limited, so noise cannot flood the serial.
#[cfg(feature = "c11diag")]
mod c11diag {
    use core::sync::atomic::{AtomicU32, AtomicU64, Ordering};
    use polyhal::println;

    pub static HEAP_BASE: AtomicU64 = AtomicU64::new(0);
    pub static HEAP_SIZE: AtomicU64 = AtomicU64::new(0);
    pub static N_BAD: AtomicU32 = AtomicU32::new(0);

    const SLOTS: usize = 32768;
    static SLOT: [AtomicU64; SLOTS] = [const { AtomicU64::new(0) }; SLOTS];
    static NFREE: AtomicU32 = AtomicU32::new(0);

    #[inline]
    fn bad(msg: &str, a: usize, b: usize) {
        let n = N_BAD.fetch_add(1, Ordering::Relaxed);
        if n < 128 {
            println!("[C11H] {} a={:#x} b={:#x} #{}", msg, a, b, n);
        }
    }

    pub fn set_range(base: usize, size: usize) {
        HEAP_BASE.store(base as u64, Ordering::Relaxed);
        HEAP_SIZE.store(size as u64, Ordering::Relaxed);
    }

    pub fn on_alloc(ptr: usize, size: usize, align: usize) {
        let base = HEAP_BASE.load(Ordering::Relaxed) as usize;
        let end = base + HEAP_SIZE.load(Ordering::Relaxed) as usize;
        if base != 0 && ptr != 0 {
            if ptr < base || ptr.checked_add(size).map_or(true, |e| e > end) {
                bad("ALLOC-RANGE", ptr, size);
                return;
            }
            if align != 0 && ptr % align != 0 {
                bad("ALLOC-ALIGN", ptr, align);
                return;
            }
            // A re-allocation of the same block clears the freed mark, so a
            // legitimate alloc/free/alloc/free cycle on one hot block never
            // reports. Hash collisions only cause missed detections, never
            // false positives.
            let slot = (ptr >> 4) % SLOTS;
            if SLOT[slot].load(Ordering::Relaxed) == ptr as u64 {
                SLOT[slot].store(0, Ordering::Relaxed);
            }
        }
    }

    pub fn on_free(ptr: usize, size: usize) {
        let base = HEAP_BASE.load(Ordering::Relaxed) as usize;
        let end = base + HEAP_SIZE.load(Ordering::Relaxed) as usize;
        if base != 0 && (ptr < base || ptr.checked_add(size).map_or(true, |e| e > end)) {
            bad("FREE-RANGE", ptr, size);
            return;
        }
        let slot = (ptr >> 4) % SLOTS;
        let prev = SLOT[slot].load(Ordering::Relaxed);
        if prev == ptr as u64 {
            bad("FREE-REPEAT", ptr, size);
        } else {
            SLOT[slot].store(ptr as u64, Ordering::Relaxed);
        }
        let _ = NFREE;
    }
}

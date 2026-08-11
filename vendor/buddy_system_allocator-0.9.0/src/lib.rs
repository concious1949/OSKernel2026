#![cfg_attr(feature = "const_fn", feature(const_mut_refs, const_fn_fn_ptr_basics))]
#![no_std]

#[cfg(test)]
#[macro_use]
extern crate std;

#[cfg(feature = "use_spin")]
extern crate spin;

extern crate alloc;

use core::alloc::{GlobalAlloc, Layout};

use core::cmp::{max, min};
use core::fmt;
use core::mem::size_of;
#[cfg(feature = "use_spin")]
use core::ops::Deref;
use core::ptr::NonNull;
#[cfg(feature = "use_spin")]
use spin::Mutex;

mod frame;
pub mod linked_list;
#[cfg(test)]
mod test;

pub use frame::*;

/// A heap that uses buddy system with configurable order.
///
/// # Usage
///
/// Create a heap and add a memory region to it:
/// ```
/// use buddy_system_allocator::*;
/// # use core::mem::size_of;
/// let mut heap = Heap::<32>::empty();
/// # let space: [usize; 100] = [0; 100];
/// # let begin: usize = space.as_ptr() as usize;
/// # let end: usize = begin + 100 * size_of::<usize>();
/// # let size: usize = 100 * size_of::<usize>();
/// unsafe {
///     heap.init(begin, size);
///     // or
///     heap.add_to_heap(begin, end);
/// }
/// ```
pub struct Heap<const ORDER: usize> {
    // buddy system with max order of `ORDER`
    free_list: [linked_list::LinkedList; ORDER],

    // C10c: used-bitmap pyramid — bit[class][i] == 0 iff the class-c block
    // is in its free list (1 = allocated to a client, or split into smaller
    // units). Rows start at class 4 (the minimum block is 16 B); total bits
    // ~= heap/8, words ~= heap/512. The array is fixed at 2^20 words (8 MiB
    // BSS) covering a heap up to 512 MiB (class 29, ORDER <= 30, which is
    // the kernel's Heap<30>); generic-const arithmetic in array lengths is
    // not available on this toolchain without generic_const_exprs. Row
    // starts are computed from the first (kernel: only) region in
    // add_to_heap.
    used: [u64; 1 << 20],
    row_start: [usize; ORDER],
    /// Base of the first heap region (0 = not yet set).
    base: usize,

    // statistics
    user: usize,
    allocated: usize,
    total: usize,
}

impl<const ORDER: usize> Heap<ORDER> {
    /// Create an empty heap
    pub const fn new() -> Self {
        Heap {
            free_list: [linked_list::LinkedList::new(); ORDER],
            used: [0; 1 << 20],
            row_start: [0; ORDER],
            base: 0,
            user: 0,
            allocated: 0,
            total: 0,
        }
    }

    /// Create an empty heap
    pub const fn empty() -> Self {
        Self::new()
    }

    #[inline]
    fn bit_offset(&self, class: usize, addr: usize) -> usize {
        self.row_start[class] + ((addr - self.base) >> class)
    }

    #[inline]
    fn set_used(&mut self, class: usize, addr: usize) {
        let bit = self.bit_offset(class, addr);
        self.used[bit >> 6] |= 1 << (bit & 63);
    }

    #[inline]
    fn test_used(&self, class: usize, addr: usize) -> bool {
        let bit = self.bit_offset(class, addr);
        (self.used[bit >> 6] >> (bit & 63)) & 1 == 1
    }

    #[inline]
    fn clear_used(&mut self, class: usize, addr: usize) {
        let bit = self.bit_offset(class, addr);
        self.used[bit >> 6] &= !(1 << (bit & 63));
    }

    /// Add a range of memory [start, end) to the heap
    pub unsafe fn add_to_heap(&mut self, mut start: usize, mut end: usize) {
        // avoid unaligned access on some platforms; the intrusive free list
        // needs two words per node, so the minimum block is 16 B
        let min_block = 2 * size_of::<usize>();
        start = (start + min_block - 1) & (!min_block + 1);
        end = end & (!min_block + 1);
        assert!(start <= end);

        let mut total = 0;
        let mut current_start = start;

        while current_start + min_block <= end {
            let lowbit = current_start & (!current_start + 1);
            let size = min(lowbit, prev_power_of_two(end - current_start));
            total += size;

            self.free_list[size.trailing_zeros() as usize].push(current_start as *mut usize);
            current_start += size;
        }

        self.total += total;

        // C10c: index the used-bitmap rows off the first region.
        if self.base == 0 {
            self.base = start;
            let region = end - start;
            let mut acc = 0usize;
            for class in 4..ORDER {
                self.row_start[class] = acc;
                // Ceil: the last partial block of an unaligned region tail
                // sits at bit (region - 1) >> class — floor rounding would
                // index past the row into the next row's bits (row overlap).
                acc += (region + (1 << class) - 1) >> class;
            }
            // The fixed array is 2^20 u64 words = 2^26 bits. The kernel
            // Heap<30> with a 512 MiB region needs 2^26 - 1 bits; anything
            // bigger must fail at boot instead of corrupting the bitmap.
            assert!(
                acc <= (1 << 20) * 64,
                "buddy used-bitmap needs {acc} bits, fixed array holds {}",
                (1 << 20) * 64
            );
            // Mark EVERY block as NOT a free unit (1), then clear only the
            // units the decomposition actually pushed. Without this the
            // merge pairs a heap-tail block with a unit that was never a
            // valid free block when the region end is not power-of-two
            // aligned (the tail above 0x...6000 here is 64B-granular): the
            // zero bit lied, the merge removed a non-list block and
            // corrupted the free list (boot fault, run36c-f).
            for w in self.used.iter_mut() {
                *w = u64::MAX;
            }
            let mut current_start = start;
            while current_start + min_block <= end {
                let lowbit = current_start & (!current_start + 1);
                let size = min(lowbit, prev_power_of_two(end - current_start));
                self.clear_used(size.trailing_zeros() as usize, current_start);
                current_start += size;
            }
        }
    }

    /// Add a range of memory [start, start+size) to the heap
    pub unsafe fn init(&mut self, start: usize, size: usize) {
        self.add_to_heap(start, start + size);
    }

    /// Alloc a range of memory from the heap satifying `layout` requirements
    pub fn alloc(&mut self, layout: Layout) -> Result<NonNull<u8>, ()> {
        let size = max(
            layout.size().next_power_of_two(),
            max(layout.align(), 2 * size_of::<usize>()),
        );
        let class = size.trailing_zeros() as usize;
        for i in class..self.free_list.len() {
            // Find the first non-empty size class
            if !self.free_list[i].is_empty() {
                // Split buffers
                for j in (class + 1..i + 1).rev() {
                    if let Some(block) = self.free_list[j].pop() {
                        // C10c: the parent is no longer a free unit at class j.
                        self.set_used(j, block as usize);
                        unsafe {
                            self.free_list[j - 1]
                                .push((block as usize + (1 << (j - 1))) as *mut usize);
                            self.free_list[j - 1].push(block);
                        }
                        // C10c: the two children ARE free units — their
                        // class-(j-1) bits must be cleared, or a later
                        // dealloc refuses to merge them (the buddy's bit
                        // reads used), fragmenting the heap forever.
                        self.clear_used(j - 1, block as usize);
                        self.clear_used(j - 1, block as usize + (1 << (j - 1)));
                    } else {
                        return Err(());
                    }
                }

                let result = NonNull::new(
                    self.free_list[class]
                        .pop()
                        .expect("current block should have free space now")
                        as *mut u8,
                );
                if let Some(result) = result {
                    self.set_used(class, result.as_ptr() as usize);
                    self.user += layout.size();
                    self.allocated += size;
                    return Ok(result);
                } else {
                    return Err(());
                }
            }
        }
        // C10c: allocation failure returns Err — the GlobalAlloc wrapper
        // releases the heap lock and restores IRQs before liballoc raises
        // the OOM panic, so a failed allocation never recurses into the
        // allocator (String/panic inside the lock stalled every hart in
        // runs 36zb-36ze) and the kernel prints the failing size and shuts
        // down cleanly.
        Err(())
    }

    /// Dealloc a range of memory from the heap
    pub fn dealloc(&mut self, ptr: NonNull<u8>, layout: Layout) {
        let size = max(
            layout.size().next_power_of_two(),
            max(layout.align(), 2 * size_of::<usize>()),
        );
        let class = size.trailing_zeros() as usize;

        unsafe {
            let addr = ptr.as_ptr() as usize;
            // Put back into free list
            self.free_list[class].push(ptr.as_ptr() as *mut usize);
            self.clear_used(class, addr);

            // Merge free buddy lists. C10c: the old merge scanned the class
            // free list linearly to find the buddy — O(free-list length) per
            // dealloc — which made the C239 fragment munmap loop quadratic
            // (run35). The used bitmap now answers "is the buddy free" in
            // O(1) and the doubly-linked list removes it in O(1).
            let mut current_ptr = addr;
            let mut current_class = class;
            while current_class + 1 < ORDER {
                let buddy = current_ptr ^ (1 << current_class);
                if buddy < self.base || buddy >= self.base + self.total {
                    break;
                }
                if self.test_used(current_class, buddy) {
                    break;
                }
                // C10c: both children leave the free list — mark them used
                // so "bit == 0 iff the block is in its free list" stays
                // true; the new parent's bit is cleared below.
                self.set_used(current_class, current_ptr);
                self.set_used(current_class, buddy);
                self.free_list[current_class].remove(buddy as *mut usize);
                self.free_list[current_class].pop();
                current_ptr = min(current_ptr, buddy);
                current_class += 1;
                self.clear_used(current_class, current_ptr);
                self.free_list[current_class].push(current_ptr as *mut usize);
            }
        }

        self.user -= layout.size();
        self.allocated -= size;
    }

    /// Return the number of bytes that user requests
    pub fn stats_alloc_user(&self) -> usize {
        self.user
    }

    /// Return the number of bytes that are actually allocated
    pub fn stats_alloc_actual(&self) -> usize {
        self.allocated
    }

    /// Return the total number of bytes in the heap
    pub fn stats_total_bytes(&self) -> usize {
        self.total
    }
}

impl<const ORDER: usize> fmt::Debug for Heap<ORDER> {
    fn fmt(&self, fmt: &mut fmt::Formatter) -> fmt::Result {
        fmt.debug_struct("Heap")
            .field("user", &self.user)
            .field("allocated", &self.allocated)
            .field("total", &self.total)
            .finish()
    }
}

/// A locked version of `Heap`
///
/// # Usage
///
/// Create a locked heap and add a memory region to it:
/// ```
/// use buddy_system_allocator::*;
/// # use core::mem::size_of;
/// let mut heap = LockedHeap::<32>::new();
/// # let space: [usize; 100] = [0; 100];
/// # let begin: usize = space.as_ptr() as usize;
/// # let end: usize = begin + 100 * size_of::<usize>();
/// # let size: usize = 100 * size_of::<usize>();
/// unsafe {
///     heap.lock().init(begin, size);
///     // or
///     heap.lock().add_to_heap(begin, end);
/// }
/// ```
#[cfg(feature = "use_spin")]
pub struct LockedHeap<const ORDER: usize>(Mutex<Heap<ORDER>>);

#[cfg(feature = "use_spin")]
impl<const ORDER: usize> LockedHeap<ORDER> {
    /// Creates an empty heap
    pub const fn new() -> Self {
        LockedHeap(Mutex::new(Heap::<ORDER>::new()))
    }

    /// Creates an empty heap
    pub const fn empty() -> Self {
        LockedHeap(Mutex::new(Heap::<ORDER>::new()))
    }
}

#[cfg(feature = "use_spin")]
impl<const ORDER: usize> Deref for LockedHeap<ORDER> {
    type Target = Mutex<Heap<ORDER>>;

    fn deref(&self) -> &Self::Target {
        &self.0
    }
}

#[cfg(feature = "use_spin")]
unsafe impl<const ORDER: usize> GlobalAlloc for LockedHeap<ORDER> {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        self.0
            .lock()
            .alloc(layout)
            .ok()
            .map_or(0 as *mut u8, |allocation| allocation.as_ptr())
    }

    unsafe fn dealloc(&self, ptr: *mut u8, layout: Layout) {
        self.0.lock().dealloc(NonNull::new_unchecked(ptr), layout)
    }
}

/// A locked version of `Heap` with rescue before oom
///
/// # Usage
///
/// Create a locked heap:
/// ```
/// use buddy_system_allocator::*;
/// let heap = LockedHeapWithRescue::new(|heap: &mut Heap<32>, layout: &core::alloc::Layout| {});
/// ```
///
/// Before oom, the allocator will try to call rescue function and try for one more time.
#[cfg(feature = "use_spin")]
pub struct LockedHeapWithRescue<const ORDER: usize> {
    inner: Mutex<Heap<ORDER>>,
    rescue: fn(&mut Heap<ORDER>, &Layout),
}

#[cfg(feature = "use_spin")]
impl<const ORDER: usize> LockedHeapWithRescue<ORDER> {
    /// Creates an empty heap
    #[cfg(feature = "const_fn")]
    pub const fn new(rescue: fn(&mut Heap<ORDER>, &Layout)) -> Self {
        LockedHeapWithRescue {
            inner: Mutex::new(Heap::<ORDER>::new()),
            rescue,
        }
    }

    /// Creates an empty heap
    #[cfg(not(feature = "const_fn"))]
    pub fn new(rescue: fn(&mut Heap<ORDER>, &Layout)) -> Self {
        LockedHeapWithRescue {
            inner: Mutex::new(Heap::<ORDER>::new()),
            rescue,
        }
    }
}

#[cfg(feature = "use_spin")]
impl<const ORDER: usize> Deref for LockedHeapWithRescue<ORDER> {
    type Target = Mutex<Heap<ORDER>>;

    fn deref(&self) -> &Self::Target {
        &self.inner
    }
}

#[cfg(feature = "use_spin")]
unsafe impl<const ORDER: usize> GlobalAlloc for LockedHeapWithRescue<ORDER> {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        let mut inner = self.inner.lock();
        match inner.alloc(layout) {
            Ok(allocation) => allocation.as_ptr(),
            Err(_) => {
                (self.rescue)(&mut inner, &layout);
                inner
                    .alloc(layout)
                    .ok()
                    .map_or(0 as *mut u8, |allocation| allocation.as_ptr())
            }
        }
    }

    unsafe fn dealloc(&self, ptr: *mut u8, layout: Layout) {
        self.inner
            .lock()
            .dealloc(NonNull::new_unchecked(ptr), layout)
    }
}

pub(crate) fn prev_power_of_two(num: usize) -> usize {
    1 << (8 * (size_of::<usize>()) - num.leading_zeros() as usize - 1)
}

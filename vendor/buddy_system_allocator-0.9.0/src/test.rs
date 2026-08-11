use crate::linked_list;
use crate::FrameAllocator;
use crate::Heap;
use crate::LockedHeapWithRescue;
use core::alloc::GlobalAlloc;
use core::alloc::Layout;
use core::mem::size_of;

#[test]
fn test_linked_list() {
    // C10c: the list is intrusive DOUBLY-linked (next at word 0, prev-slot
    // at word 1), so a node must be two words.
    let mut value1: [usize; 2] = [0; 2];
    let mut value2: [usize; 2] = [0; 2];
    let mut value3: [usize; 2] = [0; 2];
    let mut list = linked_list::LinkedList::new();
    unsafe {
        list.push(&mut value1 as *mut usize);
        list.push(&mut value2 as *mut usize);
        list.push(&mut value3 as *mut usize);
    }

    // Test links
    assert_eq!(value3[0], &value2 as *const usize as usize);
    assert_eq!(value2[0], &value1 as *const usize as usize);
    assert_eq!(value1[0], 0);

    // Test iter
    let mut iter = list.iter();
    assert_eq!(iter.next(), Some(&mut value3 as *mut usize));
    assert_eq!(iter.next(), Some(&mut value2 as *mut usize));
    assert_eq!(iter.next(), Some(&mut value1 as *mut usize));
    assert_eq!(iter.next(), None);

    // Test iter_mut

    let mut iter_mut = list.iter_mut();
    assert_eq!(iter_mut.next().unwrap().pop(), &mut value3 as *mut usize);

    // Test pop
    assert_eq!(list.pop(), Some(&mut value2 as *mut usize));
    assert_eq!(list.pop(), Some(&mut value1 as *mut usize));
    assert_eq!(list.pop(), None);
}

#[test]
fn test_empty_heap() {
    let mut heap = Heap::<32>::new();
    assert!(heap.alloc(Layout::from_size_align(1, 1).unwrap()).is_err());
}

#[test]
fn test_heap_add() {
    let mut heap = Heap::<32>::new();
    assert!(heap.alloc(Layout::from_size_align(1, 1).unwrap()).is_err());

    let space: [usize; 100] = [0; 100];
    unsafe {
        heap.add_to_heap(space.as_ptr() as usize, space.as_ptr().add(100) as usize);
    }
    let addr = heap.alloc(Layout::from_size_align(1, 1).unwrap());
    assert!(addr.is_ok());
}

#[test]
fn test_heap_oom() {
    let mut heap = Heap::<32>::new();
    let space: [usize; 100] = [0; 100];
    unsafe {
        heap.add_to_heap(space.as_ptr() as usize, space.as_ptr().add(100) as usize);
    }

    assert!(heap
        .alloc(Layout::from_size_align(100 * size_of::<usize>(), 1).unwrap())
        .is_err());
    assert!(heap.alloc(Layout::from_size_align(1, 1).unwrap()).is_ok());
}

#[test]
fn test_heap_oom_rescue() {
    static mut SPACE: [usize; 100] = [0; 100];
    let heap = LockedHeapWithRescue::new(|heap: &mut Heap<32>, _layout: &Layout| unsafe {
        heap.add_to_heap(SPACE.as_ptr() as usize, SPACE.as_ptr().add(100) as usize);
    });

    unsafe {
        assert!(heap.alloc(Layout::from_size_align(1, 1).unwrap()) as usize != 0);
    }
}

#[test]
fn test_heap_alloc_and_free() {
    let mut heap = Heap::<32>::new();
    assert!(heap.alloc(Layout::from_size_align(1, 1).unwrap()).is_err());

    let space: [usize; 100] = [0; 100];
    unsafe {
        heap.add_to_heap(space.as_ptr() as usize, space.as_ptr().add(100) as usize);
    }
    for _ in 0..100 {
        let addr = heap.alloc(Layout::from_size_align(1, 1).unwrap()).unwrap();
        heap.dealloc(addr, Layout::from_size_align(1, 1).unwrap());
    }
}

#[test]
fn test_empty_frame_allocator() {
    let mut frame = FrameAllocator::<32>::new();
    assert!(frame.alloc(1).is_none());
}

#[test]
fn test_frame_allocator_add() {
    let mut frame = FrameAllocator::<32>::new();
    assert!(frame.alloc(1).is_none());

    frame.insert(0..3);
    let num = frame.alloc(1);
    assert_eq!(num, Some(2));
    let num = frame.alloc(2);
    assert_eq!(num, Some(0));
    assert!(frame.alloc(1).is_none());
    assert!(frame.alloc(2).is_none());
}

#[test]
fn test_frame_allocator_allocate_large() {
    let mut frame = FrameAllocator::<32>::new();
    assert_eq!(frame.alloc(10_000_000_000), None);
}

#[test]
fn test_frame_allocator_add_large_size_split() {
    let mut frame = FrameAllocator::<32>::new();

    frame.insert(0..10_000_000_000);

    assert_eq!(frame.alloc(0x8000_0001), None);
    assert_eq!(frame.alloc(0x8000_0000), Some(0x8000_0000));
    assert_eq!(frame.alloc(0x8000_0000), Some(0x1_0000_0000));
}

#[test]
fn test_frame_allocator_add_large_size() {
    let mut frame = FrameAllocator::<33>::new();

    frame.insert(0..10_000_000_000);
    assert_eq!(frame.alloc(0x8000_0001), Some(0x1_0000_0000));
}

#[test]
fn test_frame_allocator_alloc_and_free() {
    let mut frame = FrameAllocator::<32>::new();
    assert!(frame.alloc(1).is_none());

    frame.add_frame(0, 1024);
    for _ in 0..100 {
        let addr = frame.alloc(512).unwrap();
        frame.dealloc(addr, 512);
    }
}

#[test]
fn test_frame_allocator_alloc_and_free_complex() {
    let mut frame = FrameAllocator::<32>::new();
    frame.add_frame(100, 1024);
    for _ in 0..10 {
        let addr = frame.alloc(1).unwrap();
        frame.dealloc(addr, 1);
    }
    let addr1 = frame.alloc(1).unwrap();
    let addr2 = frame.alloc(1).unwrap();
    assert_ne!(addr1, addr2);
}

#[test]
fn test_frame_allocator_aligned() {
    let mut frame = FrameAllocator::<32>::new();
    frame.add_frame(1, 64);
    assert_eq!(
        frame.alloc_aligned(Layout::from_size_align(2, 4).unwrap()),
        Some(4)
    );
    assert_eq!(
        frame.alloc_aligned(Layout::from_size_align(2, 2).unwrap()),
        Some(2)
    );
    assert_eq!(
        frame.alloc_aligned(Layout::from_size_align(2, 1).unwrap()),
        Some(8)
    );
    assert_eq!(
        frame.alloc_aligned(Layout::from_size_align(1, 16).unwrap()),
        Some(16)
    );
}

// ---- C10c: split/merge used-bitmap invariant tests ---------------------

/// C10c: the used-bitmap pyramid and the free lists must agree — every
/// block in a class free list has its used bit clear, every clear bit
/// within the region names a listed block, no block is listed twice, and
/// nothing is listed outside the region. Runs over the private fields, so
/// it lives in the crate's own test module.
fn check_invariants<const ORDER: usize>(heap: &Heap<ORDER>) {
    use std::collections::HashSet;
    let base = heap.base;
    let region = heap.total;
    assert!(base != 0 && region > 0);
    for c in 4..ORDER {
        // Bitmap slot s names the (only) block whose slot index is
        // (addr - base) >> c. Free-list entries are truly 2^c-aligned, so
        // with an unaligned region base the slot grid is OFFSET from the
        // addresses — enumerate slots, not base + k*2^c addresses.
        let n_slots = (region + (1 << c) - 1) >> c;
        if n_slots == 0 {
            continue;
        }
        let mut slots: HashSet<usize> = HashSet::new();
        for b in heap.free_list[c].iter() {
            let b = b as usize;
            assert!(
                b >= base && b < base + region,
                "class {c}: block {b:#x} outside region [{base:#x}, {:#x})",
                base + region
            );
            let slot = (b - base) >> c;
            assert!(
                slots.insert(slot),
                "class {c}: two listed blocks share slot {slot} (one at {b:#x})"
            );
            assert!(
                !heap.test_used(c, b),
                "class {c}: listed block {b:#x} is marked used"
            );
        }
        for s in 0..n_slots {
            let clear = !heap.test_used(c, base + (s << c));
            assert_eq!(
                slots.contains(&s),
                clear,
                "class {c}: slot {s} (addr {:#x}) bit_clear={clear} but listed={}",
                base + (s << c),
                slots.contains(&s)
            );
        }
    }
}

/// Re-allocate the largest block currently free, then free it again.
fn realloc_largest<const ORDER: usize>(heap: &mut Heap<ORDER>) {
    let mut class = 0;
    for (i, l) in heap.free_list.iter().enumerate() {
        if !l.is_empty() {
            class = i;
        }
    }
    assert!(class >= 4, "nothing free to re-allocate");
    let layout = Layout::from_size_align(1 << class, 1 << class).unwrap();
    let p = heap.alloc(layout).unwrap();
    heap.dealloc(p, layout);
    check_invariants(heap);
}

/// repr(align) cannot be applied to a `static`; the wrapper carries it.
#[repr(align(4096))]
struct Aligned4K([u8; 4096]);

/// 4096-aligned region: a 16 B allocation must split the single class-12
/// block all the way down, and its dealloc must merge it all the way back
/// up — the max block must then be allocatable again. Without the C10c
/// split/merge bit fixes this fails: the right-hand children stay marked
/// used, dealloc refuses to merge them, and the 4096 B re-allocation
/// returns Err.
#[test]
fn test_c10c_split_merge_full_circle() {
    static mut SPACE: Aligned4K = Aligned4K([0; 4096]);
    let mut heap = Heap::<16>::new();
    let base = unsafe { SPACE.0.as_ptr() as usize };
    unsafe { heap.add_to_heap(base, base + 4096) };
    assert_eq!(heap.base, base);
    assert_eq!(heap.total, 4096);
    check_invariants(&heap);

    let a = heap
        .alloc(Layout::from_size_align(16, 16).unwrap())
        .unwrap();
    assert_eq!(a.as_ptr() as usize, base);
    check_invariants(&heap);

    heap.dealloc(a, Layout::from_size_align(16, 16).unwrap());
    check_invariants(&heap);
    assert_eq!(heap.free_list[12].iter().count(), 1, "16 B dealloc must merge back to one 4096 B block");

    let big = heap
        .alloc(Layout::from_size_align(4096, 4096).unwrap())
        .unwrap();
    assert_eq!(big.as_ptr() as usize, base);
    heap.dealloc(big, Layout::from_size_align(4096, 4096).unwrap());
    check_invariants(&heap);
}

/// Unaligned region with a non-power-of-two size: the rounded region tail
/// must not alias another row's bits, and all four ops must keep the
/// bitmap and the free lists consistent.
#[test]
fn test_c10c_unaligned_region() {
    static mut SPACE: [u8; 4000] = [0; 4000];
    let mut heap = Heap::<16>::new();
    let raw = unsafe { SPACE.as_ptr() as usize };
    let start = (raw + 3 + 15) & !15usize;
    let end = (raw + 4000) & !15usize;
    assert!(start < end);
    unsafe { heap.add_to_heap(start, end) };
    assert_eq!(heap.base, start);
    check_invariants(&heap);

    let mut blocks = std::vec::Vec::new();
    for &size in &[16usize, 64, 32, 128] {
        let layout = Layout::from_size_align(size, size).unwrap();
        blocks.push((heap.alloc(layout).unwrap(), layout));
        check_invariants(&heap);
    }
    // out-of-order dealloc, then the largest free block re-allocates
    for i in [2usize, 0, 3, 1] {
        let (p, layout) = blocks[i];
        heap.dealloc(p, layout);
        check_invariants(&heap);
    }
    realloc_largest(&mut heap);
}

/// Out-of-order dealloc of four 16 B blocks carved from the left edge of
/// a 4096-aligned region; every intermediate state must be consistent and
/// the final merge must restore the class-12 block.
#[test]
fn test_c10c_out_of_order_dealloc() {
    static mut SPACE: Aligned4K = Aligned4K([0; 4096]);
    let mut heap = Heap::<16>::new();
    let base = unsafe { SPACE.0.as_ptr() as usize };
    unsafe { heap.add_to_heap(base, base + 4096) };

    let layout16 = Layout::from_size_align(16, 16).unwrap();
    let mut blocks = std::vec::Vec::new();
    for _ in 0..4 {
        blocks.push(heap.alloc(layout16).unwrap());
    }
    check_invariants(&heap);
    // dealloc order: 1st, 3rd, 0th, 2nd
    for i in [1usize, 3, 0, 2] {
        heap.dealloc(blocks[i], layout16);
        check_invariants(&heap);
    }
    assert_eq!(heap.free_list[12].iter().count(), 1, "four 16 B frees must merge back to one 4096 B block");
}

/// Allocation failure returns Err (no panic, no recursion into the
/// allocator) and leaves the heap consistent.
#[test]
fn test_c10c_alloc_failure_returns_err() {
    static mut SPACE: Aligned4K = Aligned4K([0; 4096]);
    let mut heap = Heap::<16>::new();
    let base = unsafe { SPACE.0.as_ptr() as usize };
    unsafe { heap.add_to_heap(base, base + 4096) };

    let big = heap
        .alloc(Layout::from_size_align(4096, 4096).unwrap())
        .unwrap();
    assert!(heap.alloc(Layout::from_size_align(16, 16).unwrap()).is_err());
    assert!(heap.alloc(Layout::from_size_align(64, 64).unwrap()).is_err());
    check_invariants(&heap);

    heap.dealloc(big, Layout::from_size_align(4096, 4096).unwrap());
    check_invariants(&heap);
    let big2 = heap
        .alloc(Layout::from_size_align(4096, 4096).unwrap())
        .unwrap();
    heap.dealloc(big2, Layout::from_size_align(4096, 4096).unwrap());
    check_invariants(&heap);
}

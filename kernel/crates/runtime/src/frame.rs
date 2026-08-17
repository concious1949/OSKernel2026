use core::ops::Deref;

use alloc::{collections::VecDeque, vec::Vec};
use bit_field::{BitArray, BitField};
use log::info;
use polyhal::{
    PhysAddr, consts::VIRT_ADDR_START, pa, pagetable::PAGE_SIZE,
    timer::{get_freq, get_ticks},
};
use sync::Mutex;

pub const fn alignup(a: usize, b: usize) -> usize {
    a.div_ceil(b) * b
}

pub const fn aligndown(a: usize, b: usize) -> usize {
    a / b * b
}

#[derive(Clone, Copy, Debug)]
pub enum FrameReleaseClass {
    Unknown,
    UserMap,
    UserFault,
    ExecStaging,
    ReadBounce,
    WriteBounce,
    Ramfs,
    SharedMemory,
    Virtio,
}

#[derive(Debug)]
/// 页帧
///
/// 用这个代表一个已经被分配的页表，并且利用 Drop 机制保证页表能够顺利被回收
pub struct FrameTracker(pub PhysAddr, FrameReleaseClass);

impl FrameTracker {
    pub const fn new(paddr: PhysAddr) -> Self {
        Self(paddr, FrameReleaseClass::Unknown)
    }

    #[inline]
    pub fn with_release_class(mut self, class: FrameReleaseClass) -> Self {
        self.1 = class;
        self
    }

    #[inline]
    pub fn clear(&self) {
        self.0.clear_len(PAGE_SIZE);
    }

    /// Release a private scratch frame whose contents are never made visible.
    /// General frame ownership must continue through `Drop`, which clears the
    /// page before returning it to the allocator.
    pub fn release_without_clear(self) {
        let paddr = self.0;
        core::mem::forget(self);
        FRAME_ALLOCATOR.lock().dealloc(paddr);
    }
}

impl Drop for FrameTracker {
    fn drop(&mut self) {
        // User mappings are cleared or fully overwritten at each allocation
        // site before becoming visible again. Clearing them here repeats that
        // work on every unmap, COW teardown, and process exit. Keep all other
        // frame owners on the conservative clear-on-release path.
        if matches!(
            self.1,
            FrameReleaseClass::UserMap | FrameReleaseClass::UserFault
        ) {
        } else {
            self.clear();
        }
        FRAME_ALLOCATOR.lock().dealloc(self.0);
    }
}

impl Deref for FrameTracker {
    type Target = PhysAddr;

    fn deref(&self) -> &Self::Target {
        &self.0
    }
}

/// 页帧分布图
///
/// 利用页帧分布图保存页帧分配器中的空闲内存，并且利用 bitArray 记录页帧使用情况
pub struct FrameRegionMap {
    bits: Vec<usize>,
    next_free_word: usize,
    paddr: PhysAddr,
    paddr_end: PhysAddr,
    /// Released frames remain allocated for long enough that every hart has
    /// observed the page-table epoch that removed their former mapping.
    quarantine: VecDeque<(usize, u64)>,
}

impl FrameRegionMap {
    /// 创建页帧分布图
    ///
    /// start_addr: usize 空闲页帧起始地址
    /// end_addr: usize 空闲页帧结束地址
    #[inline]
    pub fn new(start_addr: usize, end_addr: usize) -> Self {
        let mut bits = vec![0usize; ((end_addr - start_addr) / PAGE_SIZE).div_ceil(64)];

        // set non-exists memory bit as 1
        for i in (end_addr - start_addr) / PAGE_SIZE..bits.len() * 64 {
            bits.set_bit(i, true);
        }

        // C10c: reserve the quarantine deque up front. At process exit the
        // ~1.5M-frame memset teardown pushes a burst of releases; the
        // deque's amortized doubling then allocates blocks that the
        // fragmented 256 MiB heap cannot serve (run37zc: 32768 B at
        // 2048 slots; run37zd: 1048576 B at 65536 slots with ~70 MiB
        // free). The 200 ms window at the exit burst rate holds at most
        // ~16-65K frames under TCG, so 65,536 slots (1 MiB, boot-time
        // heap) covers it; a push beyond the reservation force-drains the
        // whole deque instead of growing (run37zd's failure point).
        Self {
            bits,
            next_free_word: 0,
            paddr: pa!(start_addr),
            paddr_end: pa!(end_addr),
            quarantine: VecDeque::with_capacity(65536),
        }
    }

    /// 获取页帧分布图中没有使用的页帧数量
    #[inline]
    pub fn get_free_page_count(&self) -> usize {
        self.bits.iter().fold(0, |mut sum, x| {
            if *x == 0 {
                sum + 64
            } else {
                for i in 0..64 {
                    sum += match (*x).get_bit(i) {
                        true => 0,
                        false => 1,
                    };
                }
                sum
            }
        })
    }

    /// 在 `bitArray` 指定位置获取一个空闲的页
    ///
    /// index: usize 指定的位置 self.bits[index]
    #[inline]
    fn alloc_in_pos(&mut self, index: usize) -> Option<PhysAddr> {
        for bit_index in 0..64 {
            if !self.bits[index].get_bit(bit_index) {
                self.bits[index].set_bit(bit_index, true);
                return Some(pa!(self.paddr.raw() + (index * 64 + bit_index) * PAGE_SIZE));
            }
        }
        None
    }

    /// Release frames after a 200ms grace period. The stable counter returned
    /// by `get_ticks` runs at `get_freq`, rather than at the timer IRQ rate.
    fn flush_quarantine(&mut self) {
        let now = get_ticks();
        let window = (get_freq() as u64) / 5;
        while let Some(&(bit, released_at)) = self.quarantine.front() {
            if now.saturating_sub(released_at) < window {
                break;
            }
            self.bits[bit / 64].set_bit(bit % 64, false);
            self.quarantine.pop_front();
        }
        if let Some(&(bit, _)) = self.quarantine.front() {
            self.next_free_word = self.next_free_word.min(bit / 64);
        }
    }

    /// 申请一个空闲页
    #[inline]
    pub fn alloc(&mut self) -> Option<PhysAddr> {
        self.flush_quarantine();
        let word_count = self.bits.len();
        if word_count == 0 {
            return None;
        }
        for offset in 0..word_count {
            let index = (self.next_free_word + offset) % word_count;
            if self.bits[index] != usize::MAX {
                let frame = self.alloc_in_pos(index);
                if self.bits[index] == usize::MAX {
                    self.next_free_word = (index + 1) % word_count;
                } else {
                    self.next_free_word = index;
                }
                return frame;
            }
        }
        None
    }

    /// 申请多个空闲页, 空闲页是连续的
    ///
    /// pages: usize 要申请的页表数量
    #[allow(unused_assignments)]
    pub fn alloc_much(&mut self, pages: usize) -> Option<Vec<FrameTracker>> {
        self.flush_quarantine();
        let start_ppn = self.paddr.raw() / PAGE_SIZE;
        let end_ppn = self.paddr_end.raw() / PAGE_SIZE;
        if pages > end_ppn - start_ppn {
            return None;
        }
        if pages == 0 {
            return Some(Vec::new());
        }

        let mut run_start = 0;
        let mut run_len = 0;
        for bit in 0..end_ppn - start_ppn {
            if self.bits.get_bit(bit) {
                run_len = 0;
                continue;
            }

            if run_len == 0 {
                run_start = bit;
            }
            run_len += 1;
            if run_len != pages {
                continue;
            }

            let mut frames = Vec::new();
            for bit in run_start..run_start + pages {
                self.bits.set_bit(bit, true);
                frames.push(FrameTracker::new(pa!((start_ppn + bit) * PAGE_SIZE)));
            }
            return Some(frames);
        }
        None
    }

    /// 释放一个已经使用的页
    ///
    /// ppn: PhysPage 要释放的页的地址
    #[inline]
    pub fn dealloc(&mut self, paddr: PhysAddr) {
        // C10c: drain expired quarantine entries here too — the drain used
        // to happen only on alloc, so a pure munmap burst (the C239
        // fragment loop) grew the quarantine VecDeque unbounded (~32 B per
        // released frame) and leaked the kernel heap (run36u split-diag).
        self.flush_quarantine();
        let ppn = paddr.raw() / PAGE_SIZE;
        let start_ppn = self.paddr.raw() / PAGE_SIZE;
        let bit = ppn - start_ppn;
        // C10c: never grow the deque — a bulk release (process-exit frame
        // teardown) beyond the 65,536-slot reservation force-drains it
        // instead of doubling into the fragmented 256 MiB heap (run37zd:
        // `allocation of 1048576 bytes failed` on the doubling to 65536).
        if self.quarantine.len() >= self.quarantine.capacity() {
            while let Some(&(b, _)) = self.quarantine.front() {
                self.bits.set_bit(b, false);
                self.quarantine.pop_front();
            }
        }
        self.quarantine.push_back((bit, get_ticks()));
    }
}

/// 一个总的页帧分配器
pub struct FrameAllocator(Vec<FrameRegionMap>);

impl FrameAllocator {
    /// 创建一个空闲的页帧分配器
    #[inline]
    pub const fn new() -> Self {
        Self(Vec::new())
    }

    /// 将一块内存放在页帧分配器上
    ///
    /// start: usize 内存的起始地址
    /// end: usize 内存的结束地址
    #[inline]
    pub fn add_memory_region(&mut self, start: usize, end: usize) {
        self.0.push(FrameRegionMap::new(start, end));
    }

    /// 获取页帧分配器中空闲页表的数量
    ///
    /// 也就是对所有的页帧分布图中的内存进行和运算
    #[inline]
    pub fn get_free_page_count(&self) -> usize {
        self.0
            .iter()
            .fold(0, |sum, x| sum + x.get_free_page_count())
    }

    /// 申请一个空闲页
    #[inline]
    pub fn alloc(&mut self) -> Option<PhysAddr> {
        self.0.iter_mut().find_map(|frm| frm.alloc())
    }

    /// 申请多个空闲页, 空闲页是连续的
    ///
    /// pages: usize 要申请的页表数量
    /// 在多个页表分布图里查找
    #[inline]
    pub fn alloc_much(&mut self, pages: usize) -> Option<Vec<FrameTracker>> {
        for frm in &mut self.0 {
            let frame = frm.alloc_much(pages);
            if frame.is_some() {
                return frame;
            }
        }
        None
    }

    /// 释放一个页
    #[inline]
    pub fn dealloc(&mut self, paddr: PhysAddr) {
        for frm in &mut self.0 {
            if paddr >= frm.paddr && paddr < frm.paddr_end {
                frm.dealloc(paddr);
                break;
            }
        }
    }
}

impl Default for FrameAllocator {
    fn default() -> Self {
        Self::new()
    }
}

/// 一个总的页帧分配器
pub static FRAME_ALLOCATOR: Mutex<FrameAllocator> = Mutex::new(FrameAllocator::new());

pub fn add_frame_map(mut mm_start: usize, mut mm_end: usize) {
    mm_start = alignup(mm_start, PAGE_SIZE);
    mm_end = aligndown(mm_end, PAGE_SIZE);
    info!("add frame memory region {:#x} - {:#x}", mm_start, mm_end);

    FRAME_ALLOCATOR
        .lock()
        .add_memory_region(mm_start & !VIRT_ADDR_START, mm_end & !VIRT_ADDR_START);
}

/// 页帧分配器初始化
pub fn init() {
    info!("initialize frame allocator");

    // 确保帧分配器一定能工作
    assert!(
        !FRAME_ALLOCATOR.lock().0.is_empty(),
        "can't find frame to alloc"
    );
}

/// 申请一个持久化存在的页表，需要手动释放
pub unsafe fn frame_alloc_persist() -> Option<PhysAddr> {
    FRAME_ALLOCATOR.lock().alloc()
}

/// 手动释放一个页表
pub unsafe fn frame_unalloc(paddr: PhysAddr) {
    FRAME_ALLOCATOR.lock().dealloc(paddr)
}

/// 申请一个空闲页表
pub fn frame_alloc() -> Option<FrameTracker> {
    FRAME_ALLOCATOR.lock().alloc().map(FrameTracker::new)
}

/// 申请多个空闲连续页表
pub fn frame_alloc_much(pages: usize) -> Option<Vec<FrameTracker>> {
    FRAME_ALLOCATOR.lock().alloc_much(pages)
}

/// 获取空闲页表数量
pub fn get_free_pages() -> usize {
    FRAME_ALLOCATOR.lock().get_free_page_count()
}

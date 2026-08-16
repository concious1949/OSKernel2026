use alloc::{boxed::Box, collections::BTreeMap, sync::Arc, vec::Vec};
use core::{cmp::min, fmt::Debug, ops::{Index, IndexMut}};

use devices::PAGE_SIZE;
use fs::INodeInterface;
use polyhal::{MappingFlags, PageTable, VirtAddr};
use runtime::frame::FrameTracker;

/// Memory set for storing the memory and its map relation.
///
/// C10c step 3: the areas list is stored in FIXED ~256 KiB chunks instead
/// of one grow-by-doubling Vec — the single Vec's realloc to 2,097,152 x
/// 88 B (185 MiB, class 28) could never find a contiguous block in the
/// fragmented heap (run36y/36za; run36zf proved the clean OOM path). The
/// chunk allocation stays at or below buddy class 18 (256 KiB):
/// `with_capacity(CHUNK_CAP)` allocates exactly (Vec does not round), the
/// Vec never pushes past its capacity (a full chunk is closed, a new one
/// started), and the outer Vec<Vec<MemArea>> grows one chunk at a time.
/// Chunk size choice: at the 256 MiB production heap every larger chunk
/// class drains to ZERO mid-fragmentation while tens of MiB stay free
/// below it — class 20 (1 MiB) at run36zo/36zp (~1140 s), class 19
/// (512 KiB) at run36zq (~1170 s). The C239 storm's every-other-page
/// frees leave buddy buddies live, so freed blocks cannot recombine; a
/// 256 KiB demand is served from the class-18 pieces that every carved
/// block's split tree keeps in the free list. (The 512 MiB diagnostic
/// heap is unaffected: class 18 blocks are plentiful there.)
#[derive(Debug)]
pub struct MemSet {
    chunks: Vec<Vec<MemArea>>,
    /// Sortedness flag: `false` guarantees the list IS sorted by `start`
    /// (the invariant every `partition_point` probe and the `sub_area`
    /// walk assume); `true` means an append violated the tail rule and the
    /// list must be re-sorted before any probe/walk (`sort_rebuild`).
    /// Set by `push` (tail rule below); cleared by `sort_rebuild`, `new`
    /// and `clear`. `cow_fork` replays the parent's appends through `push`,
    /// so the child's flag tracks the parent's; `thread_clone` shares the
    /// whole `MemSet` (no flag to copy).
    unsorted: bool,
}

/// Areas per chunk: floor(256 KiB / MemArea) keeps the chunk allocation
/// at or below buddy class 18 regardless of MemArea's size.
const CHUNK_CAP: usize = (1 << 18) / core::mem::size_of::<MemArea>();

/// Outer chunks spine capacity, reserved up front (65,536 chunks =
/// 1.5 MiB) so its amortized doubling realloc can never fire in the
/// fragmented 256 MiB heap. run36zx proved the wall first (realloc to
/// 1024 x 24 B = 24576 B failed with ~76-80 MiB free); run37ze proved
/// 8,192 was still not enough — the storm's fallback chunks (per-chunk
/// capacities halving down to a single area) pushed the spine past the
/// reserve and the doubling to 16,384 x 24 B = 393216 B failed with
/// ~50 MiB free mid-fragmentation. 65,536 chunks need an average of only
/// ~30 areas per chunk for the C10 storm's ~2M areas, far below the real
/// mix of full 4,096-area chunks plus small fallback chunks. The reserve
/// is taken at task creation while the heap is still whole.
const CHUNK_SPINE_RESERVE: usize = 65536;

/// Smallest chunk the fallback allocator will try (1 area = 64 B at
/// MemArea 64 B). The C239 storm's every-other-page munmaps leave buddy
/// pairs live, so freed blocks never recombine: every chunk class drains
/// to an empty free list — 1 MiB (run36zo/36zp), 512 KiB (run36zq),
/// 256 KiB (run36zr), and even 4 KiB (run36zs, with ~80 MiB reported
/// free) — because the small-alloc churn carves every block down to the
/// 48-96 B classes and the freed tracker nodes pile up there. The chunk
/// allocator halves its request until the buddy can serve it; the
/// fallback chunks are few (the last ~100 of the storm), so their
/// per-chunk overhead is negligible.
const MIN_CHUNK_CAP: usize = 1;

/// Allocate a chunk Vec of `want` areas, halving the request until the
/// buddy can serve it. The areas list's total footprint is unchanged;
/// only the per-chunk granularity adapts to the heap's fragmentation.
/// A hard panic only when even 1 area cannot be allocated — the heap is
/// genuinely exhausted then.
fn alloc_chunk(want: usize) -> Vec<MemArea> {
    let mut level = want.max(MIN_CHUNK_CAP);
    loop {
        let mut c = Vec::new();
        if c.try_reserve_exact(level).is_ok() {
            return c;
        }
        if level <= MIN_CHUNK_CAP {
            panic!("C10: MemSet chunk alloc failed (level={level} areas)");
        }
        level /= 2;
    }
}

impl MemSet {
    pub fn new(vec: Vec<MemArea>) -> Self {
        // Chunk the incoming Vec; every chunk gets exactly its final
        // capacity (with_capacity allocates the exact layout, the buddy
        // rounds it to <= class 20), so no chunk ever reallocs. The spine
        // itself is reserved to CHUNK_SPINE_RESERVE so its doubling
        // realloc cannot hit the fragmented heap (run36zx).
        let mut chunks = Vec::with_capacity(CHUNK_SPINE_RESERVE);
        let mut it = vec.into_iter();
        while it.len() > 0 {
            let n = core::cmp::min(it.len(), CHUNK_CAP);
            let mut c = Vec::with_capacity(n);
            for _ in 0..n {
                c.push(it.next().expect("exact-size iterator"));
            }
            chunks.push(c);
        }
        Self {
            chunks,
            unsorted: false,
        }
    }

    pub fn len(&self) -> usize {
        self.chunks.iter().map(|c| c.len()).sum()
    }

    pub fn iter(&self) -> impl Iterator<Item = &MemArea> {
        self.chunks.iter().flat_map(|c| c.iter())
    }

    pub fn iter_mut(&mut self) -> impl Iterator<Item = &mut MemArea> {
        self.chunks.iter_mut().flat_map(|c| c.iter_mut())
    }

    /// Append one area. The last chunk is closed at its capacity and a
    /// new fixed-capacity chunk is started (with the size-fallback
    /// allocator), so no chunk Vec ever reallocs.
    ///
    /// Tail rule (C14): in a sorted list the tail IS the max start, so an
    /// append at or above the previous tail cannot unsort it, while an
    /// append BELOW it can — that sets `unsorted`. A flagged list stays
    /// flagged until `sort_rebuild`; in-place start RAISES (head cuts in
    /// `sub` / `protect_area_range`) only increase keys and cannot unsort,
    /// so no raise tracking is needed.
    pub fn push(&mut self, area: MemArea) {
        let tail_start = self
            .chunks
            .last()
            .and_then(|c| c.last())
            .map(|a| a.start);
        let unsorts = tail_start.is_some_and(|t| area.start < t);
        if self
            .chunks
            .last()
            .is_none_or(|c| c.len() == c.capacity())
        {
            self.chunks.push(alloc_chunk(CHUNK_CAP));
        }
        self.chunks.last_mut().expect("just pushed a chunk").push(area);
        if unsorts {
            self.unsorted = true;
        }
    }

    pub fn extend(&mut self, areas: Vec<MemArea>) {
        for a in areas {
            self.push(a);
        }
    }

    /// Drop every chunk buffer — clear() must release the inner Vec
    /// allocations (exec/exit must not retain hundreds of MiB).
    pub fn clear(&mut self) {
        self.chunks.clear();
        self.unsorted = false;
    }

    /// Re-sort the whole list by `start` and rebuild the chunk layout
    /// (called from `sub_area` when the tail rule fired).
    ///
    /// Per-chunk in-place `sort_unstable_by_key` (core::slice, alloc-free),
    /// then a k-way merge of the chunk runs into fresh fixed-capacity
    /// chunks via `alloc_chunk` (<= 256 KiB) — NOT one giant Vec (the C10
    /// 256 MiB heap-fragmentation failure mode). Each step scans the k
    /// chunk TAILS for the max `start` and `pop()`s it (O(1), no clone, no
    /// front-memmove, order-preserving), emitting descending; the emitted
    /// chunks and the chunk order are then reversed to restore ascending.
    /// (The pre-C14b version used `swap_remove(0)` on the min head, which
    /// scrambled the chunk and produced an unsorted "sorted" list — the
    /// LA OJ-shape storm root cause.) The output spine is reserved
    /// best-effort with try_reserve; on failure it grows by plain push
    /// (rare: this runs only after an unsorted append, on lists far below
    /// the C10 storm's size). Emitted chunks are never empty, so the
    /// partition_point spine (last element of every chunk) stays valid.
    /// Clears the flag.
    fn sort_rebuild(&mut self) {
        if self.chunks.is_empty() {
            self.unsorted = false;
            return;
        }
        for c in &mut self.chunks {
            c.sort_unstable_by_key(|a| a.start);
        }
        let k = self.chunks.len();
        let total = self.len();
        let mut out: Vec<Vec<MemArea>> = Vec::new();
        let _ = out.try_reserve_exact(k);
        let mut cur = alloc_chunk(CHUNK_CAP);
        for _ in 0..total {
            // C14b: pick the MAX-start chunk tail and `pop()` it (O(1), no
            // front-memmove) instead of `swap_remove(0)` — swap_remove
            // replaced the head with the chunk's LAST element, scrambling
            // the chunk so the min-head merge emitted out of order (LA
            // OJ-shape storm: 6224 inversions on 6228 areas after rebuild;
            // sub_area walks then broke at an in-order area and missed
            // overlapping VMAs — vma-permission-denied storms).
            let mut best_ci = 0usize;
            let mut best_start = None;
            for ci in 0..k {
                if let Some(a) = self.chunks[ci].last() {
                    if best_start.is_none_or(|b| a.start > b) {
                        best_start = Some(a.start);
                        best_ci = ci;
                    }
                }
            }
            let area = self
                .chunks[best_ci]
                .pop()
                .expect("non-exhausted chunk in sort_rebuild");
            cur.push(area);
            if cur.len() == cur.capacity() {
                out.push(core::mem::replace(&mut cur, alloc_chunk(CHUNK_CAP)));
            }
        }
        if !cur.is_empty() {
            out.push(cur);
        }
        // `pop` emitted descending (largest start first); reverse every
        // chunk and the chunk order to restore the ascending layout the
        // sub_area walk and the partition_point spine assume.
        for c in &mut out {
            c.reverse();
        }
        out.reverse();
        self.chunks = out;
        self.unsorted = false;
    }

    /// Debug builds only: verify the sortedness invariant the probes and
    /// the `sub_area` walk assume (zero cost in release builds).
    #[cfg(debug_assertions)]
    fn debug_sorted(&self) -> bool {
        let mut prev = None;
        for a in self.iter() {
            if let Some(p) = prev {
                if p > a.start {
                    return false;
                }
            }
            prev = Some(a.start);
        }
        true
    }

    pub fn overlapping(&self, start: usize, end: usize) -> bool {
        self.iter().find(|x| x.overlapping(start, end)).is_some()
    }

    /// Global partition_point over the chunked list.
    ///
    /// Two-level: binary search the CHUNK SPINE (each chunk's last area —
    /// monotonic for the usual globally-sorted list), then slice-partition
    /// inside the boundary chunk. ~log2(chunks) + log2(CHUNK_CAP)
    /// comparisons, matching the old single-Vec slice::partition_point.
    /// (run36zg/36zh RED: a linear chunk walk cost ~45x more per fault and
    /// the storms blew the group budget.) For the unsorted-stack case the
    /// spine stays monotonic (the stack is inside chunk 0, its last area
    /// is unaffected); the callers' get(pp) probe misses and they fall
    /// back to the linear find — the same behavior the whole-list binary
    /// search had.
    pub fn partition_point<P: FnMut(&MemArea) -> bool>(&self, mut pred: P) -> usize {
        let mut lo = 0usize;
        let mut hi = self.chunks.len();
        while lo < hi {
            let mid = (lo + hi) / 2;
            let c = &self.chunks[mid];
            if pred(&c[c.len() - 1]) {
                lo = mid + 1; // this whole chunk satisfies pred
            } else {
                hi = mid; // boundary at or before this chunk
            }
        }
        if lo == self.chunks.len() {
            return self.len();
        }
        let offset: usize = self.chunks[..lo].iter().map(|c| c.len()).sum();
        offset + self.chunks[lo].partition_point(pred)
    }

    pub fn get(&self, i: usize) -> Option<&MemArea> {
        let mut i = i;
        for c in &self.chunks {
            if i < c.len() {
                return c.get(i);
            }
            i -= c.len();
        }
        None
    }

    pub fn get_mut(&mut self, i: usize) -> Option<&mut MemArea> {
        let mut i = i;
        for c in &mut self.chunks {
            if i < c.len() {
                return c.get_mut(i);
            }
            i -= c.len();
        }
        None
    }

    pub fn sub_area(&mut self, start: usize, end: usize, pt: &PageTable) {
        // C14: the probe + walk below are only correct on a list sorted by
        // start. An unsorted append (tail rule) is repaired here, before
        // any probe runs — the OJ LA rustc SIGSEGV storm root cause: the
        // walk broke at an in-order area (start >= end) and never visited
        // an appended stale PROT_NONE VMA, which then shadowed a write
        // (vma-permission-denied, serial-identical first-fault).
        if self.unsorted {
            self.sort_rebuild();
        }
        // Debug builds only (the check is compiled out in release).
        #[cfg(debug_assertions)]
        {
            debug_assert!(self.debug_sorted());
        }
        let mut new_set = Vec::new();
        // C10: locate the first overlapping area by binary search instead
        // of scanning the whole list — the C239 fragment loop munmaps every
        // other page of a ~250K-VMA region, which made the full-list scan
        // quadratic. The areas are usually sorted by start, but the stack
        // area is created at task creation ahead of the lower exec
        // mappings, so fall back to the linear find on a partition miss.
        let first = {
            let pp = self.partition_point(|area| area.start + area.len <= start);
            if self
                .get(pp)
                .is_some_and(|a| a.start < end && a.start + a.len > start)
            {
                pp
            } else {
                self.iter()
                    .position(|a| a.start < end && a.start + a.len > start)
                    .unwrap_or(self.len())
            }
        };
        // Locate the chunk holding global index `first`, then walk the
        // remaining chunks in order with the same stop rule as the old
        // single-Vec loop: process areas while their start < end; drop
        // empty left areas in place (shift is bounded by one chunk).
        let mut remaining = first;
        let mut ci = 0;
        while ci < self.chunks.len() && remaining >= self.chunks[ci].len() {
            remaining -= self.chunks[ci].len();
            ci += 1;
        }
        while ci < self.chunks.len() {
            let chunk = &mut self.chunks[ci];
            let mut i = remaining;
            while i < chunk.len() && chunk[i].start < end {
                let res = chunk[i].sub(start, end, pt);
                if let Some(new_area) = res {
                    new_set.push(new_area);
                }
                if chunk[i].len == 0 {
                    chunk.remove(i);
                } else {
                    i += 1;
                }
            }
            // Snapshot the outcome before mutating `chunks`: an emptied
            // chunk is pruned (the partition_point spine indexes the last
            // element of every chunk and must never see an empty one).
            let empty = chunk.is_empty();
            let stopped = i < chunk.len();
            if empty {
                self.chunks.remove(ci);
                // The next chunk shifts into `ci` — its areas must be
                // processed from index 0 (run36zi: keeping the stale
                // `remaining` here skipped the shifted chunk's head).
                remaining = 0;
            } else if stopped {
                break;
            } else {
                ci += 1;
                remaining = 0;
            }
        }
        self.extend(new_set);
    }
}

impl Index<usize> for MemSet {
    type Output = MemArea;

    fn index(&self, i: usize) -> &Self::Output {
        self.get(i).expect("MemSet index out of bounds")
    }
}

impl IndexMut<usize> for MemSet {
    fn index_mut(&mut self, i: usize) -> &mut Self::Output {
        self.get_mut(i).expect("MemSet index out of bounds")
    }
}

#[derive(Clone, PartialEq, Debug, Copy)]
pub enum MemType {
    CodeSection,
    Stack,
    Mmap,
    Shared,
    ShareFile,
}

#[derive(Clone)]
pub struct MapTrack {
    pub vaddr: VirtAddr,
    pub tracker: Arc<FrameTracker>,
}

impl Debug for MapTrack {
    fn fmt(&self, f: &mut core::fmt::Formatter<'_>) -> core::fmt::Result {
        f.write_fmt(format_args!(
            "{:#x} -> {:#x}",
            self.vaddr.raw(),
            self.tracker.0.raw()
        ))
    }
}

/// Per-area tracker storage. C10c memory fix: the fragment munmap splits
/// create ~500K single-page left areas; a BTreeMap per area cost one ~512 B
/// buddy block each (~260 MiB total — run36o OOM). Small maps are inline:
/// only >1-entry maps allocate the BTreeMap.
#[derive(Clone, Debug)]
pub enum TrackerMap {
    Empty,
    One(MapTrack),
    Many(BTreeMap<usize, MapTrack>),
}

impl Default for TrackerMap {
    fn default() -> Self {
        TrackerMap::Empty
    }
}

impl TrackerMap {
    pub fn new() -> Self {
        TrackerMap::Empty
    }

    #[inline]
    pub fn len(&self) -> usize {
        match self {
            TrackerMap::Empty => 0,
            TrackerMap::One(_) => 1,
            TrackerMap::Many(m) => m.len(),
        }
    }

    #[inline]
    pub fn get(&self, key: &usize) -> Option<&MapTrack> {
        match self {
            TrackerMap::Empty => None,
            TrackerMap::One(t) if t.vaddr.raw() == *key => Some(t),
            TrackerMap::One(_) => None,
            TrackerMap::Many(m) => m.get(key),
        }
    }

    /// Iterate trackers (msync writeback scan; rare path).
    pub fn iter(&self) -> Box<dyn Iterator<Item = &MapTrack> + '_> {
        match self {
            TrackerMap::Empty => Box::new(core::iter::empty()),
            TrackerMap::One(t) => Box::new(core::iter::once(t)),
            TrackerMap::Many(m) => Box::new(m.values()),
        }
    }

    #[inline]
    pub fn get_mut(&mut self, key: &usize) -> Option<&mut MapTrack> {
        match self {
            TrackerMap::Empty => None,
            TrackerMap::One(t) if t.vaddr.raw() == *key => Some(t),
            TrackerMap::One(_) => None,
            TrackerMap::Many(m) => m.get_mut(key),
        }
    }

    /// Insert a tracker keyed by its page-aligned vaddr; returns the
    /// replaced tracker on a duplicate key.
    pub fn insert(&mut self, tracker: MapTrack) -> Option<MapTrack> {
        let key = tracker.vaddr.raw();
        match self {
            TrackerMap::Empty => {
                *self = TrackerMap::One(tracker);
                None
            }
            TrackerMap::One(t) => {
                if t.vaddr.raw() == key {
                    return Some(tracker);
                }
                // Upgrade: BOTH trackers go into the BTreeMap. (The naive
                // mem::replace put the new tracker into the One slot, then
                // overwriting self dropped it — the new page was never
                // tracked, breaking COW.)
                let mut m = BTreeMap::new();
                let old = core::mem::replace(t, tracker);
                m.insert(old.vaddr.raw(), old);
                let new = match core::mem::replace(self, TrackerMap::Empty) {
                    TrackerMap::One(t) => t,
                    _ => unreachable!(),
                };
                m.insert(new.vaddr.raw(), new);
                *self = TrackerMap::Many(m);
                None
            }
            TrackerMap::Many(m) => m.insert(key, tracker),
        }
    }

    /// Split at `key`: self keeps trackers with key < split; the returned
    /// map holds the rest.
    pub fn split_off(&mut self, key: &usize) -> TrackerMap {
        match self {
            TrackerMap::Empty => TrackerMap::Empty,
            TrackerMap::One(t) => {
                if t.vaddr.raw() < *key {
                    TrackerMap::Empty
                } else {
                    let one = match core::mem::replace(self, TrackerMap::Empty) {
                        TrackerMap::One(t) => t,
                        _ => unreachable!(),
                    };
                    TrackerMap::One(one)
                }
            }
            TrackerMap::Many(m) => {
                let right = TrackerMap::Many(m.split_off(key));
                // C10c memory: a split leaving a single tracker in the left
                // map must downgrade it to the inline One variant — the
                // fragment munmaps create ~500K one-tracker left areas, and
                // each 1-entry BTreeMap kept a ~512 B buddy block (the
                // run36o/36q-v ~93 MiB accounting gap).
                if m.len() == 1 {
                    let mut left = core::mem::replace(m, BTreeMap::new());
                    let t = left.values().next().expect("len==1").clone();
                    left.clear();
                    *self = TrackerMap::One(t);
                }
                right
            }
        }
    }

    /// Move all trackers of `other` into self (keys are disjoint).
    pub fn extend(&mut self, other: TrackerMap) {
        match other {
            TrackerMap::Empty => {}
            TrackerMap::One(t) => {
                self.insert(t);
            }
            TrackerMap::Many(m) => {
                for (_, t) in m {
                    self.insert(t);
                }
            }
        }
    }

    pub fn values(&self) -> impl Iterator<Item = &MapTrack> {
        match self {
            TrackerMap::Empty => TrackerValues::Empty,
            TrackerMap::One(t) => TrackerValues::One(core::iter::once(t)),
            TrackerMap::Many(m) => TrackerValues::Many(m.values()),
        }
    }

    pub fn values_mut(&mut self) -> impl Iterator<Item = &mut MapTrack> {
        match self {
            TrackerMap::Empty => TrackerValuesMut::Empty,
            TrackerMap::One(t) => TrackerValuesMut::One(core::iter::once(t)),
            TrackerMap::Many(m) => TrackerValuesMut::Many(m.values_mut()),
        }
    }
}

enum TrackerValues<'a> {
    Empty,
    One(core::iter::Once<&'a MapTrack>),
    Many(alloc::collections::btree_map::Values<'a, usize, MapTrack>),
}

impl<'a> Iterator for TrackerValues<'a> {
    type Item = &'a MapTrack;
    fn next(&mut self) -> Option<Self::Item> {
        match self {
            TrackerValues::Empty => None,
            TrackerValues::One(i) => i.next(),
            TrackerValues::Many(i) => i.next(),
        }
    }
}

enum TrackerValuesMut<'a> {
    Empty,
    One(core::iter::Once<&'a mut MapTrack>),
    Many(alloc::collections::btree_map::ValuesMut<'a, usize, MapTrack>),
}

impl<'a> Iterator for TrackerValuesMut<'a> {
    type Item = &'a mut MapTrack;
    fn next(&mut self) -> Option<Self::Item> {
        match self {
            TrackerValuesMut::Empty => None,
            TrackerValuesMut::One(i) => i.next(),
            TrackerValuesMut::Many(i) => i.next(),
        }
    }
}

/// Optional file backing for a `MemArea`: the mapped file, the file offset
/// of the area's first byte, and the mapping's original FILE END (first
/// byte past the mapped file range). Boxed and optional so anonymous areas
/// (the C239 fragment storm is ~all anonymous) cost 8 B instead of 24 B.
/// The end stays constant across area splits (each segment's file range is
/// [offset', file_end)); writeback never extends the file past it, so the
/// MAP_SHARED last page only writes the requested range, not the full page
/// (C11: no page-boundary file growth).
#[derive(Clone)]
pub struct FileAreaMeta {
    pub file: Arc<dyn INodeInterface>,
    pub offset: usize,
    pub file_end: usize,
}

#[derive(Clone)]
pub struct MemArea {
    /// MappingFlags occupy bits 0..10 (polyhal defines bits 0-9); the
    /// MemType tag lives in bits 10..14. Packing 88 B -> 64 B so the
    /// 256 MiB production heap holds the C239 fragment storm (run36zo:
    /// the 1 MiB MemSet chunk alloc failed with ~30-45 MiB free).
    pub flags_mtype: u64,
    /// Page tracker map keyed by page-aligned `vaddr.raw()`. C10 liveness
    /// fix: the old linear find made a 4 GB mmap fault storm (1M pages,
    /// faulted in order) O(K) per fault and O(K^2) overall while holding
    /// the pcb Mutex — the exec hang and the ax-io freeze (executor
    /// exit_code spin) share that root. A HashMap alternative was rejected:
    /// its doubling table (~35-70 MB) outgrew the 256 MB kernel heap at
    /// ~500K pages. C10b: the sorted Vec's split path copied trackers and
    /// OOM'd the 512 MiB heap (run33/run34); a BTreeMap splits with two
    /// O(log n) `split_off` calls — every MapTrack exists exactly once, no
    /// copy, no per-munmap allocation. C10c memory: small maps are inline
    /// (TrackerMap::One) so the fragment splits' single-page left areas
    /// cost 24 B instead of one ~512 B buddy block each (run36o OOM).
    pub mtrackers: TrackerMap,
    pub file_meta: Option<Box<FileAreaMeta>>,
    pub start: usize,
    pub len: usize,
}

const MTYPE_SHIFT: u32 = 10;
const MTYPE_MASK: u64 = 0xF;

impl MemArea {
    /// Pack the MemType tag + mapping flags into the compact `flags_mtype`
    /// word (flags in bits 0..10, tag in bits 10..14).
    #[inline]
    pub fn packed(mtype: MemType, flags: MappingFlags) -> u64 {
        flags.bits() | ((mtype as u64) << MTYPE_SHIFT)
    }

    #[inline]
    pub fn flags(&self) -> MappingFlags {
        MappingFlags::from_bits_truncate(self.flags_mtype)
    }

    #[inline]
    pub fn mtype(&self) -> MemType {
        match (self.flags_mtype >> MTYPE_SHIFT) & MTYPE_MASK {
            0 => MemType::CodeSection,
            1 => MemType::Stack,
            2 => MemType::Mmap,
            3 => MemType::Shared,
            4 => MemType::ShareFile,
            _ => unreachable!("C10: bad MemType tag"),
        }
    }

    #[inline]
    pub fn set_flags(&mut self, flags: MappingFlags) {
        self.flags_mtype = (self.flags_mtype & (MTYPE_MASK << MTYPE_SHIFT)) | flags.bits();
    }

    #[inline]
    pub fn file(&self) -> Option<&Arc<dyn INodeInterface>> {
        self.file_meta.as_ref().map(|m| &m.file)
    }

    #[inline]
    pub fn file_offset(&self) -> usize {
        self.file_meta.as_ref().map_or(0, |m| m.offset)
    }

    /// Insert a tracker keyed by its page-aligned vaddr. A duplicate key
    /// is a bug (each page exists at most once per area) — reject it loudly
    /// instead of silently leaking the previous frame.
    #[inline]
    pub fn tracker_insert(&mut self, tracker: MapTrack) {
        let key = tracker.vaddr.raw();
        debug_assert_eq!(key, tracker.vaddr.floor().raw());
        assert!(
            self.mtrackers.insert(tracker).is_none(),
            "C10: duplicate tracker key {:#x}",
            key
        );
    }

    /// Build the tracker map from a fresh, contiguous run of trackers (one
    /// per mapped page). Keys are unique by construction; asserted anyway.
    pub fn tracker_map(trackers: Vec<MapTrack>) -> TrackerMap {
        let mut map = TrackerMap::new();
        for tracker in trackers {
            assert!(
                map.insert(tracker).is_none(),
                "C10: duplicate tracker key in map_frames run"
            );
        }
        map
    }
}

impl Debug for MemArea {
    fn fmt(&self, f: &mut core::fmt::Formatter<'_>) -> core::fmt::Result {
        f.debug_struct("MemArea")
            .field("mtype", &self.mtype())
            .field("flags", &self.flags())
            .field("mtrackers", &self.mtrackers)
            .field("start", &self.start)
            .field("len", &self.len)
            .finish()
    }
}

impl MemArea {
    /// Check the memory is overlapping.
    pub fn overlapping(&self, start: usize, end: usize) -> bool {
        let self_end = self.start + self.len;
        let res =
            !((start <= self.start && end <= self.start) || (start >= self_end && end >= self_end));
        res
    }

    /// write page to file (bounded to the mapping's original file range:
    /// the last partial page never extends the file to a page boundary).
    pub fn write_page(&self, mtracker: &MapTrack) {
        let meta = self.file_meta.as_ref().expect("write_page: area has no file");
        let offset = mtracker.vaddr.raw() + meta.offset - self.start;
        let wlen = core::cmp::min(PAGE_SIZE, meta.file_end.saturating_sub(offset));
        if wlen == 0 {
            return;
        }
        meta.file
            .writeat(offset, mtracker.tracker.0.slice_mut_with_len(wlen))
            .expect("can't write data back to mapped file.");
    }

    /// Sub the memory from this memory area.
    /// the return value indicates whether the memory is splited.
    pub fn sub(&mut self, start: usize, end: usize, pt: &PageTable) -> Option<MemArea> {
        if !self.overlapping(start, end) {
            return None;
        }
        let old_start = self.start;
        let old_offset = self.file_offset();
        let range = self.start..self.start + self.len;
        let jrange = start..end;
        // C10b: shared file mappings with W write their pages back before
        // the pages are dropped.
        let writeback = self.mtype() == MemType::ShareFile
            && self.flags().contains(MappingFlags::W)
            && self.file_meta.is_some();

        if range.contains(&start) && range.contains(&end) {
            self.len = start - self.start;
            let new_area_range = end..range.end;

            // Three-way split with two O(log n) BTreeMap splits: left
            // (< start) stays in this area, middle [start, end) is written
            // back/unmapped/dropped exactly once, right (>= end) moves to
            // the new VMA. Every MapTrack exists exactly once — no copy, no
            // duplicate holding, no per-munmap allocation (the run33/34
            // OOM root: mem::take + left-segment to_vec per munmap).
            let mut middle = self.mtrackers.split_off(&start);
            let right = middle.split_off(&end);
            let mid = middle.len();
            for tracker in middle.values() {
                if writeback {
                    self.write_page(tracker);
                }
                pt.unmap_page(tracker.vaddr);
            }
            executor::tlb_epoch_bump();
            let mut file_meta = self.file_meta.clone();
            if let Some(m) = file_meta.as_mut() {
                m.offset = old_offset + end - old_start;
            }
            return Some(MemArea {
                mtrackers: right,
                file_meta,
                flags_mtype: self.flags_mtype,
                start: end,
                len: new_area_range.len(),
            });
        }

        if jrange.contains(&self.start) && jrange.contains(&range.end) {
            self.len = 0;
            // TIPS: This area will be remove outside this function.
            // So return the None.
            let trackers = core::mem::take(&mut self.mtrackers);
            for tracker in trackers.values() {
                if writeback {
                    self.write_page(tracker);
                }
                pt.unmap_page(tracker.vaddr);
            }
            executor::tlb_epoch_bump();
            return None;
        }

        if range.contains(&start) {
            // self.len = cmp::min(start - self.start, self.len);
            self.len = start - self.start;
            // Tail cut: keep trackers < start, drop [start, range.end).
            let mut tail = self.mtrackers.split_off(&start);
            for tracker in tail.values() {
                if writeback {
                    self.write_page(tracker);
                }
                pt.unmap_page(tracker.vaddr);
            }
        } else if jrange.contains(&self.start) {
            self.len = self.start + self.len - end;
            if let Some(m) = self.file_meta.as_mut() {
                m.offset += end - self.start;
            }
            self.start = end;
            // Head cut: keep trackers >= end, drop [self.start, end).
            let mut trackers = core::mem::take(&mut self.mtrackers);
            self.mtrackers = trackers.split_off(&end);
            for tracker in trackers.values() {
                if writeback {
                    self.write_page(tracker);
                }
                pt.unmap_page(tracker.vaddr);
            }
        }
        executor::tlb_epoch_bump();
        None
    }

    /// Check the memory area whether contains the specified address.
    pub fn contains(&self, addr: usize) -> bool {
        self.start <= addr && addr < self.start + self.len
    }
}

impl Drop for MemArea {
    fn drop(&mut self) {
        match self.mtype() {
            MemType::ShareFile if self.flags().contains(MappingFlags::W) => {
                let start = self.start;
                let len = self.len;
                let meta = self.file_meta.as_ref().expect("ShareFile area has no file");
                for tracker in self.mtrackers.values() {
                    if Arc::strong_count(&tracker.tracker) > 1 {
                        continue;
                    }

                    let offset = tracker.vaddr.raw() - start;
                    // Bound by both the remaining mapping and the original
                    // file range (no page-boundary file growth, C11).
                    let wlen = min(
                        min(len - offset, PAGE_SIZE),
                        meta.file_end.saturating_sub(meta.offset + offset),
                    );
                    if wlen == 0 {
                        continue;
                    }

                    meta.file
                        .writeat(meta.offset + offset, tracker.tracker.0.slice_mut_with_len(wlen))
                        .expect("can't write data to file at drop");
                }
            }
            _ => {}
        }
    }
}

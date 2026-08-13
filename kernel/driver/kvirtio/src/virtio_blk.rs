use alloc::sync::Arc;
use alloc::vec::Vec;
use devices::device::{BlkDriver, DeviceType, Driver};
use devices::{
    frame_alloc_much, register_device_irqs, utils::virt_to_phys, FrameReleaseClass, Mutex,
    PAGE_SIZE,
};
use virtio_drivers::device::blk::VirtIOBlk;
use virtio_drivers::transport::Transport;

use super::virtio_impl::HalImpl;

#[cfg(feature = "c11diag")]
use polyhal::println;

pub struct VirtIOBlock<T: Transport> {
    inner: Mutex<VirtIOBlk<HalImpl, T>>,
    irqs: Vec<u32>,
}

unsafe impl<T: Transport> Sync for VirtIOBlock<T> {}
unsafe impl<T: Transport> Send for VirtIOBlock<T> {}

impl<T: Transport + 'static> Driver for VirtIOBlock<T> {
    fn interrupts(&self) -> &[u32] {
        &self.irqs
    }

    fn get_id(&self) -> &str {
        "virtio-blk"
    }

    fn get_device_wrapper(self: Arc<Self>) -> DeviceType {
        DeviceType::BLOCK(self.clone())
    }
}

/// Return whether one virtio descriptor can safely cover this virtual slice
/// as a single physically contiguous DMA range.
///
/// C13: contiguity is decided by the pages the byte range ACTUALLY SPANS,
/// not by its length. A slice starting inside a page crosses a page boundary
/// whenever `start_offset + len` runs past it — `len <= PAGE_SIZE` proves
/// nothing (a 4096-byte slice at offset 512 spans two pages; a single
/// descriptor then takes the last 512 bytes from the adjacent physical frame
/// whatever it holds — the C13 first_bad=3592 write corruption signature).
/// The start page must translate, and every boundary the range actually
/// crosses must continue the start page's physical run: `phys(boundary) ==
/// start_phys + (boundary - ptr)`. Any missing page, overflowing byte range,
/// or discontinuity rejects the slice to the C239 bounce.
fn dma_safe_slice(ptr: usize, len: usize) -> bool {
    // Empty slices need no DMA; accept them.
    if len == 0 {
        return true;
    }
    // The byte range must not overflow the address space.
    let Some(end) = ptr.checked_add(len) else {
        return false;
    };
    // The start page must translate.
    let Some(start_phys) = virt_to_phys(ptr) else {
        return false;
    };
    // Walk every page boundary the range actually crosses; the first one is
    // the end of the start page. Overflow while rounding up rejects too.
    let Some(first_boundary) = ptr
        .checked_add(PAGE_SIZE - 1)
        .map(|p| p & !(PAGE_SIZE - 1))
    else {
        return false;
    };
    let mut boundary = first_boundary;
    while boundary < end {
        let Some(phys) = virt_to_phys(boundary) else {
            return false;
        };
        if phys != start_phys + (boundary - ptr) {
            return false;
        }
        let Some(next) = boundary.checked_add(PAGE_SIZE) else {
            return false;
        };
        boundary = next;
    }
    true
}

/// C11 diagnostic probes (feature `c11diag` only; NEVER in a candidate).
/// Behavior-invariant: no locks added, no allocation, rate-bounded prints.
#[cfg(feature = "c11diag")]
mod c11diag {
    use super::*;
    use core::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
    use devices::utils::fnv1a32;

    // Write-order ring of per-sector hashes. NO slot indexing: a sector's
    // record stays until the ring wraps past it, so the read-back compare
    // cannot collide with a different sector (the 65,536-slot map produced
    // false READBACK-MISMATCHES in the reused device region). The compare
    // searches backward from the newest write (the just-written archive is
    // the newest at read-back time), bounded to SEARCH_LEN entries.
    const WRING: usize = 65536;
    const SEARCH_LEN: usize = 8192;
    // pack: bit0 valid | bits1-32 sector | bits33-63 hash(31 bits)
    static WREC: [AtomicU64; WRING] = [const { AtomicU64::new(0) }; WRING];
    static WHEAD: AtomicUsize = AtomicUsize::new(0);
    static N_NOREC: AtomicUsize = AtomicUsize::new(0);
    // Bounded counter for the SPAN-MISCLASSIFIED report (16 prints).
    static SPAN_MISCLASS: AtomicUsize = AtomicUsize::new(0);

    /// Actual-span continuity walk + full-buffer commit hash of a write slice.
    pub fn record_slice(block_id: usize, buf: &[u8]) -> u32 {
        check_slice(block_id, buf, true);
        fnv1a32(buf)
    }

    /// Per-sector hashes of a buffer being committed to the device,
    /// appended in write order.
    pub fn record_write(sector: usize, buf: &[u8]) {
        let mut off = 0;
        while off < buf.len() {
            let len = core::cmp::min(SECTOR_SIZE, buf.len() - off);
            let sec = sector + off / SECTOR_SIZE;
            let h = fnv1a32(&buf[off..off + len]) & 0x7FFF_FFFF;
            let idx = WHEAD.fetch_add(1, Ordering::Relaxed) % WRING;
            WREC[idx].store(1 | ((sec as u64) << 1) | ((h as u64) << 33), Ordering::Relaxed);
            off += len;
        }
    }

    /// Compare a read-back buffer against the recorded write hashes
    /// (backward search in write order; not-found is counted, not
    /// reported as a mismatch).
    pub fn check_read(sector: usize, buf: &[u8]) {
        let mut off = 0;
        while off < buf.len() {
            let len = core::cmp::min(SECTOR_SIZE, buf.len() - off);
            let sec = sector + off / SECTOR_SIZE;
            let h = fnv1a32(&buf[off..off + len]) & 0x7FFF_FFFF;
            let head = WHEAD.load(Ordering::Relaxed);
            let mut found = false;
            let mut mismatched = false;
            for k in 0..SEARCH_LEN {
                let idx = (head.wrapping_sub(k + 1)) % WRING;
                let packed = WREC[idx].load(Ordering::Relaxed);
                if packed & 1 == 0 {
                    break; // ring not yet wrapped past this point
                }
                if ((packed >> 1) & 0xFFFF_FFFF) as usize == sec {
                    found = true;
                    let rec_h = ((packed >> 33) & 0x7FFF_FFFF) as u32;
                    if rec_h != h {
                        mismatched = true;
                        println!(
                            "[C11V] READBACK-MISMATCH sector={} off={} hash={:08x} recorded={:08x}",
                            sec, off, h, rec_h
                        );
                    }
                    break;
                }
            }
            if !found {
                let n = N_NOREC.fetch_add(1, Ordering::Relaxed);
                if n < 16 {
                    println!(
                        "[C11V] READ-NO-WRITE-RECORD sector={} off={} hash={:08x}",
                        sec, off, h
                    );
                }
            }
            let _ = mismatched;
            off += len;
        }
    }

    /// Precise physical-continuity walk of a slice over the pages the byte
    /// range ACTUALLY spans (a slice starting inside a page crosses a page
    /// boundary whenever `start_offset + len` runs past it — `len <=
    /// PAGE_SIZE` alone proves nothing). Independent implementation of the
    /// same "actually covered pages" definition as `dma_safe_slice`; prints
    /// the span geometry and the first discontinuity per slice (bounded to
    /// one line per slice), and — for writes — flags the span-misjudgment
    /// class: the DMA safety predicate ACCEPTS a slice the precise walk
    /// REJECTS (a single descriptor then transfers the tail bytes to/from
    /// the wrong physical frame — the C13 first_bad=3592 signature).
    pub fn check_slice(block_id: usize, buf: &[u8], is_write: bool) -> bool {
        let ptr = buf.as_ptr() as usize;
        let len = buf.len();
        if len == 0 {
            return true;
        }
        let dir = if is_write { "W" } else { "R" };
        let start_off = ptr & (PAGE_SIZE - 1);
        let Some(end) = ptr.checked_add(len) else {
            println!("[C11V] {} block={} SPAN-OVERFLOW start={:#x} len={}", dir, block_id, ptr, len);
            return false;
        };
        let spanned = (end - 1) / PAGE_SIZE - ptr / PAGE_SIZE + 1;
        let Some(start_phys) = virt_to_phys(ptr) else {
            println!("[C11V] {} block={} UNTRANSLATABLE start={:#x} len={}", dir, block_id, ptr, len);
            return false;
        };
        // Walk every page boundary the range actually crosses (the first one
        // is the end of the start page). Each boundary must continue the
        // start page's physical run.
        let Some(first_boundary) = ptr
            .checked_add(PAGE_SIZE - 1)
            .map(|p| p & !(PAGE_SIZE - 1))
        else {
            println!("[C11V] {} block={} SPAN-OVERFLOW start={:#x} len={}", dir, block_id, ptr, len);
            return false;
        };
        let mut boundary = first_boundary;
        let mut all_ok = true;
        let mut first_bad: Option<usize> = None;
        while boundary < end {
            let expect = start_phys + (boundary - ptr);
            match virt_to_phys(boundary) {
                Some(phys) if phys == expect => {}
                Some(phys) => {
                    all_ok = false;
                    if first_bad.is_none() {
                        first_bad = Some(boundary);
                        println!(
                            "[C11V] {} block={} DISCONTIGUOUS boundary={:#x} start_off={} spanned_pages={} phys={:#x} expect={:#x} (len={})",
                            dir, block_id, boundary, start_off, spanned, phys, expect, len
                        );
                    }
                }
                None => {
                    all_ok = false;
                    if first_bad.is_none() {
                        first_bad = Some(boundary);
                        println!(
                            "[C11V] {} block={} UNTRANSLATABLE boundary={:#x} start_off={} spanned_pages={} (len={})",
                            dir, block_id, boundary, start_off, spanned, len
                        );
                    }
                }
            }
            let Some(next) = boundary.checked_add(PAGE_SIZE) else {
                break;
            };
            boundary = next;
        }
        // Span-misjudgment check (writes only; the read path never uses the
        // predicate): predicate says one descriptor is safe, precise walk
        // says not. Bounded to 16 events.
        if is_write && !all_ok && super::dma_safe_slice(ptr, len) {
            let n = SPAN_MISCLASS.fetch_add(1, Ordering::Relaxed);
            if n < 16 {
                println!(
                    "[C11V] SPAN-MISCLASSIFIED block={} len={} start_off={} spanned_pages={} first_bad_boundary={:#x} (predicate=ACCEPT precise=REJECT)",
                    block_id,
                    len,
                    start_off,
                    spanned,
                    first_bad.unwrap_or(0)
                );
            }
        }
        all_ok
    }
}

/// Virtio block addresses whole 512-byte sectors.
const SECTOR_SIZE: usize = 512;

/// One fallback chunk: at most one page, sector-aligned, at least one
/// sector. The device DMA transfers whole sectors, so every request must
/// start and end on a 512-byte boundary. (The old fallback advanced the
/// sector id by offset / PAGE_SIZE — one sector per page — which made every
/// chunk after the first read/write the wrong device sectors: C9.)
fn fallback_chunk(remaining: usize) -> usize {
    let chunk = core::cmp::min(remaining, PAGE_SIZE) & !(SECTOR_SIZE - 1);
    if chunk == 0 {
        SECTOR_SIZE
    } else {
        chunk
    }
}

/// Private physically-contiguous storage used while a synchronous virtio
/// request is in flight.
struct C239Bounce {
    frames: Vec<devices::FrameTracker>,
    len: usize,
}

impl C239Bounce {
    fn try_new(len: usize) -> Option<Self> {
        let pages = len.div_ceil(PAGE_SIZE);
        let frames = frame_alloc_much(pages)?
            .into_iter()
            .map(|frame| frame.with_release_class(FrameReleaseClass::Virtio))
            .collect::<Vec<_>>();
        Some(Self { frames, len })
    }

    fn as_slice(&self) -> &[u8] {
        self.frames[0].0.slice_with_len(self.len)
    }

    fn as_mut_slice(&mut self) -> &mut [u8] {
        self.frames[0].0.slice_mut_with_len(self.len)
    }
}

impl<T: Transport + 'static> BlkDriver for VirtIOBlock<T> {
    fn read_blocks(&self, block_id: usize, buf: &mut [u8]) {
        // Reads always land in private bounce frames. The caller may unmap or
        // COW its buffer concurrently, so the device must never retain a DMA
        // target that can be freed and reused by another owner.
        if let Some(mut bounce) = C239Bounce::try_new(buf.len()) {
            self.inner
                .lock()
                .read_blocks(block_id, bounce.as_mut_slice())
                .expect("can't read block by virtio block");
            devices::utils::tlb_flush_all();
            buf.copy_from_slice(bounce.as_slice());
            #[cfg(feature = "c11diag")]
            c11diag::check_slice(block_id, buf, false);
            #[cfg(feature = "c11diag")]
            c11diag::check_read(block_id, buf);
            return;
        }

        // If a full contiguous run is unavailable, bounce one
        // sector-aligned page at a time. The request id advances by
        // offset / SECTOR_SIZE (sectors), and the last partial sector is
        // read whole and truncated by the caller's copy.
        let mut offset = 0usize;
        while offset < buf.len() {
            let remaining = buf.len() - offset;
            let chunk = fallback_chunk(remaining);
            let Some(mut single) = C239Bounce::try_new(chunk) else {
                // A one-page bounce is required for correct DMA; never
                // fall back to a direct DMA that may span physical pages
                // (C239).
                panic!(
                    "virtio-blk read fallback: single-page bounce alloc failed (chunk={})",
                    chunk
                );
            };
            self.inner
                .lock()
                .read_blocks(block_id + offset / SECTOR_SIZE, single.as_mut_slice())
                .expect("can't read block by virtio block");
            devices::utils::tlb_flush_all();
            let copy_len = core::cmp::min(remaining, chunk);
            buf[offset..offset + copy_len].copy_from_slice(&single.as_slice()[..copy_len]);
            #[cfg(feature = "c11diag")]
            c11diag::check_read(block_id + offset / SECTOR_SIZE, &single.as_slice()[..copy_len]);
            offset += copy_len;
        }
    }

    fn write_blocks(&self, block_id: usize, buf: &[u8]) {
        devices::utils::tlb_flush_all();
        #[cfg(feature = "c11diag")]
        let commit_hash = c11diag::record_slice(block_id, buf);
        if dma_safe_slice(buf.as_ptr() as usize, buf.len()) {
            self.inner
                .lock()
                .write_blocks(block_id, buf)
                .expect("can't write block by virtio block");
            #[cfg(feature = "c11diag")]
            {
                let h1 = devices::utils::fnv1a32(buf);
                if h1 != commit_hash {
                    println!(
                        "[C11V] WRITE-BUF-MUTATED block={} len={} h_before={:08x} h_after={:08x}",
                        block_id, buf.len(), commit_hash, h1
                    );
                }
                c11diag::record_write(block_id, buf);
            }
            return;
        }
        if let Some(mut bounce) = C239Bounce::try_new(buf.len()) {
            bounce.as_mut_slice().copy_from_slice(buf);
            self.inner
                .lock()
                .write_blocks(block_id, bounce.as_slice())
                .expect("can't write block by virtio block");
            #[cfg(feature = "c11diag")]
            c11diag::record_write(block_id, bounce.as_slice());
            return;
        }

        // Same chunking rule as the read path: sector-accurate request id,
        // independent single-page sector-aligned bounce per chunk, explicit
        // fatal when even one page cannot be bounced (no direct DMA on a
        // caller buffer already proven non-contiguous — C239).
        let mut offset = 0usize;
        while offset < buf.len() {
            let remaining = buf.len() - offset;
            let chunk = fallback_chunk(remaining);
            let Some(mut single) = C239Bounce::try_new(chunk) else {
                panic!(
                    "virtio-blk write fallback: single-page bounce alloc failed (chunk={})",
                    chunk
                );
            };
            // Zero the bounce so the partial last sector's tail bytes are
            // not stale DMA payload on the device.
            single.as_mut_slice().fill(0);
            let copy_len = core::cmp::min(remaining, chunk);
            single.as_mut_slice()[..copy_len].copy_from_slice(&buf[offset..offset + copy_len]);
            self.inner
                .lock()
                .write_blocks(block_id + offset / SECTOR_SIZE, single.as_slice())
                .expect("can't write block by virtio block");
            #[cfg(feature = "c11diag")]
            c11diag::record_write(block_id + offset / SECTOR_SIZE, single.as_slice());
            offset += copy_len;
        }
    }

    fn capacity(&self) -> usize {
        self.inner.lock().capacity() as usize * 0x200
    }

    fn flush(&self) -> Result<(), ()> {
        self.inner.lock().flush().map_err(|_| ())
    }
}

pub fn init<T: Transport + 'static>(transport: T, irqs: Vec<u32>) -> Arc<dyn Driver> {
    let blk_device = Arc::new(VirtIOBlock {
        inner: Mutex::new(
            VirtIOBlk::<HalImpl, T>::new(transport).expect("failed to create blk driver"),
        ),
        irqs,
    });

    register_device_irqs(blk_device.clone());
    info!("Initailize virtio-block device");
    blk_device
}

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
/// C11: verify EVERY page boundary, not just the first/last bytes. The
/// first/last-only check accepts a middle-page discontinuity when the last
/// page's phys happens to equal first_phys + len - 1; a single descriptor
/// then spans unrelated physical frames and the device reads/writes the
/// wrong memory (content corruption inside a file region — the libcore
/// rlib st_name signature). Single-page slices are trivially contiguous.
fn dma_safe_slice(ptr: usize, len: usize) -> bool {
    if len == 0 {
        return true;
    }
    if len <= PAGE_SIZE {
        return virt_to_phys(ptr).is_some() && virt_to_phys(ptr + len - 1).is_some();
    }
    let pages = len.div_ceil(PAGE_SIZE);
    let mut prev_phys: Option<usize> = None;
    for i in 0..pages {
        let p = ptr + i * PAGE_SIZE;
        let Some(phys) = virt_to_phys(p) else {
            return false;
        };
        if let Some(prev) = prev_phys {
            if phys != prev + PAGE_SIZE {
                return false;
            }
        }
        prev_phys = Some(phys);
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

    /// Per-page continuity check + full-buffer commit hash of a write slice.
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

    /// Per-page physical continuity walk of a slice. Prints every gap and
    /// the "first/last look contiguous but middle page is not" case that
    /// dma_safe_slice would wrongly accept. Returns whether the slice is
    /// fully contiguous.
    pub fn check_slice(block_id: usize, buf: &[u8], is_write: bool) -> bool {
        let ptr = buf.as_ptr() as usize;
        let n = buf.len().div_ceil(PAGE_SIZE);
        let mut all_ok = true;
        let mut gap_logged = 0u32;
        let mut first_phys: Option<usize> = None;
        let mut last_phys: Option<usize> = None;
        for i in 0..n {
            let p = ptr + i * PAGE_SIZE;
            let Some(phys) = virt_to_phys(p) else {
                println!("[C11V] {} block={} UNTRANSLATABLE page={} va={:#x}", if is_write { "W" } else { "R" }, block_id, i, p);
                all_ok = false;
                continue;
            };
            if i == 0 {
                first_phys = Some(phys);
            }
            last_phys = Some(phys);
            if i > 0 {
                let prev = ptr + (i - 1) * PAGE_SIZE;
                if let Some(prev_phys) = virt_to_phys(prev) {
                    if phys != prev_phys + PAGE_SIZE {
                        println!(
                            "[C11V] {} block={} DISCONTIGUOUS page={} phys={:#x} prev_phys={:#x} (len={})",
                            if is_write { "W" } else { "R" },
                            block_id,
                            i,
                            phys,
                            prev_phys,
                            buf.len()
                        );
                        all_ok = false;
                        gap_logged += 1;
                    }
                }
            }
        }
        // First/last heuristic vs true continuity (the dma_safe_slice case).
        if let (Some(f), Some(l)) = (first_phys, last_phys) {
            let heuristic_ok = l == f + buf.len() - 1;
            if heuristic_ok && !all_ok && n > 1 {
                println!(
                    "[C11V] {} block={} FIRST-LAST-CONTIG-BUT-MIDDLE-GAP len={} n_pages={} first={:#x} last={:#x}",
                    if is_write { "W" } else { "R" },
                    block_id,
                    buf.len(),
                    n,
                    f,
                    l
                );
            }
        }
        let _ = gap_logged;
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

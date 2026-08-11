use super::SysResult;
use crate::syscall::types::mm::map_mprot_to_flags;
use crate::tasks::exec::loader_trace_enabled;
use crate::tasks::{FileAreaMeta, MemArea, MemType, TrackerMap};
use crate::user::UserTaskContainer;
use crate::utils::useref::UserRef;
use alloc::{boxed::Box, sync::Arc, vec::Vec};
use core::cmp::{max, min};
use devices::PAGE_SIZE;
use libc_types::mman::{MSyncFlags, MapFlags, MmapProt};
use log::debug;
use polyhal::VirtAddr;
use runtime::frame::alignup;
use syscalls::Errno;

// The high 25bits in sv39 should be the same as bit 38.
const MAP_AREA_START: usize = 0x2_0000_0000;

fn set_area_flags(area: &mut MemArea, flags: polyhal::MappingFlags) {
    area.set_flags(flags);
}

/// Apply a protection change to an already-validated subrange of one VMA.
///
/// The original area remains one of the resulting pieces so dropping a
/// file-backed area cannot spuriously write it back during a metadata-only
/// split. Additional pieces take ownership of their trackers.
fn protect_area_range(
    area: &mut MemArea,
    start: usize,
    end: usize,
    flags: polyhal::MappingFlags,
) -> Vec<MemArea> {
    let old_start = area.start;
    let old_end = area.start + area.len;
    let old_offset = area.file_offset();
    debug_assert!(old_start <= start && start < end && end <= old_end);

    if start == old_start && end == old_end {
        set_area_flags(area, flags);
        return Vec::new();
    }

    // C10b three-way split with two O(log n) BTreeMap splits: this area
    // keeps the left segment (< start), the protected middle [start, end)
    // and the right tail (>= end) become new areas — every MapTrack exists
    // exactly once, no extract_if copy.
    let mut protected_map = area.mtrackers.split_off(&start);
    let mut file_meta = area.file_meta.clone();
    if let Some(m) = file_meta.as_mut() {
        m.offset = old_offset + start - old_start;
    }
    let mut protected = MemArea {
        mtrackers: TrackerMap::new(),
        file_meta,
        flags_mtype: area.flags_mtype,
        start,
        len: end - start,
    };

    if start == old_start {
        let right = protected_map.split_off(&end);
        area.mtrackers.extend(right);
        area.start = end;
        if let Some(m) = area.file_meta.as_mut() {
            m.offset = old_offset + end - old_start;
        }
        area.len = old_end - end;
    } else if end == old_end {
        area.len = start - old_start;
    } else {
        let right = protected_map.split_off(&end);
        area.mtrackers.extend(right);
        area.len = start - old_start;
    }
    protected.mtrackers = protected_map;
    set_area_flags(&mut protected, flags);
    vec![protected]
}

impl UserTaskContainer {
    pub fn sys_mincore(&self, addr: usize, length: usize, vec_ptr: UserRef<u8>) -> SysResult {
        if addr == 0 {
            return Err(Errno::EINVAL);
        }
        if length == 0 {
            return Ok(0);
        }

        let ps = PAGE_SIZE;
        let end_addr = addr.checked_add(length).ok_or(Errno::ENOMEM)?;
        let start_page = addr / ps;
        let end_page = (end_addr + ps - 1) / ps;
        let page_count = end_page - start_page;
        let vec = vec_ptr.slice_mut_with_len(page_count);

        let pcb = self.task.pcb.lock();
        for i in 0..page_count {
            let page_addr = (start_page + i) * ps;
            if !pcb.memset.iter().any(|area| area.contains(page_addr)) {
                return Err(Errno::ENOMEM);
            }
            vec[i] = if self
                .task
                .page_table
                .translate(VirtAddr::from(page_addr))
                .is_some()
            {
                0x01
            } else {
                0x00
            };
        }

        Ok(0)
    }

    pub fn sys_brk(&self, addr: usize) -> SysResult {
        let heap = self.task.pcb.lock().heap;
        debug!("sys_brk @ new: {:#x} old: {:#x}", addr, heap);
        match addr {
            0 => Ok(heap),
            _ => Ok(self.task.sbrk(addr)),
        }
    }

    pub fn sys_mmap(
        &self,
        start: usize,
        mut len: usize,
        prot: usize,
        flags: usize,
        fd: usize,
        off: usize,
    ) -> SysResult {
        let flags = MapFlags::from_bits_truncate(flags as _);
        let prot = MmapProt::from_bits_truncate(prot as _);
        let mapping_flags = map_mprot_to_flags(prot);
        len = alignup(len, PAGE_SIZE);
        debug!(
            "[task {}] sys_mmap @ start: {:#x}, len: {:#x}, prot: {:?}, flags: {:?}, fd: {}, offset: {}",
            self.tid, start, len, prot, flags, fd as isize, off
        );
        let file = if flags.contains(MapFlags::ANONYMOUS) {
            None
        } else {
            Some(self.task.get_fd(fd).ok_or(Errno::EBADF)?)
        };

        #[cfg(feature = "c11diag")]
        if file.is_some() && crate::diag::process_tag(self.task.process_id) != 0 {
            crate::diag::log_always(
                crate::diag::A_MMAP,
                self.task.process_id,
                len,
                off,
                flags.bits() as usize,
                0,
            );
        }

        let addr = self.task.get_last_free_addr();

        let addr = if start == 0 {
            if usize::from(addr) >= MAP_AREA_START {
                addr
            } else {
                VirtAddr::from(MAP_AREA_START)
            }
        } else {
            VirtAddr::new(start)
        };

        if loader_trace_enabled() {
            println!(
                "[mmap-request] task={} requested={:#x} selected={:#x} len={:#x} \
                 prot={:?} mapping_flags={:?} flags={:?} fd={} offset={:#x}",
                self.tid,
                start,
                addr.raw(),
                len,
                prot,
                mapping_flags,
                flags,
                fd as isize,
                off,
            );
        }

        if len == 0 {
            return Ok(addr.into());
        }

        if flags.contains(MapFlags::FIXED) {
            let overlaped = self
                .task
                .pcb
                .lock()
                .memset
                .overlapping(addr.raw(), addr.raw() + len);
            if overlaped {
                // Diagnostic: log MAP_FIXED overlap replacement
                if loader_trace_enabled() {
                    println!(
                        "[mmap-trace] MAP_FIXED overlap: addr={:#x} len={:#x} fd={}",
                        addr.raw(),
                        len,
                        fd as isize,
                    );
                }
                self.task.pcb.lock().memset.sub_area(
                    addr.raw(),
                    addr.raw() + len,
                    &self.task.page_table,
                );
            }
        } else if self
            .task
            .pcb
            .lock()
            .memset
            .overlapping(addr.raw(), addr.raw() + len)
        {
            return Err(Errno::EINVAL);
        }

        let mapped_paddr = if flags.contains(MapFlags::SHARED) {
            match &file {
                Some(file) => Some(
                    self.task
                        .map_frames(
                            addr,
                            MemType::ShareFile,
                            (len + PAGE_SIZE - 1) / PAGE_SIZE,
                            Some(file.get_bare_file()),
                            off,
                            usize::from(addr),
                            len,
                            mapping_flags,
                        )
                        .ok_or(Errno::ENOMEM)?,
                ),
                None => {
                    let paddr = self
                        .task
                        .frame_alloc(
                            addr,
                            MemType::Shared,
                            len.div_ceil(PAGE_SIZE),
                            mapping_flags,
                        )
                        .ok_or(Errno::ENOMEM)?;
                    Some(paddr)
                }
            }
        } else if let Some(file) = &file {
            if flags.contains(MapFlags::POPULATE) {
                Some(
                    self.task
                        .map_frames(
                            addr,
                            MemType::Mmap,
                            len.div_ceil(PAGE_SIZE),
                            Some(file.get_bare_file()),
                            off,
                            addr.raw(),
                            len,
                            mapping_flags,
                        )
                        .ok_or(Errno::ENOMEM)?,
                )
            } else {
                // Private file mappings are populated one page at a time by
                // the permission-aware user fault path. Eagerly reading the
                // entire mapping makes large shared objects pay for tens of
                // thousands of untouched pages before the program can run.
                self.task.pcb.lock().memset.push(MemArea {
                    mtrackers: TrackerMap::new(),
                    file_meta: Some(Box::new(FileAreaMeta {
                        file: file.get_bare_file(),
                        offset: off,
                        file_end: core::cmp::min(
                            off.saturating_add(len),
                            file.file_size().unwrap_or(usize::MAX),
                        ),
                    })),
                    flags_mtype: MemArea::packed(MemType::Mmap, mapping_flags),
                    start: addr.raw(),
                    len,
                });
                None
            }
        } else {
            self.task.pcb.lock().memset.push(MemArea {
                mtrackers: TrackerMap::new(),
                file_meta: None,
                flags_mtype: MemArea::packed(MemType::Mmap, mapping_flags),
                start: addr.raw(),
                len,
            });
            None
        };

        if let Some(file) = file {
            if let Some(paddr) = mapped_paddr {
                let buffer = paddr.slice_mut_with_len(len);
                let read = file.readat(off, buffer)?;
                // POSIX: bytes of the mapping beyond EOF are zero (the
                // eager read may stop short of the page-aligned length).
                if read < len {
                    buffer[read..].fill(0);
                }

                if loader_trace_enabled() {
                    // Verify mapped content against a direct file read only when
                    // loader tracing is explicitly enabled. The normal mmap path
                    // must not perform this diagnostic I/O.
                    let file_path = file.path();
                    let file_size = file.file_size().unwrap_or(0);
                    let check_len = core::cmp::min(32, len);
                    let mut file_check = [0u8; 32];
                    let _ = file.readat(off, &mut file_check[..check_len]);
                    let mapped_check = paddr.slice_mut_with_len(check_len);
                    let ok = file_check[..check_len]
                        .iter()
                        .zip(mapped_check.iter())
                        .all(|(a, b)| a == b);
                    println!(
                        "[mmap-trace] map_done: addr={:#x} len={:#x} off={} fd={} path={} fsize={} verify={}",
                        addr.raw(),
                        len,
                        off,
                        fd as isize,
                        file_path,
                        file_size,
                        if ok { "ok" } else { "MISMATCH" }
                    );
                    if !ok {
                        println!(
                            "[mmap-trace] MISMATCH file[..{}]={:02x?} mapped={:02x?}",
                            check_len,
                            &file_check[..check_len.min(8)],
                            &mapped_check[..check_len.min(8)]
                        );
                    }
                }
            } else if loader_trace_enabled() {
                // Verify mapped content against a direct file read only when
                // loader tracing is explicitly enabled. Private mappings have
                // no resident page to verify until their first access.
                println!(
                    "[mmap-trace] map_done: addr={:#x} len={:#x} off={} fd={} path={} fsize={} verify=lazy",
                    addr.raw(),
                    len,
                    off,
                    fd as isize,
                    file.path(),
                    file.file_size().unwrap_or(0),
                );
            }
        }
        if loader_trace_enabled() {
            println!(
                "[mmap-result] task={} addr={:#x} len={:#x} mapping_flags={:?}",
                self.tid,
                addr.raw(),
                len,
                mapping_flags,
            );
        }
        Ok(addr.into())
    }

    pub fn sys_munmap(&self, start: usize, len: usize) -> SysResult {
        debug!("sys_munmap @ start: {:#x}, len: {:#x}", start, len);
        // No alloc_stats() here: the heap lock is a plain spin lock and a
        // munmap may run on a hart while another holds it inside
        // alloc/dealloc — re-entering deadlocks (run36zb).
        self.task.inner_map(|pcb| {
            pcb.memset
                .sub_area(start, start + len, &self.task.page_table);
        });
        Ok(0)
    }

    pub fn sys_mprotect(&self, start: usize, len: usize, prot: u32) -> SysResult {
        let prot = MmapProt::from_bits(prot).ok_or(Errno::EINVAL)?;
        if start % PAGE_SIZE != 0 {
            return Err(Errno::EINVAL);
        }
        if len == 0 {
            return Ok(0);
        }
        let requested_end = start.checked_add(len).ok_or(Errno::ENOMEM)?;
        let end = requested_end
            .checked_add(PAGE_SIZE - 1)
            .ok_or(Errno::ENOMEM)?
            / PAGE_SIZE
            * PAGE_SIZE;
        if end <= start {
            return Err(Errno::ENOMEM);
        }
        let new_flags = map_mprot_to_flags(prot);
        debug!(
            "sys_mprotect @ start: {:#x}, len: {:#x}, prot: {:?}",
            start, len, prot
        );
        if loader_trace_enabled() {
            println!(
                "[mprotect-request] task={} start={:#x} len={:#x} prot={:?} \
                 mapping_flags={:?}",
                self.tid,
                start,
                len,
                prot,
                new_flags,
            );
        }

        let remaps = {
            let mut pcb = self.task.pcb.lock();

            // Linux requires every page in the requested range to belong to a
            // mapped VMA. Validate the complete range before changing any VMA.
            let mut cursor = start;
            while cursor < end {
                let area = pcb
                    .memset
                    .iter()
                    .find(|area| area.contains(cursor))
                    .ok_or(Errno::ENOMEM)?;
                let next = min(end, area.start + area.len);
                if next <= cursor {
                    return Err(Errno::ENOMEM);
                }
                cursor = next;
            }

            let mut new_areas = Vec::new();
            for area in pcb.memset.iter_mut() {
                let area_end = area.start + area.len;
                let protected_start = max(start, area.start);
                let protected_end = min(end, area_end);
                if protected_start < protected_end {
                    new_areas.extend(protect_area_range(
                        area,
                        protected_start,
                        protected_end,
                        new_flags,
                    ));
                }
            }
            pcb.memset.extend(new_areas);

            let mut remaps = Vec::new();
            for area in pcb.memset.iter() {
                if area.start >= end || area.start + area.len <= start {
                    continue;
                }
                for tracker in area.mtrackers.values() {
                    let mut pte_flags = area.flags();
                    if pte_flags.contains(polyhal::MappingFlags::W)
                        && !matches!(area.mtype(), MemType::Shared | MemType::ShareFile)
                        && Arc::strong_count(&tracker.tracker) > 1
                    {
                        // Preserve private COW: a protection change must not
                        // make a frame shared after fork writable in-place.
                        pte_flags.remove(polyhal::MappingFlags::W);
                    }
                    remaps.push((tracker.vaddr, tracker.tracker.0, pte_flags));
                }
            }
            remaps
        };

        let remap_count = remaps.len();
        for (vaddr, paddr, flags) in remaps {
            self.task.map(paddr, vaddr, flags);
        }
        if loader_trace_enabled() {
            println!(
                "[mprotect-result] task={} start={:#x} end={:#x} \
                 mapping_flags={:?} resident_remaps={} result=ok",
                self.tid, start, end, new_flags, remap_count,
            );
        }
        Ok(0)
    }

    pub fn sys_msync(&self, addr: usize, len: usize, flags: u32) -> SysResult {
        // Validate the RAW bits first: from_bits_truncate would silently
        // drop unknown bits and defeat the rejection (C11 — no fake
        // success).
        let known = MSyncFlags::ASYNC.bits() | MSyncFlags::SYNC.bits() | MSyncFlags::INVALIDATE.bits();
        if flags & !known != 0 || flags & MSyncFlags::INVALIDATE.bits() != 0 {
            return Err(Errno::EINVAL);
        }
        let flags = MSyncFlags::from_bits_truncate(flags);
        debug!(
            "sys_msync @ addr: {:#x} len: {:#x} flags: {:?}",
            addr, len, flags
        );
        #[cfg(feature = "c11diag")]
        if crate::diag::process_tag(self.task.process_id) != 0 {
            crate::diag::log_always(
                crate::diag::A_MSYNC,
                self.task.process_id,
                addr,
                len,
                flags.bits() as usize,
                0,
            );
        }
        // Linux semantics: addr must be page-aligned (EINVAL); the range is
        // rounded up to whole pages. Unknown bits and MS_INVALIDATE are
        // rejected instead of silently succeeding.
        if addr % PAGE_SIZE != 0 {
            return Err(Errno::EINVAL);
        }
        let len = alignup(len, PAGE_SIZE);
        if len == 0 {
            return Ok(0);
        }
        let end = addr.checked_add(len).ok_or(Errno::EINVAL)?;

        // Write back the resident MAP_SHARED pages of every overlapping
        // writable area (bounded to the mapping's original file range).
        // munmap uses the same inner_map + write_page path.
        self.task.inner_map(|pcb| {
            for area in pcb.memset.iter_mut() {
                if area.mtype() != MemType::ShareFile
                    || !area.flags().contains(polyhal::MappingFlags::W)
                    || area.file_meta.is_none()
                    || !area.overlapping(addr, end)
                {
                    continue;
                }
                for tracker in area.mtrackers.iter() {
                    let va = tracker.vaddr.raw();
                    if va >= addr && va < end {
                        area.write_page(tracker);
                    }
                }
            }
        });

        // Backend flush (block cache -> device -> device write cache).
        for dev in devices::get_blk_devices() {
            dev.flush().map_err(|_| Errno::EIO)?;
        }
        Ok(0)
    }
}

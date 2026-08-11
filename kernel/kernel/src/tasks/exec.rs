use super::{stack::init_task_stack, UserTask};
use crate::{
    consts::{USER_DYN_ADDR, USER_LDR_ADDR},
    tasks::{
        elf::{
            apply_relative_relocations, collect_relative_relocations, ElfExtra, PendingReloc,
        },
        MemType,
    },
};
use alloc::{
    collections::BTreeMap,
    format,
    string::{String, ToString},
    sync::Arc,
    vec::Vec,
};
use core::{
    ops::{Deref, Mul},
    sync::atomic::{AtomicU8, Ordering},
};
use devices::{frame_alloc_much, PAGE_SIZE};
use fs::{file::File, pathbuf::PathBuf};
use libc_types::fcntl::OpenFlags;
use polyhal::{MappingFlags, PhysAddr};
use runtime::frame::{FrameReleaseClass, FrameTracker};
use syscalls::Errno;
use xmas_elf::program::{SegmentData, Type};
use xmas_elf::sections::SectionData;

static LOADER_TRACE_STATE: AtomicU8 = AtomicU8::new(0);

/// File-image scratch frames are never mapped into a user address space. They
/// are fully overwritten by `readat` and copied into separately cleared user
/// pages, so returning them through the general zero-on-release path is
/// redundant. Keep the no-clear exception scoped to this owner.
struct ExecStaging(Vec<FrameTracker>);

impl ExecStaging {
    fn allocate(byte_len: usize) -> Result<Self, Errno> {
        Ok(Self(
            frame_alloc_much(byte_len.div_ceil(PAGE_SIZE))
                .ok_or(Errno::ENOMEM)?
                .into_iter()
                .map(|frame| frame.with_release_class(FrameReleaseClass::ExecStaging))
                .collect(),
        ))
    }
}

impl Deref for ExecStaging {
    type Target = [FrameTracker];

    fn deref(&self) -> &Self::Target {
        &self.0
    }
}

impl Drop for ExecStaging {
    fn drop(&mut self) {
        core::mem::take(&mut self.0)
            .into_iter()
            .for_each(FrameTracker::release_without_clear);
    }
}

pub(crate) fn loader_trace_enabled() -> bool {
    match LOADER_TRACE_STATE.load(Ordering::Relaxed) {
        1 => true,
        2 => false,
        _ => {
            let enabled = File::open("/.loader_trace", OpenFlags::RDONLY).is_ok();
            LOADER_TRACE_STATE.store(if enabled { 1 } else { 2 }, Ordering::Relaxed);
            enabled
        }
    }
}

pub(crate) fn is_loader_trace_path(path: &str) -> bool {
    path.contains("ld-linux")
        || path.ends_with("libc.so")
        || path.ends_with("libc.so.6")
        || path.ends_with("libm.so")
        || path.ends_with("libm.so.6")
        || path.ends_with("libpthread.so.0")
        || path.ends_with("librt.so.1")
        || path.ends_with("libdl.so.2")
        || path.ends_with("libresolv.so.2")
}

fn interp_path(data: &[u8]) -> Option<String> {
    let len = data.iter().position(|x| *x == 0).unwrap_or(data.len());
    core::str::from_utf8(&data[..len])
        .ok()
        .filter(|path| !path.is_empty())
        .map(|path| path.to_string())
}

/// Parse a #! shebang line.  Returns (interpreter, optional_arg) if the
/// buffer starts with "#!".
fn read_shebang(buf: &[u8]) -> Option<(String, Option<String>)> {
    if buf.len() < 3 || buf[0] != b'#' || buf[1] != b'!' {
        return None;
    }
    let first_line_end = buf.iter().position(|&b| b == b'\n').unwrap_or(buf.len());
    let line = core::str::from_utf8(&buf[2..first_line_end]).ok()?.trim();
    let mut parts = line.splitn(2, |c: char| c.is_whitespace());
    let interp = parts.next()?.to_string();
    if interp.is_empty() {
        return None;
    }
    let arg = parts.next().map(|s| s.trim().to_string()).filter(|s| !s.is_empty());
    Some((interp, arg))
}

fn basename(path: &str) -> &str {
    path.rsplit('/')
        .find(|part| !part.is_empty())
        .unwrap_or(path)
}

fn push_candidate(candidates: &mut Vec<String>, candidate: String) {
    if !candidate.is_empty() && candidates.iter().all(|existing| existing != &candidate) {
        candidates.push(candidate);
    }
}

fn resolve_interpreter(curr_dir: &PathBuf, requested: &str) -> Option<String> {
    // Use the ELF's original PT_INTERP path exactly.  VFS now follows
    // symlinks in middle path components, so /lib/ld-linux-*.so.1 resolves
    // correctly when /lib -> /usr/lib (as in the official contest images).
    // No fallback to /glibc/lib or /musl/lib — those produce wrong
    // loader+library combinations.
    let resolved = curr_dir.join(requested).path();
    let open_result = File::open_link(resolved.as_str(), OpenFlags::RDONLY);
    let found = open_result.is_ok();
    if !found {
        println!(
            "[resolve_interpreter] FAIL requested={} cwd={} resolved={} err={:?}",
            requested,
            curr_dir.path(),
            resolved,
            open_result.err()
        );
    }
    if loader_trace_enabled() && (found || is_loader_trace_path(requested)) {
        println!(
            "loader-trace: interp requested={} cwd={} resolved={} result={}",
            requested,
            curr_dir.path(),
            resolved,
            if found { "ok" } else { "err" }
        );
    }
    if found { Some(requested.to_string()) } else { None }
}

fn env_value<'a>(envp: &'a [String], key: &str) -> Option<&'a str> {
    let prefix_len = key.len() + 1;
    envp.iter()
        .find(|entry| entry.starts_with(key) && entry.as_bytes().get(key.len()) == Some(&b'='))
        .map(|entry| &entry[prefix_len..])
}

fn resolve_program(curr_dir: &PathBuf, requested: &str, envp: &[String]) -> Option<String> {
    if requested == "/proc/self/exe" {
        return Some(requested.to_string());
    }

    if requested.starts_with('/') || requested.contains('/') {
        return Some(requested.to_string());
    }

    if File::open_link(curr_dir.join(requested), OpenFlags::RDONLY).is_ok() {
        return Some(requested.to_string());
    }

    if let Some(path) = env_value(envp, "PATH") {
        for dir in path.split(':') {
            let candidate = if dir.is_empty() {
                requested.to_string()
            } else {
                format!("{}/{}", dir, requested)
            };
            if File::open_link(curr_dir.join(candidate.as_str()), OpenFlags::RDONLY).is_ok() {
                return Some(candidate);
            }
        }
    }

    None
}

fn resolve_busybox(curr_dir: &PathBuf) -> Option<String> {
    [
        "busybox",
        "../busybox",
        "/busybox",
        "/glibc/busybox",
        "/musl/busybox",
    ]
    .into_iter()
    .find(|candidate| File::open_link(curr_dir.join(candidate), OpenFlags::RDONLY).is_ok())
    .map(|candidate| candidate.to_string())
}

fn busybox_applet(path: &str) -> Option<&str> {
    let name = basename(path);
    const APPLETS: [&str; 42] = [
        "[", "ash", "basename", "cal", "cat", "clear", "cp", "cut", "date", "df", "dirname",
        "dmesg", "du", "echo", "expr", "false", "find", "free", "grep", "head", "hexdump",
        "hwclock", "kill", "ls", "md5sum", "mkdir", "more", "mv", "od", "printf", "ps", "pwd",
        "rm", "rmdir", "sh", "sleep", "sort", "stat", "strings", "tail", "true", "wc",
    ];
    APPLETS.iter().any(|applet| *applet == name).then_some(name)
}

/// Reset the per-process sigaction table to the default at exec.
///
/// Linux semantics: execve resets every caught signal disposition to
/// SIG_DFL (only ignored signals stay ignored). The pcb heap block may be
/// reused across processes, so without this reset stale handler pointers
/// from a previous occupant of the same pcb can survive into the new image
/// and later be invoked on a signal (observed: SIGCHLD delivered to a
/// stale `0x68466` handler -> the official rust-ar first fault). The
/// ignored dispositions (handler == SIG_IGN) are preserved per POSIX.
fn reset_sigaction_table(task: &UserTask) {
    const SIG_IGN: usize = 1;
    let mut pcb = task.pcb.lock();
    for sa in pcb.sigaction.iter_mut() {
        if sa.handler != SIG_IGN {
            *sa = libc_types::internal::SigAction::empty();
        }
    }
}

fn close_cloexec_fds(task: &UserTask) {
    let mut pcb = task.pcb.lock();
    for fd in pcb.fd_table.iter_mut() {
        let close_on_exec = fd
            .as_ref()
            .is_some_and(|file| file.flags.lock().contains(OpenFlags::CLOEXEC));
        if close_on_exec {
            *fd = None;
        }
    }
}

/// Maximum depth for shebang/interpreter recursion to prevent infinite loops.
const MAX_INTERP_RECURSION: usize = 4;

/// Structured segment info extracted from an ELF's LOAD program headers.
struct SegmentInfo {
    virt_addr: usize,
    mem_size: usize,
    file_size: usize,
    offset: usize,
    offset_end: usize,
    page_count: usize,
    flags: MappingFlags,
}

/// Walk ELF program headers, validate each LOAD segment, and compute the
/// highest virtual address (used later for heap_bottom).
fn collect_load_info(
    elf: &xmas_elf::ElfFile,
    base: usize,
    buffer_len: usize,
) -> Result<(Vec<SegmentInfo>, usize), Errno> {
    let mut segments = Vec::new();
    let mut heap_top: usize = 0;

    for ph in elf.program_iter() {
        let end = ph
            .virtual_addr()
            .checked_add(ph.mem_size())
            .ok_or(Errno::ENOEXEC)? as usize;
        heap_top = heap_top.max(end);

        if ph.get_type().map_err(|_| Errno::ENOEXEC)? != Type::Load {
            continue;
        }

        let file_size = ph.file_size() as usize;
        let mem_size = ph.mem_size() as usize;
        if file_size > mem_size {
            return Err(Errno::ENOEXEC);
        }
        if mem_size == 0 {
            continue;
        }

        let offset = ph.offset() as usize;
        let offset_end = offset.checked_add(file_size).ok_or(Errno::ENOEXEC)?;
        if offset_end > buffer_len {
            return Err(Errno::ENOEXEC);
        }

        let virt_addr = base
            .checked_add(ph.virtual_addr() as usize)
            .ok_or(Errno::ENOEXEC)?;
        let virt_end = virt_addr.checked_add(mem_size).ok_or(Errno::ENOEXEC)?;
        let vpn = virt_addr / PAGE_SIZE;
        let page_count = virt_end
            .div_ceil(PAGE_SIZE)
            .checked_sub(vpn)
            .filter(|c| *c > 0)
            .ok_or(Errno::ENOEXEC)?;
        let ph_flags = ph.flags();
        let mut flags = MappingFlags::U;
        if ph_flags.is_read() {
            flags |= MappingFlags::R;
        }
        if ph_flags.is_write() {
            flags |= MappingFlags::W;
        }
        if ph_flags.is_execute() {
            flags |= MappingFlags::X;
        }

        segments.push(SegmentInfo {
            virt_addr,
            mem_size,
            file_size,
            offset,
            offset_end,
            page_count,
            flags,
        });
    }

    Ok((segments, heap_top))
}

/// Allocate physical pages for each segment, map at the computed virtual
/// addresses, and copy segment data from the ELF buffer.
fn load_segments_from_buffer(
    user_task: &Arc<UserTask>,
    segments: &[SegmentInfo],
    buffer: &[u8],
) -> Result<(), Errno> {
    let mut page_flags = BTreeMap::<usize, MappingFlags>::new();
    for seg in segments {
        let page_start = va!(seg.virt_addr).floor().raw();
        for page in (page_start..seg.virt_addr + seg.mem_size).step_by(PAGE_SIZE) {
            page_flags
                .entry(page)
                .and_modify(|flags| *flags |= seg.flags)
                .or_insert(seg.flags);
        }
    }

    let mut pages = BTreeMap::<usize, PhysAddr>::new();
    for (vaddr, flags) in page_flags {
        let paddr = user_task
            .frame_alloc(va!(vaddr), MemType::CodeSection, 1, flags)
            .ok_or(Errno::ENOMEM)?;
        paddr.clear_len(PAGE_SIZE);
        pages.insert(vaddr, paddr);
    }

    // Pages are zeroed once above. Copying only file-backed bytes avoids one
    // overlapping segment's BSS tail erasing another segment's file data.
    for seg in segments {
        let data = &buffer[seg.offset..seg.offset_end];
        let mut copied = 0usize;
        while copied < data.len() {
            let dst_vaddr = seg.virt_addr + copied;
            let page_vaddr = va!(dst_vaddr).floor().raw();
            let page_offset = dst_vaddr - page_vaddr;
            let chunk_len = core::cmp::min(PAGE_SIZE - page_offset, data.len() - copied);
            let paddr = *pages.get(&page_vaddr).ok_or(Errno::ENOEXEC)?;
            (paddr + page_offset)
                .slice_mut_with_len(chunk_len)
                .copy_from_slice(&data[copied..copied + chunk_len]);
            copied += chunk_len;
        }
    }

    Ok(())
}

pub fn exec_with_process(
    task: Arc<UserTask>,
    curr_dir: PathBuf,
    path: String,
    args: Vec<String>,
    envp: Vec<String>,
) -> Result<Arc<UserTask>, Errno> {
    exec_with_process_inner(task, curr_dir, path, args, envp, false, 0)
}

fn exec_with_process_inner(
    task: Arc<UserTask>,
    curr_dir: PathBuf,
    path: String,
    args: Vec<String>,
    envp: Vec<String>,
    has_interp: bool,
    recursion_depth: usize,
) -> Result<Arc<UserTask>, Errno> {
    // copy args, avoid free before pushing.
    // let path = String::from(path);
    let exec_path = path;
    let resolved_path = resolve_program(&curr_dir, &exec_path, &envp);
    let rp = resolved_path.as_deref().unwrap_or(&exec_path);
    let path = if rp.starts_with('/') {
        PathBuf::from(rp)
    } else {
        curr_dir.join(rp)
    };
    let path_string = path.path();
    if loader_trace_enabled() && is_loader_trace_path(path_string.as_str()) {
        println!(
            "loader-trace: kernel exec cwd={} requested={} resolved={}",
            curr_dir.path(),
            exec_path,
            path_string
        );
    }

    let user_task = task.clone();
    let self_exe_path = user_task.pcb.lock().exe_path.clone();

    // TODO: 运行程序的时候，判断当前的路径
    let path = if exec_path == "/proc/self/exe" {
        PathBuf::from(self_exe_path)
    } else {
        path
    };
    let file = match File::open_link(path.clone(), OpenFlags::RDONLY) {
        Ok(file) => Arc::new(file).clone(),
        Err(err) => {
            if let Some(applet) = busybox_applet(&exec_path) {
                let Some(busybox) = resolve_busybox(&curr_dir) else {
                    return Err(err);
                };
                let mut new_args = vec![busybox.clone(), applet.to_string()];
                new_args.extend(args.into_iter().skip(1));
                return exec_with_process_inner(task, curr_dir, busybox, new_args, envp, false, recursion_depth);
            }
            return Err(err);
        }
    };
    let file_size = file.file_size()?;
    if file_size == 0 {
        return Err(Errno::ENOEXEC);
    }
    let frame_ppn = ExecStaging::allocate(file_size)?;
    let buffer = frame_ppn
        .first()
        .ok_or(Errno::ENOMEM)?
        .slice_mut_with_len(file_size);
    let rsize = file.readat(0, buffer)?;
    if rsize != file_size {
        return Err(Errno::ENOEXEC);
    }
    // flush_dcache_range();
    // Check for #! shebang before attempting ELF parsing.
    // The kernel must honour the shebang so that official scripts with
    // #!/bin/bash (CAgent) or #!/bin/sh (BuildStorm) use the correct
    // interpreter instead of being forced through busybox sh.
    if let Some((interp, shebang_arg)) = read_shebang(&buffer) {
        // Prevent infinite recursion from shebang chains (e.g., #!/bin/sh
        // where /bin/sh is itself a script with #!/bin/sh).
        if recursion_depth >= MAX_INTERP_RECURSION {
            return Err(Errno::ELOOP);
        }
        drop(frame_ppn);
        let interp_path = if interp.starts_with('/') {
            PathBuf::from(interp.as_str())
        } else {
            curr_dir.join(interp.as_str())
        };
        let interp_str = interp_path.path();
        let mut new_args = vec![interp_str.clone()];
        if let Some(arg) = shebang_arg {
            new_args.push(arg);
        }
        new_args.push(path_string);
        args.iter().skip(1).for_each(|x| new_args.push(x.clone()));
        return exec_with_process_inner(task, curr_dir, interp_str, new_args, envp, false, recursion_depth + 1);
    }

    // 读取elf信息
    let elf = if let Ok(elf) = xmas_elf::ElfFile::new(&buffer) {
        elf
    } else {
        // Not ELF and no shebang — fall back to busybox sh.
        let shell = resolve_busybox(&curr_dir).unwrap_or_else(|| "/busybox".to_string());
        let mut new_args = vec![shell.to_string(), "sh".to_string()];
        new_args.push(path_string);
        args.iter().skip(1).for_each(|x| new_args.push(x.clone()));
        return exec_with_process_inner(task, curr_dir, shell, new_args, envp, false, recursion_depth);
    };
    let elf_header = elf.header;

    // this assert ensures that the file is elf file.
    if elf_header.pt1.magic != [0x7f, 0x45, 0x4c, 0x46] {
        return Err(Errno::ENOEXEC);
    }
    // WARRNING: this convert async task to user task.
    let user_task = task.clone();

    // --- PT_INTERP: dual-ELF mapping ---
    // When the main program has a dynamic interpreter, load BOTH the main
    // program and the loader into the same address space.  AT_ENTRY/AT_PHDR
    // describe the main program; AT_BASE points to the loader; PC starts at
    // the loader's entry point; argv is the original program args.
    let header = elf
        .program_iter()
        .find(|ph| ph.get_type() == Ok(Type::Interp));
    if let Some(header) = header {
        if let Ok(SegmentData::Undefined(_data)) = header.get_data(&elf) {
            let Some(interp) = interp_path(_data) else {
                return Err(Errno::ENOEXEC);
            };
            let program_path = path.path();
            let Some(loader_rel) = resolve_interpreter(&path.dir(), &interp) else {
                println!("dynamic interpreter not found: {}", interp);
                return Err(Errno::ENOENT);
            };
            if loader_trace_enabled() {
                println!(
                    "loader-trace: PT_INTERP program={} cwd={} interp={} loader={}",
                    program_path,
                    curr_dir.path(),
                    interp,
                    curr_dir.join(loader_rel.as_str()).path()
                );
            }

            // -- Parse main program ELF metadata --
            let main_base = elf.relocate(USER_DYN_ADDR).unwrap_or(0);
            let main_entry = elf.header.pt2.entry_point() as usize;
            let main_ph_count = elf.header.pt2.ph_count() as usize;
            let main_ph_entsize = elf.header.pt2.ph_entry_size() as usize;
            let main_ph_addr = elf.get_ph_addr().unwrap_or(0) as usize;

            let (main_segments, main_top) =
                collect_load_info(&elf, main_base, buffer.len())?;

            if main_segments.is_empty() {
                return Err(Errno::ENOEXEC);
            }

            // -- Parse loader (ld.so) ELF metadata --
            let loader_path = path.dir().join(loader_rel.as_str());
            let loader_file =
                Arc::new(File::open_link(loader_path, OpenFlags::RDONLY)?).clone();
            let loader_size = loader_file.file_size()?;
            if loader_size == 0 {
                return Err(Errno::ENOEXEC);
            }
            let ldr_frame_ppn = ExecStaging::allocate(loader_size)?;
            let loader_buf = ldr_frame_ppn
                .first()
                .ok_or(Errno::ENOMEM)?
                .slice_mut_with_len(loader_size);
            let lsize = loader_file.readat(0, loader_buf)?;
            if lsize != loader_size {
                return Err(Errno::ENOEXEC);
            }

            let loader_elf =
                xmas_elf::ElfFile::new(&loader_buf).map_err(|_| Errno::ENOEXEC)?;
            let loader_base = USER_LDR_ADDR;
            // ld.so is a PIE; confirm .rela.dyn exists (relocate returns the
            // requested base for PIE, 0 for static).
            if loader_elf.relocate(loader_base).unwrap_or(0) == 0 {
                // ld.so without .rela.dyn is unexpected; fall back to its
                // requested base anyway.
            }
            let loader_entry = loader_elf.header.pt2.entry_point() as usize;

            let (loader_segments, loader_top) =
                collect_load_info(&loader_elf, loader_base, loader_buf.len())?;

            if loader_segments.is_empty() {
                return Err(Errno::ENOEXEC);
            }

            // Compute heap_bottom from both ELFs BEFORE clearing memset,
            // so the segment load below is matched with correct tracking.
            let heap_top = main_top.max(loader_top);
            let heap_bottom = heap_top.div_ceil(PAGE_SIZE).mul(PAGE_SIZE);

            // execve replaces the process address space, so its sibling
            // threads must stop before the shared mappings are cleared.
            let sibling_threads: Vec<Arc<UserTask>> = executor::TASK_MAP
                .lock()
                .iter()
                .filter_map(|(_, task)| task.upgrade())
                .filter_map(|task| task.downcast_arc::<UserTask>().ok())
                .filter(|task| {
                    task.process_id == user_task.process_id && task.task_id != user_task.task_id
                })
                .collect();
            for task in sibling_threads {
                task.tcb.write().thread_exit_code = Some(9);
            }

            // Clear old process state before loading the new image.
            close_cloexec_fds(&user_task);
            reset_sigaction_table(&user_task);
            user_task.pcb.lock().memset.clear();
            user_task.page_table.restore();
            user_task.page_table.change();

            // -- Load segments into the clean address space --
            load_segments_from_buffer(&user_task, &main_segments, buffer)?;
            drop(frame_ppn); // free main program buffer

            load_segments_from_buffer(&user_task, &loader_segments, loader_buf)?;
            drop(ldr_frame_ppn);

            // Aux vector semantics (Linux ABI):
            //   AT_ENTRY  = main program entry (absolute)
            //   AT_PHDR   = main program PHDR (absolute)
            //   AT_BASE   = loader load address
            //   PC        = loader entry (absolute)
            //   argv      = [program_name, ...]  (no loader path)
            init_task_stack(
                user_task.clone(),
                args,                             // original args, no loader prepend
                envp,
                loader_base,                      // at_base → AT_BASE
                &program_path,                    // AT_EXECFN
                main_base + main_entry,           // program_entry → AT_ENTRY
                main_ph_count,                    // AT_PHNUM
                main_ph_entsize,                  // AT_PHENT
                main_base + main_ph_addr,         // program_ph_addr → AT_PHDR
                loader_base + loader_entry,       // loader_pc → SEPC
                heap_bottom,
            );

            return Ok(user_task);
        }
    }

    // --- Static / non-INTERP: single-ELF loading ---
    let base = elf.relocate(USER_DYN_ADDR).unwrap_or(0);
    let (segments, heap_top) = collect_load_info(&elf, base, buffer.len())?;

    if segments.is_empty() {
        return Err(Errno::ENOEXEC);
    }

    let heap_bottom = heap_top.div_ceil(PAGE_SIZE).mul(PAGE_SIZE);
    let entry_point = elf.header.pt2.entry_point() as usize;
    let ph_count = elf.header.pt2.ph_count() as usize;
    let ph_entsize = elf.header.pt2.ph_entry_size() as usize;
    let ph_addr = elf.get_ph_addr().unwrap_or(0) as usize;

    let program_entry_abs = base + entry_point;
    let program_ph_addr_abs = base + ph_addr;

    // Collect RELATIVE relocations via xmas_elf while elf borrows buffer.
    let mut relocs: Vec<PendingReloc> = Vec::new();
    if let Some(section) = elf.find_section_by_name(".rela.dyn") {
        if let Ok(xmas_elf::sections::SectionData::Rela64(entries)) = section.get_data(&elf) {
            for entry in entries {
                let r_type = entry.get_type();
                // R_RISCV_RELATIVE = 3, R_RELATIVE = 8 (common across archs)
                if r_type == 3 || r_type == 8 {
                    relocs.push(PendingReloc {
                        r_offset: entry.get_offset(),
                        r_addend: entry.get_addend(),
                    });
                }
            }
        }
    }

    // Drop elf reference before mutating buffer for relocation fixups.
    drop(elf);

    // Fall back to raw parser if xmas_elf found nothing
    // (e.g. some LoongArch ELFs where xmas_elf section parsing fails).
    if relocs.is_empty() {
        relocs = collect_relative_relocations(buffer);
    }
    // Apply RELATIVE relocations for static PIEs.  Without this, global
    // data pointers hold link-time offsets that are unmapped at runtime
    // (e.g. fault_addr 0x1b9738 when base is 0x20000000).
    if !relocs.is_empty() {
        let raw_segs: Vec<(u64, u64, u64)> = segments
            .iter()
            .map(|seg| {
                let raw_vaddr = (seg.virt_addr - base) as u64;
                (raw_vaddr, seg.offset as u64, seg.file_size as u64)
            })
            .collect();
        apply_relative_relocations(base, buffer, &relocs, &raw_segs);
    }

    close_cloexec_fds(&user_task);
    reset_sigaction_table(&user_task);
    user_task.pcb.lock().memset.clear();
    user_task.page_table.restore();
    user_task.page_table.change();

    init_task_stack(
        user_task.clone(),
        args,
        envp,
        0,                          // at_base = 0 for static
        &path.path(),               // AT_EXECFN
        program_entry_abs,          // AT_ENTRY
        ph_count,                   // AT_PHNUM
        ph_entsize,                 // AT_PHENT
        program_ph_addr_abs,        // AT_PHDR
        program_entry_abs,          // loader_pc = program entry for static
        heap_bottom,
    );

    load_segments_from_buffer(&user_task, &segments, buffer)?;

    Ok(user_task)
}

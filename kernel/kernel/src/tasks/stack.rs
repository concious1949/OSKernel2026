use alloc::{collections::btree_map::BTreeMap, string::String, sync::Arc, vec::Vec};
use devices::PAGE_SIZE;
use executor::AsyncTask;
use libc_types::elf::AuxType;
use polyhal::MappingFlags;
use polyhal_trap::trapframe::{TrapFrame, TrapFrameArgs};

use crate::{
    consts::{USER_STACK_INIT_SIZE, USER_STACK_TOP},
    tasks::MemType,
};

use super::UserTask;

pub fn init_task_stack(
    user_task: Arc<UserTask>,
    args: Vec<String>,
    envp: Vec<String>,
    at_base: usize,         // AT_BASE (loader load address, 0 for static)
    path: &str,             // AT_EXECFN (main program path)
    program_entry: usize,   // AT_ENTRY absolute address
    ph_count: usize,        // AT_PHNUM (main program)
    ph_entry_size: usize,   // AT_PHENT (main program)
    program_ph_addr: usize, // AT_PHDR absolute address (main program)
    loader_pc: usize,       // SEPC (loader entry; same as program_entry for static)
    heap_bottom: usize,
) {
    // map stack
    user_task.frame_alloc(
        va!(USER_STACK_TOP - USER_STACK_INIT_SIZE),
        MemType::Stack,
        USER_STACK_INIT_SIZE / PAGE_SIZE,
        // Signal delivery installs the rt_sigreturn trampoline on this stack.
        MappingFlags::URWX,
    );
    log::debug!(
        "[task {}] entry: pc={:#x} at_base={:#x}",
        user_task.get_task_id(),
        loader_pc,
        at_base
    );
    user_task.inner_map(|inner| {
        inner.heap = heap_bottom;
        inner.entry = loader_pc;
        inner.exe_path = path.into();
    });

    let mut tcb = user_task.tcb.write();

    tcb.cx = TrapFrame::new();
    tcb.cx[TrapFrameArgs::SP] = USER_STACK_TOP; // stack top;
    tcb.cx[TrapFrameArgs::SEPC] = loader_pc;

    drop(tcb);

    // push stack
    // Do not inject LD_LIBRARY_PATH by default.  The kernel must not force
    // library search paths into every process environment; callers that need
    // LD_LIBRARY_PATH (e.g. the test harness) pass it explicitly via envp.
    let mut stack_envp = vec![
        String::from("PS1=\x1b[1m\x1b[32mByteOS\x1b[0m:\x1b[1m\x1b[34m\\w\x1b[0m\\$ \0"),
        String::from("PATH=/:/bin:/usr/bin"),
        String::from("UB_BINDIR=./"),
    ];
    for entry in envp {
        if let Some((key, _)) = entry.split_once('=') {
            stack_envp.retain(|existing| {
                !existing.starts_with(key) || existing.as_bytes().get(key.len()) != Some(&b'=')
            });
        }
        stack_envp.push(entry);
    }
    let envp: Vec<usize> = stack_envp
        .into_iter()
        .rev()
        .map(|x| user_task.push_str(&x))
        .collect();
    let args: Vec<usize> = args
        .into_iter()
        .rev()
        .map(|x| user_task.push_str(&x))
        .collect();

    let random_ptr = user_task.push_arr(&[0u8; 16]);
    let mut auxv = BTreeMap::new();
    auxv.insert(AuxType::Platform, user_task.push_str(
        if cfg!(target_arch = "riscv64") { "riscv" }
        else if cfg!(target_arch = "loongarch64") { "loongarch" }
        else { "unknown" }
    ));
    auxv.insert(AuxType::ExecFn, user_task.push_str(path));
    auxv.insert(AuxType::Phnum, ph_count);
    auxv.insert(AuxType::PageSize, PAGE_SIZE);
    auxv.insert(AuxType::Entry, program_entry);
    auxv.insert(AuxType::Phent, ph_entry_size);
    auxv.insert(AuxType::Phdr, program_ph_addr);
    // AT_BASE is the load address of the dynamic linker (0 for static binaries).
    auxv.insert(AuxType::Base, at_base);
    auxv.insert(AuxType::GID, 0);
    auxv.insert(AuxType::EGID, 0);
    auxv.insert(AuxType::UID, 0);
    auxv.insert(AuxType::EUID, 0);
    auxv.insert(AuxType::Secure, 0);
    auxv.insert(AuxType::Random, random_ptr);

    // auxv top
    user_task.push(0);
    // TODO: push auxv
    auxv.iter().for_each(|(key, v)| {
        user_task.push(*v);
        user_task.push(*key as usize);
    });

    user_task.push(0);
    envp.iter().for_each(|x| user_task.push(*x));
    user_task.push(0);
    args.iter().for_each(|x| user_task.push(*x));
    user_task.push(args.len());
}

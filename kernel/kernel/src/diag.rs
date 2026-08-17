//! C11 diagnostic probes (feature `c11diag` only).
//!
//! NEVER enabled in an official candidate build. All probes are
//! behavior-invariant: no locks added to I/O paths, no semantic change, no
//! allocation, rate-bounded serial output through polyhal `println!`.
//! The only global state is a small process-tag table and counters.

use core::sync::atomic::{AtomicU32, AtomicU8, Ordering};

// --- process tag table (pid & 0xFF -> tag) ---
// tag 1 = argv contained "--crate-name core" at its last exec.
static TAGS: [AtomicU8; 256] = [const { AtomicU8::new(0) }; 256];

pub fn set_process_tag(pid: usize, tag: u8) {
    TAGS[pid & 0xFF].store(tag, Ordering::Relaxed);
}

#[inline]
pub fn process_tag(pid: usize) -> u8 {
    TAGS[pid & 0xFF].load(Ordering::Relaxed)
}

// --- rate-limited event logging ---
const FIRST_N: u32 = 256;
const EVERY_N: u32 = 1024;

pub const K_OPEN: usize = 0; // sys_openat(flags, fd, 0, path_hash)
pub const K_RENAME: usize = 1; // sys_renameat2(old_hash, new_hash, 0, 0)
pub const K_TRUNC: usize = 2; // sys_ftruncate(fd, len, 0, 0)
pub const K_SYNC: usize = 3; // sys_fsync(fd, 0, 0, 0)

const KNAMES: [&str; 4] = ["open", "rename", "trunc", "fsync"];

static KCOUNT: [AtomicU32; 4] = [const { AtomicU32::new(0) }; 4];

pub fn log(kind: usize, pid: usize, a: usize, b: usize, c: usize, h: u32) {
    let n = KCOUNT[kind].fetch_add(1, Ordering::Relaxed);
    if n < FIRST_N || n % EVERY_N == 0 {
        println!(
            "[C11K] {} p={} a={:#x} b={:#x} c={:#x} h={:08x}",
            KNAMES[kind], pid, a, b, c, h
        );
    }
}

// --- C14K file-I/O records (round-2, 2026-08-13) ---
// Syscall-layer records for file reads/writes with the REAL landing offset
// and both the pre-call and post-call user-buffer hashes, plus the path
// hash.  The analyzer (harness/final-2026/analyze-c14-serial.py) joins
// them to the FS-layer (C11F) records on (path_hash, offset, len) in time
// order — never on the global (offset, len), which could cross files.
pub const IO_WRITE: usize = 0;
pub const IO_PWRITE: usize = 1;
pub const IO_WRITEV: usize = 2;
pub const IO_READ: usize = 3;

const IO_NAMES: [&str; 4] = ["write", "pwrite", "writev", "read"];

static IOCOUNT: [AtomicU32; 4] = [const { AtomicU32::new(0) }; 4];

pub fn log_io(
    kind: usize,
    pid: usize,
    fd: usize,
    path_hash: u32,
    off: usize,
    len: usize,
    pre: u32,
    post: u32,
) {
    let n = IOCOUNT[kind].fetch_add(1, Ordering::Relaxed);
    if n < FIRST_N || n % EVERY_N == 0 {
        println!(
            "[C14K] {} p={} fd={} ph={:08x} o={:#x} l={} pre={:08x} post={:08x}",
            IO_NAMES[kind], pid, fd, path_hash, off, len, pre, post
        );
    }
}

/// Paths the analyzer pairs across layers (mirrors the FS-side
/// `relevant()` filter in kernel/filesystem/ext4fs c11diag).
pub fn relevant_path(path: &str) -> bool {
    path.contains("libcore")
        || path.contains(".rlib")
        || path.contains("target/riscv64gc-unknown-linux-musl")
        || path.contains("target/loongarch64-unknown-linux-musl")
}

pub const A_MMAP: usize = 0; // sys_mmap(len, off, flags, 0) file-backed
pub const A_MSYNC: usize = 1; // sys_msync(addr, len, flags, 0)
pub const A_UNLINK: usize = 2; // sys_unlinkat(path_hash, flags, 0, 0)
pub const A_EXEC: usize = 3; // sys_execve(tag, pid, 0, 0) tag=1 if core

const ANAMES: [&str; 4] = ["mmap", "msync", "unlink", "exec"];

static ACOUNT: [AtomicU32; 4] = [const { AtomicU32::new(0) }; 4];

pub fn log_always(kind: usize, pid: usize, a: usize, b: usize, c: usize, h: u32) {
    println!(
        "[C11A] {} p={} a={:#x} b={:#x} c={:#x} h={:08x}",
        ANAMES[kind], pid, a, b, c, h
    );
}

/// Hash of a buffer slice (fnv-1a). Empty slice -> 0.
#[inline]
pub fn hash32(buf: &[u8]) -> u32 {
    devices::utils::fnv1a32(buf)
}

// --- content sampling (the identical-chunk question) ---
static N_SAMPLE: AtomicU32 = AtomicU32::new(0);

/// Print the first 32 bytes of a tagged write (hex) for the first 32
/// writes: identifies the fd's content (e.g. the "!<arch>\n" magic) and
/// whether repeated chunks are truly identical bytes.
pub fn log_write_sample(pid: usize, fd: usize, off: usize, count: usize, buf: &[u8]) {
    let n = N_SAMPLE.fetch_add(1, Ordering::Relaxed);
    if n >= 32 {
        return;
    }
    let show = core::cmp::min(32, buf.len());
    print!("[C11S] write p={} fd={} off={:#x} count={} h={:08x} b=", pid, fd, off, count, hash32(buf));
    for b in &buf[..show] {
        print!("{:02x}", b);
    }
    println!();
}

// --- open-path strings (the temp-name / fd-identity question) ---
static N_PATH: AtomicU32 = AtomicU32::new(0);

/// Print the resolved open path for tagged processes (first 96 opens).
pub fn log_open_path(pid: usize, fd: isize, flags: usize, path: &str) {
    let n = N_PATH.fetch_add(1, Ordering::Relaxed);
    if n >= 96 {
        return;
    }
    let show: &str = if path.len() > 120 { &path[..120] } else { path };
    println!("[C11P] open p={} dirfd={} flags={:#x} path={}", pid, fd, flags, show);
}

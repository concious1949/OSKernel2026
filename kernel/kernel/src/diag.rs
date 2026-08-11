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

pub const K_WRITE: usize = 0; // sys_write(fd, off, len, hash)
pub const K_PWRITE: usize = 1; // sys_pwrite(fd, off, len, hash)
pub const K_WRITEV: usize = 2; // sys_writev(fd, iov_index, len, hash)
pub const K_READ: usize = 3; // sys_read(fd, off, len, hash)
pub const K_OPEN: usize = 4; // sys_openat(flags, fd, 0, path_hash)
pub const K_RENAME: usize = 5; // sys_renameat2(old_hash, new_hash, 0, 0)
pub const K_TRUNC: usize = 6; // sys_ftruncate(fd, len, 0, 0)
pub const K_SYNC: usize = 7; // sys_fsync(fd, 0, 0, 0)

const KNAMES: [&str; 8] = [
    "write", "pwrite", "writev", "read", "open", "rename", "trunc", "fsync",
];

static KCOUNT: [AtomicU32; 8] = [const { AtomicU32::new(0) }; 8];

pub fn log(kind: usize, pid: usize, a: usize, b: usize, c: usize, h: u32) {
    let n = KCOUNT[kind].fetch_add(1, Ordering::Relaxed);
    if n < FIRST_N || n % EVERY_N == 0 {
        println!(
            "[C11K] {} p={} a={:#x} b={:#x} c={:#x} h={:08x}",
            KNAMES[kind], pid, a, b, c, h
        );
    }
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

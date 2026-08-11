use alloc::alloc::{alloc, dealloc, Layout};
use alloc::slice::from_raw_parts_mut;
use alloc::string::String;
use core::cmp::min;
use core::ffi::{c_char, c_int, c_size_t, c_void};
use core::sync::atomic::{AtomicU16, Ordering};

#[cfg(feature = "print")]
#[linkage = "weak"]
#[no_mangle]
unsafe extern "C" fn printf(str: *const c_char, mut args: ...) -> c_int {
    // extern "C" { pub fn printf(arg1: *const c_char, ...) -> c_int; }
    use printf_compat::{format, output};

    let mut s = String::new();
    let bytes_written = format(str as _, args.as_va_list(), output::fmt_write(&mut s));
    //println!("{}", s);
    info!("{}", s);

    bytes_written
}

#[cfg(not(feature = "print"))]
#[linkage = "weak"]
#[no_mangle]
unsafe extern "C" fn printf(str: *const c_char, mut args: ...) -> c_int {
    use core::ffi::CStr;
    let c_str = unsafe { CStr::from_ptr(str) };
    //let arg1 = args.arg::<usize>();

    info!("[lwext4] {:?}", c_str);
    0
}

#[no_mangle]
pub extern "C" fn ext4_user_malloc(size: c_size_t) -> *mut c_void {
    malloc(size)
}

#[linkage = "weak"]
#[no_mangle]
pub extern "C" fn calloc(m: c_size_t, n: c_size_t) -> *mut c_void {
    let mem = malloc(m * n);

    extern "C" {
        pub fn memset(dest: *mut c_void, c: c_int, n: c_size_t) -> *mut c_void;
    }
    unsafe { memset(mem, 0, m * n) }
}

#[linkage = "weak"]
#[no_mangle]
pub extern "C" fn realloc(memblock: *mut c_void, size: c_size_t) -> *mut c_void {
    if memblock.is_null() {
        warn!("realloc a a null mem pointer");
        return malloc(size);
    }

    let ptr = memblock.cast::<MemoryControlBlock>();
    let old_size = unsafe { ptr.sub(1).read().size };
    info!("realloc from {} to {}", old_size, size);

    let mem = malloc(size);

    unsafe {
        let old_size = min(size, old_size);
        let mbuf = from_raw_parts_mut(mem as *mut u8, old_size);
        mbuf.copy_from_slice(from_raw_parts_mut(memblock as *mut u8, old_size));
    }
    free(memblock);

    mem
}

#[no_mangle]
pub extern "C" fn ext4_user_free(p: *mut c_void) {
    free(p)
}

struct MemoryControlBlock {
    size: usize,
}
const CTRL_BLK_SIZE: usize = core::mem::size_of::<MemoryControlBlock>();

// C10c: 4 KiB block-buffer pool (BSS, not heap). The C239 frag storm
// fragments the 256 MiB heap below the 4 KiB class (~70 MiB free but no
// contiguous block), so lwext4's per-block 4 KiB allocation in
// ext4_buf_alloc panicked during write-fallback's open(O_CREAT)
// (run36zz/za: the 4 KiB block-buffer allocation failure, sysno=56
// openat flags=0x241 = O_WRONLY|O_CREAT|O_TRUNC). The bcache holds at
// most CONFIG_BLOCK_DEV_CACHE_SIZE=8 buffers (8 x 4096 data + 8 x
// ~150 B ext4_buf headers = 16 allocations), so a static 16-slot pool
// covers all of them and never touches the heap.
const BLOCK_POOL_SLOTS: usize = 16;
const BLOCK_POOL_SLOT: usize = 4096 + CTRL_BLK_SIZE;
const _: () = assert!(BLOCK_POOL_SLOTS <= u16::BITS as usize);
static mut BLOCK_POOL: [u8; BLOCK_POOL_SLOTS * BLOCK_POOL_SLOT] =
    [0u8; BLOCK_POOL_SLOTS * BLOCK_POOL_SLOT];
static BLOCK_POOL_BITMAP: AtomicU16 = AtomicU16::new(0);

/// C10c: take a slot from the static block pool; null when full. The
/// AcqRel fetch_or orders the slot's bitmap claim before the caller
/// writes the slot's data.
fn pool_alloc() -> *mut u8 {
    for i in 0..BLOCK_POOL_SLOTS {
        let mask = 1u16 << i;
        if BLOCK_POOL_BITMAP.fetch_or(mask, Ordering::AcqRel) & mask == 0 {
            unsafe { return BLOCK_POOL.as_mut_ptr().add(i * BLOCK_POOL_SLOT) }
        }
    }
    core::ptr::null_mut()
}

/// C10c: slot index if `p` lies inside the block pool.
fn pool_slot(p: usize) -> Option<usize> {
    unsafe {
        let lo = BLOCK_POOL.as_ptr() as usize;
        let hi = lo + BLOCK_POOL_SLOTS * BLOCK_POOL_SLOT;
        if p >= lo && p < hi {
            Some((p - lo) / BLOCK_POOL_SLOT)
        } else {
            None
        }
    }
}

/// Allocate size bytes memory and return the memory address.
#[linkage = "weak"]
#[no_mangle]
pub extern "C" fn malloc(size: c_size_t) -> *mut c_void {
    // Allocate `(actual length) + 8`. The lowest 8 Bytes are stored in the actual allocated space size.
    let layout = Layout::from_size_align(size + CTRL_BLK_SIZE, 8).unwrap();
    unsafe {
        let mut ptr = alloc(layout);
        if ptr.is_null() && (size as usize) <= 4096 {
            // C10c: serve block buffers from the static pool instead of
            // panicking in the fragmented 256 MiB heap.
            ptr = pool_alloc();
        }
        if ptr.is_null() {
            panic!("malloc failed");
        }

        let ptr = ptr.cast::<MemoryControlBlock>();
        ptr.write(MemoryControlBlock { size });
        ptr.add(1).cast()
    }
}

/// Deallocate memory at ptr address
#[linkage = "weak"]
#[no_mangle]
pub extern "C" fn free(ptr: *mut c_void) {
    if ptr.is_null() {
        warn!("free a null pointer !");
        return;
    }

    // C10c: return pool-owned block buffers to the pool. The Release
    // fetch_and orders the caller's reads of the slot's data before the
    // bitmap clears the slot for reuse.
    if let Some(slot) = pool_slot(ptr as usize) {
        BLOCK_POOL_BITMAP.fetch_and(!(1u16 << slot), Ordering::Release);
        return;
    }

    let ptr = ptr.cast::<MemoryControlBlock>();
    assert!(ptr as usize > CTRL_BLK_SIZE, "free a null pointer"); // ?
    unsafe {
        let ptr = ptr.sub(1);
        let size = ptr.read().size;
        let layout = Layout::from_size_align(size + CTRL_BLK_SIZE, 8).unwrap();
        dealloc(ptr.cast(), layout)
    }
}

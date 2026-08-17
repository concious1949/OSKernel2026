#![no_std]

extern crate alloc;

use alloc::{
    ffi::CString,
    string::{String, ToString},
    sync::Arc,
    vec::Vec,
};
use core::iter::zip;
use devices::get_blk_device;
use libc_types::types::{Stat, StatFS, StatMode, TimeSpec};
use lwext4_rust::{
    Ext4BlockWrapper, Ext4File, InodeTypes, KernelDevOp,
    bindings::{
        EOK, O_CREAT, O_RDONLY, O_RDWR, O_TRUNC, O_WRONLY, ext4_dir, ext4_dir_close,
        ext4_dir_open, ext4_fsymlink, ext4_mknod, ext4_readlink,
    },
};
use sync::Mutex;
use syscalls::Errno;
use vfscore::{DirEntry, FileSystem, FileType, INodeInterface, VfsResult};

const BLOCK_SIZE: usize = 0x200;

/// Serializes ALL lwext4 entry points. lwext4's own mount lock covers only
/// the file ops (fopen/fread/fwrite); dir_read/stat/fsync/readlink and the
/// raw inode paths are unlocked, so concurrent operations from different
/// tasks race on the shared block cache (LRU eviction, refcounts) and the
/// block allocator. Kept as defense-in-depth; NOTE (2026-08-10): the lock
/// was NOT proven to fix the libcore rlib archive corruption — it recurred
/// on the 12:53Z final run with EXT4_GLOBAL in place (C11 packet). Root
/// cause OPEN; C11 diagnostics decide the first inconsistent boundary.
/// The per-file Ext4FileWrapper Mutex cannot cover cross-file sharing.
static EXT4_GLOBAL: Mutex<()> = Mutex::new(());

/// C15 freeze-root probe (feature `stallprobe` only; NEVER in a candidate):
/// EXT4_GLOBAL owner metadata.  The acquire path records the owner hart +
/// op in atomics (no allocation); the release clears them.  A waiter that
/// has spun ~2M iterations prints the wait state once (its hart/op, the
/// owner's hart/op, and `reentry` = owner-hart == waiter-hart — the
/// same-hart reentrant-fault signature).  The print is heap-free
/// (core::fmt + serial only) and rate-limited; it runs as a WAITER, not
/// inside the critical section.
const EXT4_OP_RENAME: u64 = 0;
const EXT4_OP_READAT: u64 = 1;
const EXT4_OP_WRITEAT: u64 = 2;
const EXT4_OP_FLUSH: u64 = 3;
const EXT4_OP_MKDIR: u64 = 4;
const EXT4_OP_SYMLINK: u64 = 5;
const EXT4_OP_RESOLVE_LINK: u64 = 6;
const EXT4_OP_READ_DIR: u64 = 7;
const EXT4_OP_LOOKUP: u64 = 8;
const EXT4_OP_CREATE: u64 = 9;
const EXT4_OP_TRUNCATE: u64 = 10;
const EXT4_OP_UNLINK: u64 = 11;
const EXT4_OP_STAT: u64 = 12;
const EXT4_OP_CHMOD: u64 = 13;

#[cfg(feature = "stallprobe")]
mod ext4_owner {
    use core::sync::atomic::{AtomicBool, AtomicU64, Ordering};
    use polyhal::{hart_id, println};

    const OP_NAMES: [&str; 14] = [
        "rename", "readat", "writeat", "flush", "mkdir", "symlink",
        "resolve_link", "read_dir", "lookup", "create", "truncate",
        "unlink", "stat", "chmod",
    ];
    // ~100 ms of spin at 2 GHz: far above normal contention, far below the
    // freeze's unbounded waits — the report fires only when the lock is
    // genuinely stuck.
    const SPIN_REPORT_AT: u64 = 50_000_000;

    static OWNER_HART: AtomicU64 = AtomicU64::new(u64::MAX);
    static OWNER_OP: AtomicU64 = AtomicU64::new(u64::MAX);
    static WAIT_REPORTED: AtomicBool = AtomicBool::new(false);

    pub struct Ext4Guard(sync::MutexGuard<'static, ()>);

    impl Drop for Ext4Guard {
        fn drop(&mut self) {
            OWNER_HART.store(u64::MAX, Ordering::Relaxed);
            OWNER_OP.store(u64::MAX, Ordering::Relaxed);
        }
    }

    pub fn lock(op: u64) -> Ext4Guard {
        let mut spins = 0u64;
        let guard = loop {
            match crate::EXT4_GLOBAL.try_lock() {
                Some(g) => break g,
                None => {
                    spins += 1;
                    if spins == SPIN_REPORT_AT
                        && WAIT_REPORTED
                            .compare_exchange(false, true, Ordering::Relaxed, Ordering::Relaxed)
                            .is_ok()
                    {
                        let owner_hart = OWNER_HART.load(Ordering::Relaxed);
                        let owner_op = OWNER_OP.load(Ordering::Relaxed);
                        println!(
                            "[stallprobe] EXT4-WAIT hart={} op={} owner_hart={} owner_op={} reentry={}",
                            hart_id(),
                            OP_NAMES[op as usize],
                            if owner_hart == u64::MAX {
                                "-"
                            } else {
                                "seen"
                            },
                            if owner_op == u64::MAX {
                                "-"
                            } else {
                                OP_NAMES[owner_op as usize]
                            },
                            (owner_hart == hart_id() as u64) as u64,
                        );
                    }
                }
            }
        };
        OWNER_HART.store(hart_id() as u64, Ordering::Relaxed);
        OWNER_OP.store(op, Ordering::Relaxed);
        Ext4Guard(guard)
    }
}

#[cfg(feature = "stallprobe")]
fn ext4_lock(op: u64) -> ext4_owner::Ext4Guard {
    ext4_owner::lock(op)
}

#[cfg(not(feature = "stallprobe"))]
fn ext4_lock(_op: u64) -> sync::MutexGuard<'static, ()> {
    EXT4_GLOBAL.lock()
}

pub struct Ext4DiskWrapper {
    block_id: usize,
    offset: usize,
    blk_id: usize,
}

impl Ext4DiskWrapper {
    /// Create a new disk.
    pub const fn new(blk_id: usize) -> Self {
        Self {
            block_id: 0,
            offset: 0,
            blk_id,
        }
    }

    /// Get the position of the cursor.
    #[inline]
    pub fn position(&self) -> u64 {
        (self.block_id * BLOCK_SIZE + self.offset) as u64
    }

    /// Set the position of the cursor.
    #[inline]
    pub fn set_position(&mut self, pos: u64) {
        self.block_id = pos as usize / BLOCK_SIZE;
        self.offset = pos as usize % BLOCK_SIZE;
    }
}

impl KernelDevOp for Ext4DiskWrapper {
    type DevType = Self;

    fn write(dev: &mut Self::DevType, buf: &[u8]) -> Result<usize, i32> {
        assert!(dev.offset % BLOCK_SIZE == 0);
        get_blk_device(dev.blk_id)
            .expect("can't find block device")
            .write_blocks(dev.block_id, buf);
        dev.block_id += buf.len() / BLOCK_SIZE;
        Ok(buf.len())
    }

    fn read(dev: &mut Self::DevType, buf: &mut [u8]) -> Result<usize, i32> {
        assert!(dev.offset % BLOCK_SIZE == 0);
        get_blk_device(dev.blk_id)
            .expect("can't find block device")
            .read_blocks(dev.block_id, buf);
        dev.block_id += buf.len() / BLOCK_SIZE;
        Ok(buf.len())
    }

    fn seek(dev: &mut Self::DevType, off: i64, whence: i32) -> Result<i64, i32> {
        let size = get_blk_device(dev.blk_id)
            .expect("can't seek to device")
            .capacity();
        let new_pos = match whence as u32 {
            lwext4_rust::bindings::SEEK_SET => Some(off),
            lwext4_rust::bindings::SEEK_CUR => {
                dev.position().checked_add_signed(off).map(|v| v as i64)
            }
            lwext4_rust::bindings::SEEK_END => size.checked_add_signed(off as _).map(|v| v as i64),
            _ => Some(off),
        }
        .ok_or(-1)?;

        if new_pos as u64 > (size as _) {
            log::warn!("Seek beyond the end of the block device");
        }
        dev.set_position(new_pos as u64);
        Ok(new_pos)
    }

    fn flush(_dev: &mut Self::DevType) -> Result<usize, i32> {
        get_blk_device(_dev.blk_id)
            .ok_or(-1)?
            .flush()
            .map_err(|_| -1)?;
        Ok(0)
    }
}

pub struct Ext4FileSystem {
    _inner: Ext4BlockWrapper<Ext4DiskWrapper>,
    root: Arc<dyn INodeInterface>,
}

unsafe impl Sync for Ext4FileSystem {}
unsafe impl Send for Ext4FileSystem {}

impl Ext4FileSystem {
    pub fn new(blk_id: usize) -> Arc<Self> {
        let disk = Ext4DiskWrapper::new(blk_id);
        let inner = Ext4BlockWrapper::<Ext4DiskWrapper>::new(disk)
            .expect("failed to initialize EXT4 filesystem");
        let root = Arc::new(Ext4FileWrapper::new("/", InodeTypes::EXT4_DE_DIR));
        Arc::new(Self {
            _inner: inner,
            root,
        })
    }
}

#[inline(always)]
fn map_ext4_err(err: i32) -> Errno {
    Errno::new(err)
}

impl FileSystem for Ext4FileSystem {
    fn root_dir(&self) -> Arc<dyn INodeInterface> {
        self.root.clone()
    }

    fn name(&self) -> &str {
        "ext4"
    }

    fn supports_atomic_rename(&self) -> bool {
        true
    }

    fn atomic_rename(&self, source: &str, target: &str) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_RENAME);
        let mut root = Ext4File::new("/", InodeTypes::EXT4_DE_DIR);
        root.file_rename(source, target).map_err(map_ext4_err)?;
        #[cfg(feature = "c11diag")]
        c11diag::on_rename(source, target);
        Ok(())
    }
}

pub struct Ext4FileWrapper {
    file_type: FileType,
    inner: Mutex<Ext4File>,
}

impl Ext4FileWrapper {
    fn new(path: &str, types: InodeTypes) -> Self {
        let file: Ext4File = Ext4File::new(path, types);
        let file_type = map_ext4_type(file.get_type());
        Self {
            file_type,
            inner: Mutex::new(file),
        }
    }
}

unsafe impl Send for Ext4FileWrapper {}
unsafe impl Sync for Ext4FileWrapper {}

pub fn map_ext4_type(value: InodeTypes) -> FileType {
    match value {
        InodeTypes::EXT4_DE_UNKNOWN => FileType::File,
        InodeTypes::EXT4_DE_REG_FILE => FileType::File,
        InodeTypes::EXT4_DE_DIR => FileType::Directory,
        InodeTypes::EXT4_DE_CHRDEV => FileType::Device,
        InodeTypes::EXT4_DE_BLKDEV => FileType::Device,
        InodeTypes::EXT4_DE_FIFO => FileType::Fifo,
        InodeTypes::EXT4_DE_SOCK => FileType::Socket,
        InodeTypes::EXT4_DE_SYMLINK => FileType::Link,
        InodeTypes::EXT4_INODE_MODE_FIFO => todo!(),
        InodeTypes::EXT4_INODE_MODE_CHARDEV => todo!(),
        InodeTypes::EXT4_INODE_MODE_DIRECTORY => todo!(),
        InodeTypes::EXT4_INODE_MODE_BLOCKDEV => todo!(),
        InodeTypes::EXT4_INODE_MODE_FILE => todo!(),
        InodeTypes::EXT4_INODE_MODE_SOFTLINK => todo!(),
        InodeTypes::EXT4_INODE_MODE_SOCKET => todo!(),
        InodeTypes::EXT4_INODE_MODE_TYPE_MASK => todo!(),
    }
}

impl Ext4FileWrapper {
    fn path_deal_with(&self, path: &str) -> String {
        if path.starts_with('/') {
            log::warn!("path_deal_with: {}", path);
        }
        let p = path.trim_matches('/'); // 首尾去除
        if p.is_empty() || p == "." {
            return String::new();
        }

        if let Some(rest) = p.strip_prefix("./") {
            //if starts with "./"
            return self.path_deal_with(rest);
        }
        let rest_p = p.replace("//", "/");
        if p != rest_p {
            return self.path_deal_with(&rest_p);
        }

        //Todo ? ../
        //注：lwext4创建文件必须提供文件path的绝对路径
        let file = self.inner.lock();
        let parent = file.get_path();
        let parent = parent.to_str().unwrap().trim_end_matches('/');
        // Avoid producing "//component" when parent is the root "/".
        let fpath = if parent.is_empty() {
            String::from("/") + p
        } else {
            String::from(parent) + "/" + p
        };
        fpath
    }
}

impl INodeInterface for Ext4FileWrapper {
    fn readat(&self, offset: usize, buffer: &mut [u8]) -> VfsResult<usize> {
        let _g = ext4_lock(EXT4_OP_READAT);

        let mut file = self.inner.lock();
        let path = file.get_path();
        let path = path.to_str().unwrap();
        file.file_open(path, O_RDONLY).map_err(map_ext4_err)?;
        #[cfg(feature = "c11diag")]
        let diag_inode = file.file_inode_get();
        file.file_seek(offset as _, 0).map_err(map_ext4_err)?;
        let rsize = file.file_read(buffer).map_err(map_ext4_err)?;
        let _ = file.file_close();
        #[cfg(feature = "c11diag")]
        c11diag::on_open(path, diag_inode);
        #[cfg(feature = "c11diag")]
        c11diag::on_read(path, diag_inode, offset, &buffer[..rsize]);
        Ok(rsize)
    }

    fn writeat(&self, offset: usize, buffer: &[u8]) -> VfsResult<usize> {
        let _g = ext4_lock(EXT4_OP_WRITEAT);

        let mut file = self.inner.lock();
        let path = file.get_path();
        let path = path.to_str().unwrap();
        file.file_open(path, O_RDWR).map_err(map_ext4_err)?;
        #[cfg(feature = "c11diag")]
        let diag_inode = file.file_inode_get();
        file.file_seek(offset as _, 0).map_err(map_ext4_err)?;
        let wsize = file.file_write(buffer).map_err(map_ext4_err)?;
        let _ = file.file_close();
        #[cfg(feature = "c11diag")]
        c11diag::on_open(path, diag_inode);
        #[cfg(feature = "c11diag")]
        c11diag::on_write(path, diag_inode, offset, &buffer[..wsize]);
        Ok(wsize)
    }

    /// fsync/fdatasync: flush the block cache of this file's mount to the
    /// device, then flush the device's write cache (VIRTIO_BLK_T_FLUSH).
    /// No fake success — a flush failure surfaces to the caller.
    fn flush(&self) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_FLUSH);
        self.inner.lock().file_cache_flush().map_err(map_ext4_err)?;
        for dev in devices::get_blk_devices() {
            dev.flush().map_err(|_| Errno::EIO)?;
        }
        Ok(())
    }

    fn mkdir(&self, name: &str) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_MKDIR);

        log::warn!("mkdir name: {}", name);
        let fpath = self.path_deal_with(name);
        self.inner.lock().dir_mk(&fpath).map_err(map_ext4_err)?;
        Ok(())
    }

    fn rmdir(&self, name: &str) -> VfsResult<()> {
        self.unlink(name)
    }

    fn remove(&self, name: &str) -> VfsResult<()> {
        self.unlink(name)
    }

    fn symlink(&self, name: &str, src: &str) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_SYMLINK);

        let fpath = self.path_deal_with(name);
        let fpath = fpath.as_str();
        if fpath.is_empty() {
            return Ok(());
        }
        let mut file = Ext4File::new(fpath, InodeTypes::EXT4_DE_SYMLINK);
        if file.check_inode_exist(fpath, InodeTypes::EXT4_DE_SYMLINK) {
            return Err(Errno::EEXIST);
        }
        let c_fpath = CString::new(fpath).unwrap();
        let c_src = CString::new(src).unwrap();
        unsafe {
            Errno::from_ret(ext4_fsymlink(c_src.into_raw(), c_fpath.into_raw()) as _)?;
        }
        Ok(())
    }

    fn resolve_link(&self) -> VfsResult<String> {
        let _g = ext4_lock(EXT4_OP_RESOLVE_LINK);

        let file = self.inner.lock();
        let path = file.get_path();
        let path = path.to_str().unwrap();
        let mut buffer = [0u8; 100];
        let mut rsize = 0;
        unsafe {
            Errno::from_ret(ext4_readlink(
                path.as_ptr() as _,
                buffer.as_mut_ptr() as _,
                buffer.len() as _,
                &mut rsize,
            ) as _)?;
        }
        let str = String::from_utf8_lossy(&buffer[..rsize]);
        Ok(str.to_string())
    }

    fn read_dir(&self) -> VfsResult<Vec<DirEntry>> {
        let _g = ext4_lock(EXT4_OP_READ_DIR);

        let iters = self
            .inner
            .lock()
            .lwext4_dir_entries()
            .map_err(map_ext4_err)?;
        let mut ans = Vec::new();
        for (name, file_type) in zip(iters.0, iters.1) {
            ans.push(DirEntry {
                filename: CString::from_vec_with_nul(name)
                    .map_err(|_| Errno::EINVAL)?
                    .to_str()
                    .map_err(|_| Errno::EINVAL)?
                    .to_string(),
                len: 0,
                file_type: map_ext4_type(file_type),
            })
        }
        Ok(ans)
    }

    fn lookup(&self, name: &str) -> VfsResult<Arc<dyn INodeInterface>> {
        let _g = ext4_lock(EXT4_OP_LOOKUP);

        let fpath = self.path_deal_with(name);
        let fpath = fpath.as_str();
        if fpath.is_empty() {
            return Ok(Arc::new(Ext4FileWrapper::new("/", InodeTypes::EXT4_DE_DIR)));
        }

        let mut file = self.inner.lock();

        if file.check_inode_exist(fpath, InodeTypes::EXT4_DE_DIR) {
            Ok(Arc::new(Ext4FileWrapper::new(
                fpath,
                InodeTypes::EXT4_DE_DIR,
            )))
        } else if file.check_inode_exist(fpath, InodeTypes::EXT4_DE_REG_FILE) {
            Ok(Arc::new(Ext4FileWrapper::new(
                fpath,
                InodeTypes::EXT4_DE_REG_FILE,
            )))
        } else if file.check_inode_exist(fpath, InodeTypes::EXT4_DE_SYMLINK) {
            Ok(Arc::new(Ext4FileWrapper::new(
                fpath,
                InodeTypes::EXT4_DE_SYMLINK,
            )))
        } else if file.check_inode_exist(fpath, InodeTypes::EXT4_DE_FIFO) {
            Ok(Arc::new(Ext4FileWrapper::new(
                fpath,
                InodeTypes::EXT4_DE_FIFO,
            )))
        } else {
            Err(Errno::ENOENT)
        }
    }

    fn create(&self, name: &str, ty: FileType) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_CREATE);

        let ext4_type = match ty {
            FileType::Directory => InodeTypes::EXT4_DE_DIR,
            FileType::File => InodeTypes::EXT4_DE_REG_FILE,
            FileType::Fifo => InodeTypes::EXT4_DE_FIFO,
            _ => unimplemented!(),
        };

        let fpath = self.path_deal_with(name);
        let fpath = fpath.as_str();
        if fpath.is_empty() {
            return Ok(());
        }
        let mut file = self.inner.lock();
        if file.check_inode_exist(fpath, ext4_type.clone()) {
            Ok(())
        } else {
            if ext4_type == InodeTypes::EXT4_DE_DIR {
                file.dir_mk(fpath).map_err(map_ext4_err)?;
            } else if ext4_type == InodeTypes::EXT4_DE_FIFO {
                let c_fpath = CString::new(fpath).unwrap();
                unsafe {
                    Errno::from_ret(ext4_mknod(c_fpath.into_raw(), ext4_type as _, 0) as _)?;
                }
            } else {
                file.file_open(fpath, O_WRONLY | O_CREAT | O_TRUNC)
                    .map_err(map_ext4_err)?;
                file.file_close().map_err(map_ext4_err)?;
            }
            Ok(())
        }
    }

    fn truncate(&self, size: usize) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_TRUNCATE);

        let mut file = self.inner.lock();
        let path = file.get_path();
        let path = path.to_str().unwrap();
        file.file_open(path, O_RDWR).map_err(map_ext4_err)?;
        #[cfg(feature = "c11diag")]
        let diag_inode = file.file_inode_get();

        file.file_truncate(size as _).map_err(map_ext4_err)?;
        let _ = file.file_close();
        #[cfg(feature = "c11diag")]
        c11diag::on_truncate(path, diag_inode, size);
        Ok(())
    }

    fn unlink(&self, name: &str) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_UNLINK);

        let fpath = self.path_deal_with(name);
        let mut file = self.inner.lock();
        if file.check_inode_exist(&fpath, InodeTypes::EXT4_DE_DIR) {
            // Recursive directory remove
            file.dir_rm(&fpath)
        } else {
            file.file_remove(&fpath)
        }
        .map_err(map_ext4_err)?;
        Ok(())
    }

    fn stat(&self, stat: &mut Stat) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_STAT);

        let mut file = self.inner.lock();

        // Stable per-filesystem device identity so that glibc ld.so
        // can distinguish objects across shared-library loads via
        // the (st_dev, st_ino) pair.  Every file on this filesystem
        // shares one device number.
        stat.dev = 1;

        // For regular files, open the inode so that file_desc.inode
        // carries the real on-disk inode number.  For directories,
        // symlinks, and special files, keep the old constant inode
        // for now: glibc ld.so only needs regular-file fstat(2)
        // identity, and the intermediate walk-component stat(2)
        // calls are not symlink-detection-critical on this kernel.
        if self.file_type == FileType::File {
            let path = file.get_path();
            let path = path.to_str().unwrap();
            file.file_open(path, O_RDONLY).map_err(map_ext4_err)?;
            stat.ino = file.file_inode_get() as u64;
            stat.size = file.file_size();
            let _ = file.file_close();
        } else {
            // ext4_fopen does not provide directory inode identity; obtain it
            // through an ext4 directory descriptor instead.
            let path = file.get_path();
            if let Ok(path) = path.to_str() {
                let c_path = CString::new(path).expect("CString::new failed");
                let mut dir: ext4_dir = unsafe { core::mem::zeroed() };
                if unsafe { ext4_dir_open(&mut dir, c_path.as_ptr()) } == EOK as i32 {
                    stat.ino = dir.f.inode as u64;
                    unsafe {
                        ext4_dir_close(&mut dir);
                    }
                }
            }
            stat.size = file.file_size();
        }

        let mode = file.file_mode_get().map_err(map_ext4_err)?;
        // Older images were created while ext4 chmod was a VFS no-op, leaving
        // only the type bits on newly-created regular files and directories.
        // Keep their on-disk type and restore the modes those creation paths
        // requested until chmod persists a real mode below.
        let mode = if mode & 0o777 == 0 {
            match self.file_type {
                FileType::Directory => mode | 0o777,
                FileType::File => mode | 0o666,
                _ => mode,
            }
        } else {
            mode
        };
        stat.mode = StatMode::from_bits_truncate(mode);
        stat.nlink = 1;
        stat.uid = 0;
        stat.gid = 0;
        stat.blksize = 512;
        stat.blocks = 0;
        stat.rdev = 0;
        stat.atime.nsec = 0;
        stat.atime.sec = 0;
        stat.ctime.nsec = 0;
        stat.ctime.sec = 0;
        stat.mtime.nsec = 0;
        stat.mtime.sec = 0;

        Ok(())
    }

    fn chmod(&self, mode: StatMode) -> VfsResult<()> {
        let _g = ext4_lock(EXT4_OP_CHMOD);

        let mut file = self.inner.lock();
        let type_bits = file.file_mode_get().map_err(map_ext4_err)? & 0o170000;
        file.file_mode_set(type_bits | (mode.bits() & 0o7777))
            .map_err(map_ext4_err)?;
        Ok(())
    }

    fn statfs(&self, statfs: &mut StatFS) -> VfsResult<()> {
        statfs.ftype = 32;
        statfs.bsize = 512;
        statfs.blocks = 80;
        statfs.bfree = 40;
        statfs.bavail = 0;
        statfs.files = 32;
        statfs.ffree = 0;
        statfs.fsid = 32;
        statfs.namelen = 20;
        statfs.frsize = statfs.bsize;
        statfs.flags = 0;
        statfs.spare = [0; 4];
        Ok(())
    }

    fn utimes(&self, _times: &mut [TimeSpec]) -> VfsResult<()> {
        log::warn!("not support utimes for utimes now");
        // Err(vfscore::VfsError::NotSupported)
        Ok(())
    }
}

/// C11 diagnostic probes (feature `c11diag` only; NEVER in a candidate).
/// Behavior-invariant: no locks added, no allocation, rate-bounded prints.
///
/// C14 round-3 (2026-08-14): file identity is the REAL ext4 inode (captured
/// after ext4_fopen), not the path hash — rustc writes the archive under a
/// temp name and reads it back under the final name after rename, so
/// path-keyed records can never meet.  Rename preserves the inode, so
/// inode-keyed matching crosses the rename boundary.
///
/// The round-1 exact-range ring (same (offset,length) only) could never
/// meet a ~43 KiB archive write read back in 4 KiB chunks.  The round-2
/// SHADOW replaces it: the raw bytes of every write to ONE inode are kept
/// byte-for-byte, and every read on that inode is compared byte-for-byte,
/// reporting the FIRST differing file offset with the expected/actual byte
/// and a 32-byte window around it.  The shadow binds to the first archive
/// candidate write. Rust's archive writer uses a path such as
/// `.tmpXXXX.temp-archive/tmp.a`, which does not contain `libcore`; the final
/// rename target does. Read-only toolchain copies are never written, so they
/// cannot bind. Shadow capacity overflow (2 MiB) and
/// writes on a second inode are reported EXPLICITLY, never silently
/// dropped.  OPEN records bind inode <-> path; RENAME records bind the temp
/// name <-> final name.  The syscall layer (kernel/kernel/src/diag.rs)
/// emits [C14K] records with the path hash, the REAL landing offset, and
/// pre/post user-buffer hashes; the analyzer joins the two layers on
/// (path_hash, offset, len) in time order, attributing corruption to
/// user-buffer/toolchain (both layers agree), usercopy/lifetime (syscall
/// pre-hash != FS write hash), or FS cache/mapping (shadow write vs read
/// disagree).
#[cfg(feature = "c11diag")]
mod c11diag {
    use polyhal::{print, println};
    use core::sync::atomic::{AtomicU32, AtomicU64, AtomicU8, Ordering};
    use devices::utils::fnv1a32;

    /// Byte-exact readback shadow: 2 MiB of the archive inode's content.
    const SHADOW_SIZE: usize = 2 * 1024 * 1024;
    const SAMPLE: usize = 32;

    static SHADOW: [AtomicU8; SHADOW_SIZE] = [const { AtomicU8::new(0) }; SHADOW_SIZE];
    /// Inode the shadow is bound to; 0 = not yet bound (archive write phase
    /// not reached). Bound by the first archive-candidate write.
    static SHADOW_INODE: AtomicU64 = AtomicU64::new(0);
    /// High-water mark: highest end offset applied to the shadow, so a read
    /// compares only bytes that were actually written.
    static SHADOW_HWM: AtomicU32 = AtomicU32::new(0);

    static N_WRITE: AtomicU32 = AtomicU32::new(0);
    static N_READ: AtomicU32 = AtomicU32::new(0);
    static N_TRUNC: AtomicU32 = AtomicU32::new(0);
    static N_OPEN: AtomicU32 = AtomicU32::new(0);
    static N_RENAME: AtomicU32 = AtomicU32::new(0);
    static N_SHADOW_OTHER: AtomicU32 = AtomicU32::new(0);
    static N_SHADOW_OVERFLOW: AtomicU32 = AtomicU32::new(0);
    static N_SHADOW_CHECK: AtomicU32 = AtomicU32::new(0);
    static N_SHADOW_MISMATCH: AtomicU32 = AtomicU32::new(0);
    static N_ARCHIVE_OPEN: AtomicU32 = AtomicU32::new(0);
    static N_ARCHIVE_WRITE: AtomicU32 = AtomicU32::new(0);
    static N_ARCHIVE_READ: AtomicU32 = AtomicU32::new(0);

    const GENERAL_EVENT_CAP: u32 = 1024;
    const ARCHIVE_EVENT_CAP: u32 = 4096;

    #[inline]
    fn archive_path(path: &str) -> bool {
        // The temporary archive directory is deliberately matched with a
        // slash: this excludes `libc.a.temp-archive-*.a` prebuilt renames.
        path.contains("libcore") || path.contains(".temp-archive/")
    }

    #[inline]
    fn emit_event(general_n: u32, archive_n: u32, is_archive: bool) -> bool {
        if is_archive {
            archive_n < ARCHIVE_EVENT_CAP
        } else {
            general_n < GENERAL_EVENT_CAP
        }
    }

    #[inline]
    fn relevant(path: &str) -> bool {
        // Final name, archive temp directories, the crate filter, and the
        // whole build target dir: archive content is WRITTEN under the temp
        // name and READ back under the final name after rename. Volume is
        // bounded by the per-kind print caps.
        path.contains("libcore")
            || path.contains(".rlib")
            || path.contains("target/riscv64gc-unknown-linux-musl")
            || path.contains("target/loongarch64-unknown-linux-musl")
            // C13: the zero-fill regression test paths (/tmp/c13zf-* and
            // the storage-contract /tmp/c11sc-*).  The hole reads are
            // never-written regions, so the write-compare below cannot
            // fire for them; the first-16-bytes content print in on_read
            // shows what the FS actually returns at the boundary.
            || path.contains("c13zf")
            || path.contains("c11sc")
    }

    /// Bind inode <-> path.  Fired on every successful open of a relevant
    /// path (readat/writeat open per call), so the temp name and the final
    /// name both appear next to the inode the write/read records use.
    pub fn on_open(path: &str, inode: u32) {
        if !relevant(path) {
            return;
        }
        let is_archive = archive_path(path);
        let n = N_OPEN.fetch_add(1, Ordering::Relaxed);
        let archive_n = if is_archive {
            N_ARCHIVE_OPEN.fetch_add(1, Ordering::Relaxed)
        } else {
            0
        };
        if (is_archive && archive_n < ARCHIVE_EVENT_CAP)
            || (!is_archive && (n < 4096 || n % 4096 == 0))
        {
            println!("[C11F] OPEN i={} p={}", inode, path);
        }
    }

    /// Rename association: the temp name becomes the final name on the
    /// same inode.  Bounded (renames are rare; the cap is a backstop).
    pub fn on_rename(old_path: &str, new_path: &str) {
        let n = N_RENAME.fetch_add(1, Ordering::Relaxed);
        if n < 256 || n % 1024 == 0 {
            println!("[C11F] RENAME old={} new={}", old_path, new_path);
        }
    }

    pub fn on_write(path: &str, inode: u32, offset: usize, buf: &[u8]) {
        let is_rel = relevant(path);
        if is_rel {
            let is_archive = archive_path(path);
            let n = N_WRITE.fetch_add(1, Ordering::Relaxed);
            let archive_n = if is_archive {
                N_ARCHIVE_WRITE.fetch_add(1, Ordering::Relaxed)
            } else {
                0
            };
            if emit_event(n, archive_n, is_archive) {
                println!(
                    "[C11F] WRITE i={} p={} o={:#x} l={} h={:08x}",
                    inode,
                    fnv1a32(path.as_bytes()),
                    offset,
                    buf.len(),
                    fnv1a32(buf)
                );
            }
        }
        // Bind/apply the shadow on archive-candidate paths. In particular,
        // the temp archive directory does not contain "libcore".
        if !archive_path(path) {
            return;
        }
        let ino = inode as u64;
        if SHADOW_INODE.load(Ordering::Relaxed) == 0 {
            if SHADOW_INODE
                .compare_exchange(0, ino, Ordering::Relaxed, Ordering::Relaxed)
                .is_ok()
            {
                println!(
                    "[C11F] SHADOW-BOUND i={} p={} path={}",
                    inode,
                    fnv1a32(path.as_bytes()),
                    path
                );
            }
        }
        if SHADOW_INODE.load(Ordering::Relaxed) != ino {
            // A second write inode (e.g. a later archive rebuild creates a
            // fresh temp file): reported explicitly, never silently dropped.
            let m = N_SHADOW_OTHER.fetch_add(1, Ordering::Relaxed);
            if m < 8 || m % 512 == 0 {
                println!(
                    "[C11F] SHADOW-OTHER-INODE i={} p={} #{}",
                    inode,
                    fnv1a32(path.as_bytes()),
                    m
                );
            }
            return;
        }
        // Apply the write to the shadow (only the in-capacity prefix).
        let end = offset.saturating_add(buf.len());
        if end > SHADOW_SIZE {
            let m = N_SHADOW_OVERFLOW.fetch_add(1, Ordering::Relaxed);
            if m < 8 || m % 512 == 0 {
                println!(
                    "[C11F] SHADOW-OVERFLOW o={:#x} l={} cap={:#x} #{}",
                    offset, buf.len(), SHADOW_SIZE, m
                );
            }
        }
        let apply = if offset < SHADOW_SIZE {
            core::cmp::min(end, SHADOW_SIZE) - offset
        } else {
            0
        };
        for (i, b) in buf[..apply].iter().enumerate() {
            SHADOW[offset + i].store(*b, Ordering::Relaxed);
        }
        if apply > 0 {
            let applied_end = offset + apply;
            SHADOW_HWM.fetch_max(applied_end as u32, Ordering::Relaxed);
        }
    }

    pub fn on_read(path: &str, inode: u32, offset: usize, buf: &[u8]) {
        if relevant(path) {
            let is_archive = archive_path(path);
            let n = N_READ.fetch_add(1, Ordering::Relaxed);
            let archive_n = if is_archive {
                N_ARCHIVE_READ.fetch_add(1, Ordering::Relaxed)
            } else {
                0
            };
            if emit_event(n, archive_n, is_archive) {
                println!(
                    "[C11F] READ i={} p={} o={:#x} l={} h={:08x}",
                    inode,
                    fnv1a32(path.as_bytes()),
                    offset,
                    buf.len(),
                    fnv1a32(buf)
                );
                // C13: bounded content sample for the zero-fill paths (first
                // 16 bytes) — distinguishes "FS returned garbage" (device/
                // cache provenance) from "FS returned zeros, corruption
                // below".
                if path.contains("c13zf") || path.contains("c11sc") {
                    print!("[C11F]  b=");
                    for b in &buf[..core::cmp::min(16, buf.len())] {
                        print!("{:02x}", b);
                    }
                    println!();
                }
            }
        }
        // Byte-exact compare on the shadow inode only, so the temp-name
        // write meets the final-name read across the rename.  Only bytes
        // that were actually written (offset+j < HWM) are judged.
        if SHADOW_INODE.load(Ordering::Relaxed) != inode as u64 {
            return;
        }
        let hwm = SHADOW_HWM.load(Ordering::Relaxed) as usize;
        let cmp_end = core::cmp::min(buf.len(), hwm.saturating_sub(offset));
        let mut bad = 0usize;
        let mut first_j: Option<usize> = None;
        for j in 0..cmp_end {
            if SHADOW[offset + j].load(Ordering::Relaxed) != buf[j] {
                bad += 1;
                if first_j.is_none() {
                    first_j = Some(j);
                }
            }
        }
        let m = N_SHADOW_CHECK.fetch_add(1, Ordering::Relaxed);
        if m < 512 || m % 2048 == 0 {
            println!(
                "[C11F] SHADOW-CHECK i={} o={:#x} l={} cmp={} bad={}",
                inode, offset, buf.len(), cmp_end, bad
            );
        }
        if let Some(j) = first_j {
            let mm = N_SHADOW_MISMATCH.fetch_add(1, Ordering::Relaxed);
            if mm < 8 || mm % 512 == 0 {
                println!(
                    "[C11F] SHADOW-MISMATCH i={} o={:#x} l={} exp={:#04x} act={:#04x} #{}",
                    inode,
                    offset + j,
                    buf.len(),
                    SHADOW[offset + j].load(Ordering::Relaxed),
                    buf[j],
                    mm
                );
                // 32-byte window around the first error, within the compared
                // region (bytes beyond HWM have no expected value).
                let ws = offset + j - core::cmp::min(j, 16);
                let we = core::cmp::min(offset + cmp_end, ws + SAMPLE);
                print!("[C11F]  sw=");
                for k in ws..we {
                    print!("{:02x}", SHADOW[k].load(Ordering::Relaxed));
                }
                println!();
                print!("[C11F]  aw=");
                for k in ws..we {
                    print!("{:02x}", buf[k - offset]);
                }
                println!();
            }
        }
    }

    pub fn on_truncate(path: &str, inode: u32, size: usize) {
        if !relevant(path) {
            return;
        }
        let n = N_TRUNC.fetch_add(1, Ordering::Relaxed);
        if n < 1024 {
            println!(
                "[C11F] TRUNC i={} p={} s={:#x}",
                inode,
                fnv1a32(path.as_bytes()),
                size
            );
        }
    }
}

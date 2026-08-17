use crate::{dentry::get_mounted, pathbuf::PathBuf, WaitBlockingRead, WaitBlockingWrite};
use alloc::{string::String, sync::Arc, vec::Vec};
use libc_types::{
    fcntl::OpenFlags,
    poll::PollEvent,
    types::{Dirent64, Stat, StatFS, StatMode, TimeSpec},
};
use sync::Mutex;
use syscalls::Errno;
use vfscore::{DirEntry, FileType, INodeInterface, SeekFrom, VfsResult};

const DIRENT64_NAME_OFFSET: usize = core::mem::offset_of!(Dirent64, name);
const DIRENT64_ALIGNMENT: usize = core::mem::align_of::<Dirent64>();

fn dirent64_type(file_type: FileType) -> u8 {
    match file_type {
        FileType::Fifo => 1,
        FileType::Directory => 4,
        FileType::File => 8,
        FileType::Link => 10,
        FileType::Socket => 12,
        FileType::Device => 0,
    }
}

pub struct File {
    pub inner: Arc<dyn INodeInterface>,
    path_buf: PathBuf,
    pub offset: Arc<Mutex<usize>>,
    pub flags: Mutex<OpenFlags>,
}

impl Clone for File {
    fn clone(&self) -> Self {
        Self {
            inner: self.inner.clone(),
            path_buf: self.path_buf.clone(),
            offset: self.offset.clone(),
            flags: Mutex::new(self.flags.lock().clone()),
        }
    }
}

/// Walk a path, following all symlinks for every component.
/// `depth` tracks global symlink-following depth across recursive calls.
fn walk(path: &PathBuf, depth: usize) -> VfsResult<Arc<dyn INodeInterface>> {
    let (de, rel) = get_mounted(path);
    let mut cur = de.node().clone();
    let parts: Vec<String> = rel.iter().cloned().collect();

    for (i, name) in parts.iter().enumerate() {
        cur = cur.lookup(name.as_str())?;
        // Follow symlink chains at this component.
        let mut sym_depth = 0usize;
        loop {
            if sym_depth + depth >= 8 {
                return Err(Errno::ELOOP);
            }
            let mut stat = Stat::default();
            if cur.stat(&mut stat).is_err() || FileType::from(stat.mode) != FileType::Link {
                break;
            }
            let Ok(target) = cur.resolve_link() else { break };
            // Build the remaining path AFTER this symlink component.
            // Use relative string (no leading /) so PathBuf::join appends
            // rather than resets.
            let remaining_str = parts[i + 1..].join("/");
            let resolved = if target.starts_with('/') {
                let abs = PathBuf::from(target);
                if !remaining_str.is_empty() {
                    walk(&abs.join(&remaining_str), depth + sym_depth + 1)?
                } else {
                    walk(&abs, depth + sym_depth + 1)?
                }
            } else {
                let parent = {
                    let mut p = PathBuf::empty();
                    for part in parts[..i].iter() {
                        p = p.join(part);
                    }
                    p
                };
                let rel_target = parent.join(&target);
                if !remaining_str.is_empty() {
                    walk(&rel_target.join(&remaining_str), depth + sym_depth + 1)?
                } else {
                    walk(&rel_target, depth + sym_depth + 1)?
                }
            };
            return Ok(resolved);
        }
    }
    Ok(cur)
}

impl File {
    fn from_resolved(
        inner: Arc<dyn INodeInterface>,
        path_buf: PathBuf,
        flags: OpenFlags,
    ) -> VfsResult<Self> {
        let file = Self {
            inner,
            path_buf,
            offset: Arc::new(Mutex::new(0)),
            flags: Mutex::new(flags),
        };

        // Linux open(2): a directory opened with a writable access mode
        // (O_WRONLY/O_RDWR) fails EISDIR at open time; read-only directory
        // opens stay allowed (glibc dirent/loader paths open directories
        // with O_RDONLY).  Divergence here surfaced as the LA C15 rustc
        // abort: open("/", O_RDWR) succeeded, then the first write failed
        // late (EPERM) inside `output.write(&bytes).is_ok()`.  Access mode
        // and file type are read exactly once.
        let access_mode = flags.bits() & OpenFlags::ACCMODE.bits();
        let file_type = file.file_type()?;
        if (access_mode == OpenFlags::WRONLY.bits() || access_mode == OpenFlags::RDWR.bits())
            && file_type == FileType::Directory
        {
            return Err(Errno::EISDIR);
        }
        if flags.contains(OpenFlags::TRUNC)
            && (access_mode == OpenFlags::WRONLY.bits() || access_mode == OpenFlags::RDWR.bits())
            && file_type == FileType::File
        {
            file.truncate(0)?;
        }

        Ok(file)
    }

    /// Return the final component type without following any symlink.  The
    /// Candidate 225 rename classifier uses this only to decide whether its
    /// bounded fast path is safe; callers retain normal path behavior.
    pub fn final_component_type_no_follow<T: Into<PathBuf>>(path: T) -> VfsResult<FileType> {
        let path = path.into();
        let (dentry, relative) = get_mounted(&path);
        let mut node = dentry.node();
        let parts: Vec<String> = relative.iter().cloned().collect();

        if let Some((final_name, parents)) = parts.split_last() {
            for name in parents {
                node = node.lookup(name)?;
                let mut stat = Stat::default();
                node.stat(&mut stat)?;
                if FileType::from(stat.mode) == FileType::Link {
                    return Err(Errno::ELOOP);
                }
            }
            node = node.lookup(final_name)?;
        }

        let mut stat = Stat::default();
        node.stat(&mut stat)?;
        Ok(FileType::from(stat.mode))
    }

    pub fn open<T: Into<PathBuf>>(path: T, flags: OpenFlags) -> VfsResult<File> {
        // O_TMPFILE includes O_DIRECTORY in the Linux ABI.  Treating an
        // unsupported O_TMPFILE request as an ordinary directory open hands
        // callers a directory fd where they expect an unnamed regular file.
        // Return EOPNOTSUPP so libc can use its create-and-unlink fallback.
        if flags.contains(OpenFlags::TMPFILE) {
            return Err(Errno::EOPNOTSUPP);
        }
        let path_buf = path.into();
        let (de, rel_path) = get_mounted(&path_buf);
        let mut file = de.node().clone();

        if rel_path.levels() > 0 {
            // Walk intermediate components (all except the last), following symlinks.
            let parts: Vec<String> = rel_path.iter().cloned().collect();
            let last = parts.len() - 1;
            for (i, name) in parts[..last].iter().enumerate() {
                file = file.lookup(name.as_str())?;
                // Follow symlink chains at this intermediate component.
                let mut depth = 0usize;
                loop {
                    if depth >= 8 {
                        return Err(Errno::ELOOP);
                    }
                    let mut stat = Stat::default();
                    if file.stat(&mut stat).is_err()
                        || FileType::from(stat.mode) != FileType::Link
                    {
                        break;
                    }
                    let Ok(target) = file.resolve_link() else { break };
                    // Reconstruct remaining path after this symlink component.
                    // Use relative string (no leading /) so join appends, not resets.
                    let remaining_str = parts[i + 1..].join("/");
                    // Resolve symlink target from the symlink's parent directory.
                    let parent = {
                        let mut p = PathBuf::empty();
                        for part in parts[..i].iter() {
                            p = p.join(part);
                        }
                        p
                    };
                    let target_path = if target.starts_with('/') {
                        PathBuf::from(target)
                    } else {
                        parent.join(&target)
                    };
                    let resolved = if !remaining_str.is_empty() {
                        walk(&target_path.join(&remaining_str), 0)?
                    } else {
                        walk(&target_path, 0)?
                    };
                    return Self::from_resolved(resolved, path_buf, flags);
                }
            }

            // Handle final component: create if O_CREAT, then look up.
            if flags.contains(OpenFlags::CREAT) {
                let filename = rel_path.filename();
                match file.lookup(&filename) {
                    Ok(_) if flags.contains(OpenFlags::EXCL) => return Err(Errno::EEXIST),
                    Ok(_) => {}
                    Err(Errno::ENOENT) => file.create(
                        &filename,
                        if flags.contains(OpenFlags::DIRECTORY) {
                            FileType::Directory
                        } else {
                            FileType::File
                        },
                    )?,
                    Err(err) => return Err(err),
                }
            }
            file = file.lookup(&rel_path.filename())?;
            // Respect O_NOFOLLOW: if the final component is a symlink and
            // O_NOFOLLOW is set, return ELOOP (matching Linux semantics).
            if flags.contains(OpenFlags::NOFOLLOW) {
                let mut stat = Stat::default();
                if file.stat(&mut stat).is_ok() && FileType::from(stat.mode) == FileType::Link {
                    return Err(Errno::ELOOP);
                }
            }
        }

        Self::from_resolved(file, path_buf, flags)
    }

    pub fn new_dev(inner: Arc<dyn INodeInterface>) -> Arc<Self> {
        Arc::new(Self {
            inner,
            offset: Arc::new(Mutex::new(0)),
            path_buf: PathBuf::empty(),
            flags: Mutex::new(OpenFlags::RDWR),
        })
    }

    /// 打开真正的文件，如果 path 是 link 文件，会打开真正的文件
    pub fn open_link<T: Into<PathBuf>>(path: T, flags: OpenFlags) -> Result<File, Errno> {
        let path = path.into();
        let resolved = walk(&path, 0)?;
        Self::from_resolved(resolved, path, flags)
    }

    pub fn remove_self(&self) -> VfsResult<()> {
        let dir = Self::open(self.path_buf.dir(), OpenFlags::DIRECTORY)?;
        dir.remove(&self.path_buf.filename())
    }

    pub fn rmdir_self(&self) -> VfsResult<()> {
        let dir = Self::open(self.path_buf.dir(), OpenFlags::DIRECTORY)?;
        dir.rmdir(&self.path_buf.filename())
    }

    pub fn get_bare_file(&self) -> Arc<dyn INodeInterface> {
        self.inner.clone()
    }

    #[inline(always)]
    fn check_writeable(&self) -> Result<(), Errno> {
        let flags = self.flags.lock();
        if flags.contains(OpenFlags::RDWR) | flags.contains(OpenFlags::WRONLY) {
            Ok(())
        } else {
            Err(Errno::EPERM)
        }
    }

    #[inline]
    pub fn path(&self) -> String {
        self.path_buf.path()
    }

    pub fn path_buf(&self) -> PathBuf {
        self.path_buf.clone()
    }

    pub fn file_size(&self) -> VfsResult<usize> {
        let mut stat = Stat::default();
        self.inner.stat(&mut stat)?;
        Ok(stat.size as _)
    }

    pub fn file_type(&self) -> VfsResult<FileType> {
        let mut stat = Stat::default();
        self.inner.stat(&mut stat)?;
        Ok(stat.mode.into())
    }

    pub fn getdents(&self, buffer: &mut [u8]) -> Result<usize, Errno> {
        let start_offset = *self.offset.lock();
        let mut next_offset = start_offset;
        let mut written = 0;
        for (i, x) in self.read_dir()?.iter().enumerate().skip(start_offset) {
            let filename = &x.filename;
            let file_bytes = filename.as_bytes();
            let unaligned_len = DIRENT64_NAME_OFFSET
                .checked_add(file_bytes.len())
                .and_then(|len| len.checked_add(1))
                .ok_or(Errno::EINVAL)?;
            let current_len = unaligned_len
                .checked_add(DIRENT64_ALIGNMENT - 1)
                .map(|len| len & !(DIRENT64_ALIGNMENT - 1))
                .ok_or(Errno::EINVAL)?;

            if current_len > u16::MAX as usize {
                return Err(Errno::EINVAL);
            }
            if buffer.len() - written < current_len {
                if written == 0 {
                    return Err(Errno::EINVAL);
                }
                break;
            }

            let record = &mut buffer[written..written + current_len];
            record.fill(0);
            // Some libc versions, including the image's glibc 2.35, treat a
            // zero inode as an unused/deleted directory entry.  Emit a
            // non-zero per-directory cookie until DirEntry exposes real inode
            // numbers from each backing filesystem.
            record[0..8].copy_from_slice(&((i + 1) as u64).to_ne_bytes());
            record[8..16].copy_from_slice(&((i + 1) as i64).to_ne_bytes());
            record[16..18].copy_from_slice(&(current_len as u16).to_ne_bytes());
            record[18] = dirent64_type(x.file_type);
            record[DIRENT64_NAME_OFFSET..DIRENT64_NAME_OFFSET + file_bytes.len()]
                .copy_from_slice(file_bytes);

            written += current_len;
            next_offset = i + 1;
        }
        *self.offset.lock() = next_offset;
        Ok(written)
    }
}

impl File {
    pub fn mkdir(&self, name: &str) -> Result<(), Errno> {
        self.inner.mkdir(name)
    }

    pub fn rmdir(&self, name: &str) -> Result<(), Errno> {
        self.inner.rmdir(name)
    }

    pub fn create(&self, name: &str, ty: FileType) -> Result<(), Errno> {
        self.inner.create(name, ty)
    }

    pub fn remove(&self, name: &str) -> Result<(), Errno> {
        self.inner.remove(name)
    }

    pub fn moveto(&self, _path: &str) -> Result<Self, Errno> {
        todo!("Move the file? to other location")
    }

    pub fn read_dir(&self) -> Result<Vec<DirEntry>, Errno> {
        self.inner.read_dir()
    }

    pub fn lookup(&self, name: &str) -> Result<Arc<dyn INodeInterface>, Errno> {
        self.inner.lookup(name)
    }

    pub fn ioctl(&self, command: usize, arg: usize) -> Result<usize, Errno> {
        self.inner.ioctl(command, arg)
    }

    pub fn truncate(&self, size: usize) -> Result<(), Errno> {
        self.inner.truncate(size)
    }

    pub fn chmod(&self, mode: StatMode) -> Result<(), Errno> {
        self.inner.chmod(mode)
    }

    pub fn chown(&self, uid: u32, gid: u32) -> Result<(), Errno> {
        self.inner.chown(uid, gid)
    }

    pub fn flush(&self) -> Result<(), Errno> {
        self.inner.flush()
    }

    pub fn resolve_link(&self) -> Result<String, Errno> {
        self.inner.resolve_link()
    }

    pub fn link(&self, name: &str, src: Arc<dyn INodeInterface>) -> Result<(), Errno> {
        self.inner.link(name, src)
    }

    pub fn unlink(&self, name: &str) -> Result<(), Errno> {
        self.inner.unlink(name)
    }

    pub fn stat(&self, stat: &mut Stat) -> Result<(), Errno> {
        self.inner.stat(stat)?;
        stat.dev = 0;
        Ok(())
    }

    #[inline]
    pub fn symlink(&self, name: &str, target: &str) -> Result<(), Errno> {
        self.inner.symlink(name, target)
    }

    pub fn mount(&self, path: &str) -> Result<(), Errno> {
        self.inner.mount(path)
    }

    pub fn umount(&self) -> Result<(), Errno> {
        self.inner.umount()
    }

    pub fn statfs(&self, statfs: &mut StatFS) -> Result<(), Errno> {
        self.inner.statfs(statfs)
    }

    pub fn utimes(&self, times: &mut [TimeSpec]) -> Result<(), Errno> {
        self.inner.utimes(times)
    }

    pub fn poll(&self, events: PollEvent) -> Result<PollEvent, Errno> {
        match self.inner.poll(events.clone()) {
            Ok(revents) => Ok(revents),
            Err(Errno::EPERM)
                if matches!(self.file_type(), Ok(FileType::File | FileType::Directory)) =>
            {
                Ok(events)
            }
            Err(err) => Err(err),
        }
    }
}

impl File {
    pub fn readat(&self, offset: usize, buffer: &mut [u8]) -> Result<usize, Errno> {
        self.inner.readat(offset, buffer)
    }

    pub fn writeat(&self, offset: usize, buffer: &[u8]) -> Result<usize, Errno> {
        self.check_writeable()?;
        if buffer.is_empty() {
            return Ok(0);
        }
        self.inner.writeat(offset, buffer)
    }

    pub fn read(&self, buffer: &mut [u8]) -> Result<usize, Errno> {
        let offset = *self.offset.lock();
        self.inner
            .readat(offset, buffer)
            .inspect(|x| *self.offset.lock() += x)
    }

    /// POSIX O_APPEND: every write lands at the current end of the file,
    /// never at the stored offset (which a fresh open initialises to 0 —
    /// without this, `open(O_APPEND); write()` overwrites the file head).
    /// Regular files only. The caller must hold the shared offset lock so
    /// concurrent appenders serialize on the file size.
    fn append_offset(&self, stored: usize) -> Result<usize, Errno> {
        if self.flags.lock().contains(OpenFlags::APPEND)
            && self.file_type()? == FileType::File
        {
            let mut stat = Stat::default();
            self.inner.stat(&mut stat)?;
            Ok(stat.size as usize)
        } else {
            Ok(stored)
        }
    }

    pub fn write(&self, buffer: &[u8]) -> Result<usize, Errno> {
        self.check_writeable()?;
        if buffer.is_empty() {
            return Ok(0);
        }
        let mut offset = self.offset.lock();
        let at = self.append_offset(*offset)?;
        let written = self.inner.writeat(at, buffer)?;
        *offset = at + written;
        Ok(written)
    }

    pub async fn async_read(&self, buffer: &mut [u8]) -> Result<usize, Errno> {
        let offset = *self.offset.lock();
        if self.flags.lock().contains(OpenFlags::NONBLOCK) {
            self.inner.readat(offset, buffer)
        } else {
            WaitBlockingRead(self.inner.clone(), buffer, offset).await
        }
        .inspect(|x| *self.offset.lock() += x)
    }

    pub async fn async_write(&self, buffer: &[u8]) -> Result<usize, Errno> {
        self.check_writeable()?;
        if buffer.is_empty() {
            return Ok(0);
        }
        // Regular-file writes are immediately ready.  Keep the shared open-file
        // offset locked through write completion so cloned descriptors cannot
        // select and advance the same offset concurrently.  A stat-less
        // descriptor (socketpair/eventfd/epoll — vfscore's default stat is
        // EPERM) must NOT fail the write with that stat error: it is not a
        // regular file, so fall through to the writeat path (SocketPair and
        // EventFd implement writeat; Linux never returns EPERM for them).
        if self.file_type().map_or(false, |t| t == FileType::File) {
            let mut offset = self.offset.lock();
            let at = self.append_offset(*offset)?;
            let written = self.inner.writeat(at, buffer)?;
            *offset = at + written;
            return Ok(written);
        }
        let offset = *self.offset.lock();
        if self.flags.lock().contains(OpenFlags::NONBLOCK) {
            self.inner.writeat(offset, buffer)
        } else {
            WaitBlockingWrite(self.inner.clone(), buffer, offset).await
        }
        .inspect(|x| *self.offset.lock() += x)
    }

    pub fn seek(&self, seek_from: SeekFrom) -> Result<usize, Errno> {
        let offset = *self.offset.lock();
        let mut stat = Stat::default();
        self.inner.stat(&mut stat)?;
        let mut new_off = match seek_from {
            SeekFrom::SET(off) => off as isize,
            SeekFrom::CURRENT(off) => offset as isize + off,
            SeekFrom::END(off) => stat.size as isize + off,
        };
        // POSIX: a negative resulting offset is EINVAL (a seek past the
        // start of the file is not valid); past-EOF offsets are legal.
        if new_off < 0 {
            return Err(Errno::EINVAL);
        }
        *self.offset.lock() = new_off as _;
        Ok(new_off as _)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use core::sync::atomic::{AtomicUsize, Ordering};

    struct MockRegularInode {
        size: Mutex<usize>,
        truncate_error: Option<Errno>,
        truncate_calls: AtomicUsize,
    }

    impl MockRegularInode {
        fn new(size: usize, truncate_error: Option<Errno>) -> Self {
            Self {
                size: Mutex::new(size),
                truncate_error,
                truncate_calls: AtomicUsize::new(0),
            }
        }

        fn size(&self) -> usize {
            *self.size.lock()
        }
    }

    impl INodeInterface for MockRegularInode {
        fn truncate(&self, size: usize) -> VfsResult<()> {
            self.truncate_calls.fetch_add(1, Ordering::SeqCst);
            if let Some(err) = self.truncate_error {
                return Err(err);
            }
            *self.size.lock() = size;
            Ok(())
        }

        fn stat(&self, stat: &mut Stat) -> VfsResult<()> {
            stat.mode = StatMode::FILE;
            stat.size = self.size() as _;
            Ok(())
        }
    }

    struct MockDirectoryInode;

    impl INodeInterface for MockDirectoryInode {
        fn stat(&self, stat: &mut Stat) -> VfsResult<()> {
            stat.mode = StatMode::DIR;
            Ok(())
        }
    }

    fn finalize(mock: Arc<MockRegularInode>, flags: OpenFlags) -> VfsResult<File> {
        File::from_resolved(mock, PathBuf::from("/candidate-224"), flags)
    }

    fn finalize_dir(flags: OpenFlags) -> VfsResult<File> {
        File::from_resolved(
            Arc::new(MockDirectoryInode),
            PathBuf::from("/candidate-224"),
            flags,
        )
    }

    #[test]
    fn directory_rdonly_open_succeeds() {
        finalize_dir(OpenFlags::RDONLY).unwrap();
    }

    #[test]
    fn directory_wronly_open_returns_eisdir() {
        match finalize_dir(OpenFlags::WRONLY) {
            Err(err) => assert_eq!(err, Errno::EISDIR),
            Ok(_) => panic!("writable directory open unexpectedly produced a File"),
        }
    }

    #[test]
    fn directory_rdwr_open_returns_eisdir() {
        match finalize_dir(OpenFlags::RDWR) {
            Err(err) => assert_eq!(err, Errno::EISDIR),
            Ok(_) => panic!("writable directory open unexpectedly produced a File"),
        }
    }

    #[test]
    fn wronly_trunc_empties_existing_regular_file() {
        let mock = Arc::new(MockRegularInode::new(4096, None));

        finalize(mock.clone(), OpenFlags::WRONLY | OpenFlags::TRUNC).unwrap();

        assert_eq!(mock.size(), 0);
        assert_eq!(mock.truncate_calls.load(Ordering::SeqCst), 1);
    }

    #[test]
    fn rdwr_creat_trunc_empties_regular_file() {
        let mock = Arc::new(MockRegularInode::new(4096, None));

        finalize(
            mock.clone(),
            OpenFlags::RDWR | OpenFlags::CREAT | OpenFlags::TRUNC,
        )
        .unwrap();

        assert_eq!(mock.size(), 0);
        assert_eq!(mock.truncate_calls.load(Ordering::SeqCst), 1);
    }

    #[test]
    fn regular_file_without_trunc_keeps_size() {
        let mock = Arc::new(MockRegularInode::new(4096, None));

        finalize(mock.clone(), OpenFlags::WRONLY).unwrap();

        assert_eq!(mock.size(), 4096);
        assert_eq!(mock.truncate_calls.load(Ordering::SeqCst), 0);
    }

    #[test]
    fn rdonly_trunc_does_not_truncate() {
        let mock = Arc::new(MockRegularInode::new(4096, None));

        finalize(mock.clone(), OpenFlags::RDONLY | OpenFlags::TRUNC).unwrap();

        assert_eq!(mock.size(), 4096);
        assert_eq!(mock.truncate_calls.load(Ordering::SeqCst), 0);
    }

    #[test]
    fn truncate_error_aborts_open_without_being_swallowed() {
        let mock = Arc::new(MockRegularInode::new(4096, Some(Errno::EIO)));

        match finalize(mock.clone(), OpenFlags::WRONLY | OpenFlags::TRUNC) {
            Err(err) => assert_eq!(err, Errno::EIO),
            Ok(_) => panic!("truncate failure unexpectedly produced a File"),
        }
        assert_eq!(mock.size(), 4096);
        assert_eq!(mock.truncate_calls.load(Ordering::SeqCst), 1);
    }
}

use alloc::{sync::Arc, vec::Vec};
use core::ops::{Deref, DerefMut};
use fs::file::File;
use libc_types::fcntl::OpenFlags;

const FILE_MAX: usize = 255;
const RLIMIT_FSIZE: usize = 1;
const RLIMIT_NOFILE: usize = 7;
const FD_NONE: Option<Arc<File>> = Option::None;

#[derive(Clone)]
pub struct FileTable {
    inner: Vec<Option<Arc<File>>>,
    limit: usize,
}

impl FileTable {
    pub fn new() -> Self {
        let mut file_table: Vec<Option<Arc<File>>> = vec![FD_NONE; FILE_MAX];
        file_table[..3].fill(Some(
            File::open("/dev/ttyv0", OpenFlags::RDWR)
                .map(Arc::new)
                .expect("can't read tty file"),
        ));
        Self {
            inner: file_table,
            limit: FILE_MAX,
        }
    }
}

impl Deref for FileTable {
    type Target = Vec<Option<Arc<File>>>;

    fn deref(&self) -> &Self::Target {
        &self.inner
    }
}

impl DerefMut for FileTable {
    fn deref_mut(&mut self) -> &mut Self::Target {
        &mut self.inner
    }
}

pub fn rlimits_new() -> Vec<usize> {
    // Linux resource indices: 0=CPU, 1=FSIZE, 2=DATA, 3=STACK, 4=CORE,
    // 5=RSS, 6=NPROC, 7=NOFILE, 8=MEMLOCK, 9=AS, 10=LOCKS, ...
    const RLIM_NLIMITS: usize = 16;
    let mut rlimits = vec![usize::MAX; RLIM_NLIMITS]; // default: RLIM_INFINITY
    // RLIMIT_STACK — 8 MiB default stack
    rlimits[3] = 8 * 1024 * 1024;
    // RLIMIT_NOFILE — file descriptor limit
    rlimits[7] = FILE_MAX;
    rlimits
}

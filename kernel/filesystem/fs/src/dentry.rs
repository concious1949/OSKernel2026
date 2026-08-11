use alloc::{sync::Arc, vec::Vec};
use libc_types::fcntl::OpenFlags;
use sync::Mutex;
use vfscore::{FileSystem, FileType, INodeInterface, VfsResult};

use crate::{file::File, pathbuf::PathBuf};

pub static MOUNTED_FS: Mutex<Vec<(PathBuf, DEntryNode)>> = Mutex::new(Vec::new());
static READONLY_MOUNTS: Mutex<Vec<PathBuf>> = Mutex::new(Vec::new());

#[derive(Clone)]
pub struct DEntryNode {
    pub fs: Arc<dyn FileSystem>,
    node: Arc<dyn INodeInterface>,
}

pub enum AtomicRenameOutcome {
    NotApplicable,
    Delegated(VfsResult<()>),
}

impl DEntryNode {
    #[inline]
    pub fn node(&self) -> Arc<dyn INodeInterface> {
        self.node.clone()
    }
}

/// 获取挂载的文件系统和挂载后的路径
///
/// # Arguments
///
/// - `path`  需要搜索的路径
///
/// # Returns
///
/// - [DEntryNode] `path` 对应挂载的文件系统
/// - [PathBuf]    `path` 减去挂载路径后的路径
///
pub fn get_mounted(path: &PathBuf) -> (DEntryNode, PathBuf) {
    let mounted = MOUNTED_FS.lock();
    get_mounted_in(&mounted, path)
}

fn get_mounted_in(mounted: &[(PathBuf, DEntryNode)], path: &PathBuf) -> (DEntryNode, PathBuf) {
    let finded = mounted
        .iter()
        .rev()
        .find(|x| path.starts_with(&x.0))
        .unwrap();
    (finded.1.clone(), path.trim_start(&finded.0))
}

pub fn try_atomic_rename(
    source_path: &PathBuf,
    source_type: FileType,
    target_path: &PathBuf,
    target_absent: bool,
    flags: usize,
) -> AtomicRenameOutcome {
    let mounted = MOUNTED_FS.lock();
    try_atomic_rename_in_mounts(
        &mounted,
        source_path,
        source_type,
        target_path,
        target_absent,
        flags,
    )
}

fn try_atomic_rename_in_mounts(
    mounted: &[(PathBuf, DEntryNode)],
    source_path: &PathBuf,
    source_type: FileType,
    target_path: &PathBuf,
    target_absent: bool,
    flags: usize,
) -> AtomicRenameOutcome {
    if flags != 0
        || source_path == target_path
        || source_type != FileType::File
        || !target_absent
    {
        return AtomicRenameOutcome::NotApplicable;
    }

    let (source_mount, source_relative) = get_mounted_in(mounted, source_path);
    let (target_mount, target_relative) = get_mounted_in(mounted, target_path);
    if !Arc::ptr_eq(&source_mount.fs, &target_mount.fs)
        || !source_mount.fs.supports_atomic_rename()
    {
        return AtomicRenameOutcome::NotApplicable;
    }

    AtomicRenameOutcome::Delegated(
        source_mount
            .fs
            .atomic_rename(&source_relative.path(), &target_relative.path()),
    )
}

/// 挂载文件系统
///
/// # Arguments
///
/// - `fs`   需要挂载的文件系统
/// - `path` 文件系统挂载的路径
pub fn mount_fs(fs: Arc<dyn FileSystem>, path: &str) {
    if path != "/" {
        // 在挂载之前创建对应的文件夹
        let _ = File::open(path, OpenFlags::DIRECTORY | OpenFlags::CREAT);
    }
    let path = PathBuf::from(path);
    info!("SYSTEM FS mount {} @ {}", fs.name(), path);
    let node = fs.root_dir();
    let mut mounted = MOUNTED_FS.lock();
    mounted.retain(|x| x.0 != path);
    mounted.push((path, DEntryNode { fs, node }));
}

pub fn set_mount_readonly(path: &str, readonly: bool) {
    let path = PathBuf::from(path);
    let mut mounts = READONLY_MOUNTS.lock();
    mounts.retain(|mounted| *mounted != path);
    if readonly {
        mounts.push(path);
    }
}

pub fn is_readonly_path(path: &PathBuf) -> bool {
    READONLY_MOUNTS
        .lock()
        .iter()
        .rev()
        .any(|mounted| path.starts_with(mounted))
}

/// 取消挂载文件系统
///
/// # Arguments
///
/// - `path` 需要取消挂载的路径
pub fn umount(path: PathBuf) -> VfsResult<()> {
    MOUNTED_FS.lock().retain(|x| x.0 != path);
    READONLY_MOUNTS.lock().retain(|x| *x != path);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use alloc::string::String;
    use core::sync::atomic::{AtomicUsize, Ordering};

    struct MockNode;

    impl INodeInterface for MockNode {}

    struct MockFileSystem {
        root: Arc<dyn INodeInterface>,
        supports_rename: bool,
        rename_error: Option<syscalls::Errno>,
        rename_calls: AtomicUsize,
        paths: Mutex<Option<(String, String)>>,
    }

    impl MockFileSystem {
        fn new(supports_rename: bool, rename_error: Option<syscalls::Errno>) -> Self {
            Self {
                root: Arc::new(MockNode),
                supports_rename,
                rename_error,
                rename_calls: AtomicUsize::new(0),
                paths: Mutex::new(None),
            }
        }

        fn calls(&self) -> usize {
            self.rename_calls.load(Ordering::SeqCst)
        }
    }

    impl FileSystem for MockFileSystem {
        fn root_dir(&self) -> Arc<dyn INodeInterface> {
            self.root.clone()
        }

        fn name(&self) -> &str {
            // Both different-mount fixtures deliberately report the same name.
            "ext4"
        }

        fn supports_atomic_rename(&self) -> bool {
            self.supports_rename
        }

        fn atomic_rename(&self, source: &str, target: &str) -> VfsResult<()> {
            self.rename_calls.fetch_add(1, Ordering::SeqCst);
            *self.paths.lock() = Some((String::from(source), String::from(target)));
            if let Some(err) = self.rename_error {
                return Err(err);
            }
            Ok(())
        }
    }

    fn mount(path: &str, fs: Arc<MockFileSystem>) -> (PathBuf, DEntryNode) {
        let node = fs.root_dir();
        (PathBuf::from(path), DEntryNode { fs, node })
    }

    fn try_rename(
        mounted: &[(PathBuf, DEntryNode)],
        source: &str,
        source_type: FileType,
        target: &str,
        target_absent: bool,
        flags: usize,
    ) -> AtomicRenameOutcome {
        try_atomic_rename_in_mounts(
            mounted,
            &PathBuf::from(source),
            source_type,
            &PathBuf::from(target),
            target_absent,
            flags,
        )
    }

    fn assert_not_applicable(outcome: AtomicRenameOutcome) {
        match outcome {
            AtomicRenameOutcome::NotApplicable => {}
            AtomicRenameOutcome::Delegated(_) => panic!("unexpected atomic rename delegation"),
        }
    }

    #[test]
    fn candidate_225_delegates_once_with_mount_relative_paths() {
        let backend = Arc::new(MockFileSystem::new(true, None));
        let mounted = alloc::vec![mount("/work", backend.clone())];

        match try_rename(
            &mounted,
            "/work/build/.tmp-artifact",
            FileType::File,
            "/work/build/artifact.rmeta",
            true,
            0,
        ) {
            AtomicRenameOutcome::Delegated(Ok(())) => {}
            AtomicRenameOutcome::Delegated(Err(err)) => {
                panic!("atomic rename unexpectedly failed with {err:?}")
            }
            AtomicRenameOutcome::NotApplicable => panic!("atomic rename was not delegated"),
        }

        assert_eq!(backend.calls(), 1);
        assert_eq!(
            *backend.paths.lock(),
            Some((
                String::from("/build/.tmp-artifact"),
                String::from("/build/artifact.rmeta"),
            ))
        );
    }

    #[test]
    fn candidate_225_propagates_backend_error_without_fallback() {
        let backend = Arc::new(MockFileSystem::new(true, Some(syscalls::Errno::EIO)));
        let mounted = alloc::vec![mount("/work", backend.clone())];

        match try_rename(
            &mounted,
            "/work/build/.tmp-artifact",
            FileType::File,
            "/work/build/artifact.rmeta",
            true,
            0,
        ) {
            AtomicRenameOutcome::Delegated(Err(err)) => assert_eq!(err, syscalls::Errno::EIO),
            AtomicRenameOutcome::Delegated(Ok(())) => {
                panic!("backend error unexpectedly became success")
            }
            AtomicRenameOutcome::NotApplicable => {
                panic!("backend error escaped into the fallback path")
            }
        }

        assert_eq!(backend.calls(), 1);
    }

    #[test]
    fn candidate_225_rejects_every_out_of_scope_case() {
        let backend = Arc::new(MockFileSystem::new(true, None));
        let different_backend = Arc::new(MockFileSystem::new(true, None));
        let unsupported_backend = Arc::new(MockFileSystem::new(false, None));

        let same_mount = alloc::vec![mount("/work", backend.clone())];
        assert_not_applicable(try_rename(
            &same_mount,
            "/work/source",
            FileType::Link,
            "/work/target",
            true,
            0,
        ));
        assert_not_applicable(try_rename(
            &same_mount,
            "/work/source",
            FileType::Directory,
            "/work/target",
            true,
            0,
        ));
        assert_not_applicable(try_rename(
            &same_mount,
            "/work/source",
            FileType::File,
            "/work/target",
            false,
            0,
        ));
        assert_not_applicable(try_rename(
            &same_mount,
            "/work/source",
            FileType::File,
            "/work/target",
            true,
            1,
        ));
        assert_not_applicable(try_rename(
            &same_mount,
            "/work/source",
            FileType::File,
            "/work/source",
            true,
            0,
        ));
        assert_eq!(backend.calls(), 0);

        let different_mounts = alloc::vec![
            mount("/source", backend.clone()),
            mount("/target", different_backend.clone()),
        ];
        assert_not_applicable(try_rename(
            &different_mounts,
            "/source/file",
            FileType::File,
            "/target/file",
            true,
            0,
        ));
        // Both fixtures name themselves ext4; only Arc identity may authorize it.
        assert_eq!(backend.calls(), 0);
        assert_eq!(different_backend.calls(), 0);

        let unsupported_mount = alloc::vec![mount("/unsupported", unsupported_backend.clone())];
        assert_not_applicable(try_rename(
            &unsupported_mount,
            "/unsupported/source",
            FileType::File,
            "/unsupported/target",
            true,
            0,
        ));
        assert_eq!(unsupported_backend.calls(), 0);
    }
}

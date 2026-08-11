# fs（文件系统聚合层）

文件系统聚合层/最高层逻辑：挂载表（mount table）、路径解析与 symlink 跟随、
`File` 文件句柄（offset/flags/getdents/append 语义）、pipe 实现，以及根文件系统
选择与 `/dev`、`/tmp`、`/proc` 等运行时挂载编排。所有 syscall 文件操作最终汇聚
于此。源码在 [kernel/filesystem/fs](../../../../kernel/filesystem/fs/)。

## 职责与边界

- 不实现具体磁盘格式（委托 ext4fs/ramfs 等后端），只做聚合、挂载与 POSIX
  文件语义。
- 提供内核文件对象 `File` 与 pipe；syscall 的 fd 层调用本包完成实际 I/O。
- 根文件系统选择与运行时挂载编排在此包（`init()`/`refresh_runtime_mounts()`）。

## 源码布局与入口

- [lib.rs](../../../../kernel/filesystem/fs/src/lib.rs)：`pub mod dentry; pub mod
  file; pub mod pathbuf; pub mod pipe;`，`#[cfg(root_fs="fat32")] mod fatfs_shim;`，
  re-export `vfscore::{FileType, INodeInterface, SeekFrom}`。函数：`init()`（按 cfg
  挂载根 FS 到 `/`）、`refresh_runtime_mounts()`（挂 `/dev`、`/tmp`、`/dev/shm`、
  `/home`、`/var`、`/proc`）、`build_devfs()`（构造 DevDir 并 add `vda`/`vda1`/
  `vda2` 的 `devfs::Sdx` 节点）、`mount_ext4`/`umount_ext4`/
  `mount_test_scratch`/`umount_test_scratch`（仅 `root_fs="ext4"` cfg）、
  `WaitBlockingRead`/`WaitBlockingWrite`（把 EWOULDBLOCK 转成 Future::Pending）。
- [file.rs](../../../../kernel/filesystem/fs/src/file.rs)：`File { inner:
  Arc<dyn INodeInterface>, path_buf, offset: Arc<Mutex<usize>>, flags:
  Mutex<OpenFlags> }`；`File::open`/`open_link`/`new_dev`/
  `final_component_type_no_follow`、`walk`（symlink 跟随，深度上限 8 → ELOOP）、
  `getdents`（手工排版 dirent64）、`read/write/readat/writeat/seek`、
  `async_read/async_write`、`append_offset`（O_APPEND）、`mount/umount/statfs/
  ioctl/poll` 等薄包装。
- [dentry.rs](../../../../kernel/filesystem/fs/src/dentry.rs)：`MOUNTED_FS:
  Mutex<Vec<(PathBuf, DEntryNode)>>`、`READONLY_MOUNTS`、`DEntryNode { fs, node }`、
  `get_mounted`（逆序最长前缀匹配）、`mount_fs`、`umount`、
  `try_atomic_rename`→`AtomicRenameOutcome`（Candidate 225）、
  `set_mount_readonly`/`is_readonly_path`。
- [pathbuf.rs](../../../../kernel/filesystem/fs/src/pathbuf.rs)：`PathBuf(Vec<String>)`，
  `join`（处理 `.`/`..`/绝对路径重置）、`starts_with`/`trim_start`/`filename`/
  `dir`/`levels`。
- [pipe.rs](../../../../kernel/filesystem/fs/src/pipe.rs)：`PipeState { queue:
  VecDeque<u8>, capacity }`、`PipeSender`、`PipeReceiver`（持 `Weak<PipeSender>` 判
  EOF）、`create_pipe()`、`PIPE_DEFAULT_CAPACITY=0x50000`、`PIPE_MIN_CAPACITY=4096`。
- [fatfs_shim.rs](../../../../kernel/filesystem/fs/src/fatfs_shim.rs)（仅 fat32 cfg，
  默认不编译）：`Fat32FileSystem` 包装 `rust-fatfs`；注意其 import 了 vfscore 已
  不存在的 `Metadata`/`VfsError`，属过期代码。
- [build.rs](../../../../kernel/filesystem/fs/build.rs)：声明 cfg `root_fs`
  （`fat32`/`ext4`/`ext4_rs`）。

## 依赖与调用关系

- 第一方：devfs/procfs/ramfs/vfscore（workspace）；ext4fs 与 ext4rsfs 通过
  `[target.'cfg(root_fs = ...)'.dependencies]` 条件引入（ext4fs 在
  `root_fs="ext4"`，ext4rsfs 在 `root_fs="ext4_rs"`）；syscalls/devices/sync/
  libc-types。第三方：`bitflags`、`fatfs`（git）。
- 调用方：`kernel/src/main.rs:360 fs::init()`；`kernel/src/tasks/initproc.rs`
  （`refresh_runtime_mounts()`，prepare_ltp_rootfs 前）；syscall 层
  `kernel/src/syscall/fd.rs`（`File::open/read/write`、`create_pipe`、
  `try_atomic_rename`、`set_mount_readonly`、`umount`）、`tasks/exec.rs`、
  `syscall/sys.rs`、`socket.rs`。

## 关键数据结构与流程

- `MOUNTED_FS` 挂载表 + `get_mounted` 前缀匹配决定每个路径归属哪个 FS。
- `File` 句柄 offset/flags 与 `append_offset`/`seek` 的 POSIX 语义。
- `walk` 的 symlink 链解析（深度上限 8）。
- pipe 的 EWOULDBLOCK + `WaitBlockingRead/Write` Future 让异步 syscall 层可以
  await。
- 根 FS 选择：`init()` 有块设备时按 cfg 挂 `Ext4FileSystem::new(0)`（ext4 或
  ext4_rs）或 Fat32，无块设备则 `RamFs::new()` 挂 `/`；`refresh_runtime_mounts()`
  再挂 `/dev`（devfs）、`/tmp`、`/dev/shm`、`/home`、`/var`（ramfs）、`/proc`
  （procfs）。`/bin`、`/etc` 明确注释为不挂——官方镜像为 ext4 symlink，遮蔽会
  破坏 ld.so。

## 不变量与并发

- 全局挂载表用 `sync::Mutex`（自旋）。
- `File.offset` 为 `Arc<Mutex<usize>>` 供 clone 共享；`async_write` 对普通文件在
  持有 offset 锁期间完成写入以串行化 clone 描述符；O_APPEND 依赖调用方持 offset
  锁。
- `File` 的 `Clone` 复制 flags、共享 offset。

## 架构和配置差异

- `cfg(root_fs = "fat32"|"ext4"|"ext4_rs")` 由
  [config.mk](../../../../kernel/scripts/config.mk) 的 `ROOT_FS := ext4` 经
  `RUSTFLAGS += --cfg=root_fs="$(ROOT_FS)"` 注入；Makefile 的 mount.img 制作分支
  也随 root_fs 不同（ext4 用 `-O ^metadata_csum_seed`，ext4_rs 用 `-b 4096`），
  见 [build](../tooling/build.md)。

## 修改指南与影响面

- 路径解析/挂载匹配改动影响所有文件操作，必须双架构累计验证。
- 修改 `File` 并发语义（offset 锁）会影响 clone 与 O_APPEND 行为，聚焦
  storage-contract 与并发用例后再扩展。

## 验证入口

- [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)
  （rv|la）：注入 storage-contract-test.c，覆盖 ftruncate 扩展/收缩/稀疏空洞、
  pwrite 越 EOF、lseek 越界、非页对齐 MAP_SHARED msync 语义，全部走
  `fs::file::File` + syscall 层。
- [ramfs-readdir-repro.sh](../../../../harness/final-2026/ramfs-readdir-repro.sh) +
  [run-ramfs-readdir-rv.sh](../../../../harness/final-2026/run-ramfs-readdir-rv.sh)/
  la.sh（/tmp 目录读）；[ext4-lock-reentrancy-repro.sh](../../../../harness/final-2026/ext4-lock-reentrancy-repro.sh)
  （rename/symlink 链路）。
- 内嵌 `#[cfg(test)]` 单测：dentry.rs 的 candidate_225 重命名分类、file.rs 的
  O_TRUNC 语义。

## 已知限制与证据

- Storage contract 与 flush 缺口在 C11 已修复（聚焦范围），Libcore archive
  corruption 归因未完成——证据边界见 [incidents.md](../../incidents.md) 对应条目
  与 [C11 packet](../../../../review_packets/2026-08-10-c11-libcore-integrity/README.md)。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 新增运行时挂载点或改变挂载顺序时，检查 initproc 与
  [boot-trap](../kernel/boot-trap.md) 的启动序列描述。
- fatfs_shim 的过期 import（`Metadata`/`VfsError`）是已知技术债，重构前先确认
  fat32 cfg 是否在 roadmap 上（不在则考虑删除，需用户确认）。

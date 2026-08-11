# vfscore（VFS 接口层）

无 I/O 实现的最小 VFS 接口层（no_std）：定义统一 inode/文件系统抽象与错误类型，
供所有其他文件系统 crate 与内核 syscall 层使用，本身不存储任何文件内容。源码在
[kernel/filesystem/vfscore](../../../../kernel/filesystem/vfscore/)。

## 职责与边界

- 只定义接口契约：`FileSystem`、`INodeInterface`、`BlockDevice` 与配套类型。
- 不含任何具体文件系统实现与 I/O 逻辑；"谁实现谁提供语义"。
- `INodeInterface` 是内核文件操作的统一入口，syscall 层只依赖它。

## 源码布局与入口

单文件 [lib.rs](../../../../kernel/filesystem/vfscore/src/lib.rs)，pub 导出：
`FileType`（File/Directory/Device/Fifo/Socket/Link，含 `From<StatMode>`）、
`SeekFrom`、`DirEntry { filename, len, file_type }`、`VfsResult<T>`；trait
`FileSystem: Send + Sync`（`root_dir()`、`name()`，可选 `supports_atomic_rename()`/
`atomic_rename()`/`flush()`）；trait `BlockDevice: Send + Sync`（`read_block`/
`write_block`/`capacity`，当前无实现者使用）；trait `INodeInterface: DowncastSync +
Send + Sync`（约 25 个方法全部带默认 `Err` 实现：readat/writeat/create/mkdir/
rmdir/remove/read_dir/lookup/ioctl/truncate/chmod/chown/flush/resolve_link/link/
symlink/unlink/stat/mount/umount/statfs/utimes/poll，末尾
`impl_downcast!(sync INodeInterface)`）。

## 依赖与调用关系

- 无路径形式的第一方依赖（libc-types 为 workspace，`syscalls` 为 git 依赖，
  vendored 于 `vendor/syscalls-0.6.18`）；第三方：`bitflags`、`downcast-rs`
  （sync feature）。
- 实现者：ramfs、devfs、procfs、ext4fs、ext4rsfs、`fs/src/fatfs_shim.rs` 的
  `Fat32FileSystem`。
- 主要调用方：`kernel/src/syscall/fd.rs`（`use vfscore::{FileType, INodeInterface,
  VfsResult}`）、`tasks/initproc.rs`、`tasks/exec.rs`、`stallprobe.rs`
  （`downcast_arc::<PipeSender/PipeReceiver>`）、`user/socket_pair.rs`。

## 关键数据结构与流程

- `INodeInterface` 全默认错误实现是"最小契约"式设计：实现者只需覆盖用到的
  方法，未实现的方法返回 `Err`。
- downcast-rs 的 sync downcast 支持使内核能把 `Arc<dyn INodeInterface>` 还原为
  具体类型（如 pipe 两端，见 [fs](fs.md)）。
- `DirEntry` 是 `getdents` 与目录枚举的统一返回类型。

## 不变量与并发

- trait 一律 `Send + Sync`，实现者自行保证内部并发安全。
- 无全局状态、无锁。

## 架构和配置差异

- 无。

## 修改指南与影响面

- 新增接口方法必须提供默认实现（否则破坏全部 6 个实现者）；删除/改名方法需要
  同步 6 个实现者与 syscall 层调用点。
- 修改 `FileType`/`DirEntry` 布局影响用户态 dirent 排版（
  [syscalls](../kernel/syscalls.md) 的 fd 层），需双架构回归。

## 验证入口

- 无直接脚本；`fs`、`devfs` 等 crate 的 `#[cfg(test)]` 单测（如
  [fs/src/dentry.rs](../../../../kernel/filesystem/fs/src/dentry.rs) 的 candidate_225 系列、
  [file.rs](../../../../kernel/filesystem/fs/src/file.rs) 的 truncate 测试）编译此接口；
  运行时语义由 [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)
  等 harness 验证。

## 已知限制与证据

- 不适用：该包无已知故障条目；FS 相关故障类别见
  [incidents.md](../../incidents.md)（Storage contract、Libcore corruption）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 接口变更后 `make kernel-rv kernel-la` 会立即暴露未同步的实现者（编译错误），
  这是最快的完整性检查。
- 更新本页"实现者"清单时同步检查 [modules/index.md](../index.md)。

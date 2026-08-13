# ramfs（内存文件系统）

内存文件系统：提供 `/tmp`、`/dev/shm`、`/home`、`/var` 等挂载点与无块设备时的
根 FS。文件内容用物理页帧（`FrameTracker`）承载，而非连续 Vec。实现
file/dir/symlink/hard-link/FIFO。源码在
[kernel/filesystem/ramfs](../../../../kernel/filesystem/ramfs/)。

## 职责与边界

- 只提供易失内存存储，不落盘、不持久化。
- 页帧来自 [runtime](runtime.md) 的 `frame_alloc`，释放归类
  `FrameReleaseClass::Ramfs`。
- 无块设备时作为根 FS（`fs::init()` 回退路径）。

## 源码布局与入口

单文件 [lib.rs](../../../../kernel/filesystem/ramfs/src/lib.rs)：
- `RamFs { root: Arc<RamDirInner> }`，`impl FileSystem`（name="ramfs"）。
- `RamDirInner { name, children: Mutex<Vec<FileContainer>>, meta:
  Mutex<RamMetadata> }` 与 `RamDir`（mkdir/lookup/create/rmdir/read_dir/remove/
  unlink/stat/chmod/chown/link/symlink）。
- `RamFileInner { name, kind, len: Mutex<usize>, pages: Mutex<Vec<FrameTracker>>,
  times: Mutex<[TimeSpec;3]>, meta }` 与 `RamFile`（readat/writeat/truncate/stat/
  chmod/chown/utimes）：按页读写（`PAGE_SIZE` 来自 polyhal），写时按需
  `frame_alloc().map(|f| f.with_release_class(FrameReleaseClass::Ramfs))`，
  `ENOSPC` 时回滚已分配页。
- `RamLinkInner`/`RamLink`（硬链接转发到 `link_file`）、`RamSymlinkInner`/
  `RamSymlink`（`resolve_link` 返回 target）。
- `FileContainer` 枚举（File/Dir/Link/Symlink）与 `to_inode()`/`filename()`。
- `RamMetadata { mode_bits, uid, gid }`（chown 清除 SET_UID/SET_GID）。

## 依赖与调用关系

- 第一方：vfscore、sync、runtime（`FrameTracker`/`FrameReleaseClass`/`frame_alloc`）、
  polyhal、syscalls、libc-types；第三方：log。
- 调用方：[fs](fs.md) 的 `init()`（无块设备挂 `/`）与
  `refresh_runtime_mounts()`（挂 `/tmp`、`/dev/shm`、`/home`、`/var`）；
  `mount_test_scratch` 在 device_id==`usize::MAX` 时挂 ramfs。

## 关键数据结构与流程

- 目录 = `Mutex<Vec<FileContainer>>` 线性查找；文件 = `Mutex<Vec<FrameTracker>>`
  页列表 + `len`。
- `truncate` 释放多余页并对尾部部分页 `clear_len`；扩展路径与 `writeat` 的
  新分配页调用 `frame.clear()` 清零（C13：`frame_alloc` 复用的帧携带任意旧
  内容，不清零会使 ftruncate/pwrite 扩展区读回垃圾——QEMU 启动 RAM 全零时
  首轮运行全绿，帧被活动复用后同一代码读回非零，即 C12/C13 观察到的
  nondeterministic `zero_hole FAIL zeros=0`）。
- `utimes` 按 UTIME_OMIT 选择性更新 atime/mtime。

## 不变量与并发

- 全部按 inode 内字段粒度加 `sync::Mutex`（children/pages/len/times/meta 独立
  锁，无全局锁、无锁顺序约定）。
- 页帧经 FrameTracker RAII 管理，释放归类 `Ramfs`（
  [runtime/frame.rs](../../../../kernel/crates/runtime/src/frame.rs)）。
- `#![feature(extract_if)]`（nightly）。

## 架构和配置差异

- 无。

## 修改指南与影响面

- ramfs 承载 `/tmp` 与 storage-contract 测试的临时文件：修改读写/truncate 语义
  直接影响 [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)。
- 页帧策略改动（预分配、释放时机）影响内存占用与 ENOSPC 行为，需双架构验证。

## 验证入口

- [ramfs-readdir-repro.sh](../../../../harness/final-2026/ramfs-readdir-repro.sh) +
  [run-ramfs-readdir-rv.sh](../../../../harness/final-2026/run-ramfs-readdir-rv.sh) /
  [run-ramfs-readdir-la.sh](../../../../harness/final-2026/run-ramfs-readdir-la.sh)
  （`/tmp` 上 touch/ls 目录读回归，`install-ramfs-readdir.debugfs` 注入）。
- [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)
  的测试文件建在 `/tmp`（即 ramfs），覆盖 ftruncate/pwrite 语义。

## 已知限制与证据

- C13 故障条目（2026-08-12）：post-CAgent 零填充损坏（ftruncate_extend /
  zero_hole / pwrite_past_eof 读回垃圾）根因 = 扩展路径新帧未清零，与 CAgent
  无关（nocagent 控制同样 RED；round-4 全层 diag 显示测试 I/O 不经过 lwext4）。
  证据 packet `review_packets/2026-08-12-c13-post-cagent-corruption/`。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- ramfs 挂载点或页帧归类变化时同步更新本页与
  [runtime](runtime.md)/[fs](fs.md) 的交叉引用。

# ext4rsfs（纯 Rust ext4 替代实现）

纯 Rust ext4 的替代实现（接 crates.io 的 `ext4_rs` crate），接口同样走 vfscore。
**不是默认使用**：仅当 `ROOT_FS=ext4_rs`（`cfg(root_fs="ext4_rs")`）时
`fs::init()` 才使用它；当前默认 `ROOT_FS=ext4`，实际构建不编译本包。功能明显
不完整（大量 `todo!`/`panic!`）。源码在
[kernel/filesystem/ext4rsfs](../../../../kernel/filesystem/ext4rsfs/)。

## 职责与边界

- 提供与 [ext4fs](ext4fs.md) 相同接口的纯 Rust 替代后端，目标是消除 C 依赖。
- 当前只具备只读/最小功能：lookup/mkdir/readat/stat/statfs 真实可用，其余
  方法未实现。
- 不参与任何官方构建与验收路径（默认 cfg 不编译）。

## 源码布局与入口

单文件 [lib.rs](../../../../kernel/filesystem/ext4rsfs/src/lib.rs)：
- `Ext4Disk { device_id }`：实现 **ext4_rs 的** `BlockDevice` trait（与
  vfscore::BlockDevice 无关）：`read_offset(offset) -> Vec<u8>`、
  `write_offset(offset, buf)`，`BLOCK_SIZE=4096`，内部按 512B 扇区拆解调用
  `devices::get_blk_device`。
- `Ext4FileSystem { inner: Arc<Ext4>, root, file_type }` + `unsafe impl Send/Sync`；
  `new(device_id)` = `Ext4::open(disk)`，根 inode 硬编码 2。
- `Ext4FileWrapper { inode: u32, ext4: Arc<Ext4> }`：`impl INodeInterface`——
  lookup/mkdir/readat/stat/statfs 可用；`writeat/rmdir/remove/read_dir` 为
  `todo!`，`create` 直接 `panic!("create")`，symlink/link/unlink 返回 EPERM/Ok。
- `map_ext4_err(Ext4Error) -> Errno`。

## 依赖与调用关系

- 第一方：vfscore、syscalls、sync、devices、libc-types；第三方：
  `ext4_rs = "1.3.1"`（crates.io 纯 Rust，vendored
  `vendor/ext4_rs-1.3.1/`，无 C 代码）。
- 调用方：仅 `fs/src/lib.rs` 的 `#[cfg(root_fs="ext4_rs")]` 分支
  （[fs Cargo.toml](../../../../kernel/filesystem/fs/Cargo.toml) 的
  `[target.'cfg(root_fs = "ext4_rs")'.dependencies]`）。

## 关键数据结构与流程

- `Ext4Disk`（512B 扇区到 4096B 块的偏移对齐搬运）→ `Ext4::open`。
- 每 inode 一个 `Ext4FileWrapper`；`lookup` 用 `dir_get_entries` +
  `generic_open` 拿子 inode 号；`stat` 用 `get_inode_ref(inode)` 映射
  `InodeFileType` → `StatMode`。

## 不变量与并发

- 无任何锁（全 `unsafe impl Send/Sync`，依赖 ext4_rs 内部实现）。
- 该包因不完整且默认不编译，未参与并发评审；启用前必须先补实现并做并发审查。

## 架构和配置差异

- 无 `cfg(target_arch)` 差异；启用方式为 `ROOT_FS=ext4_rs`（
  [config.mk](../../../../kernel/scripts/config.mk) 的 RUSTFLAGS cfg），此时
  Makefile 用 `mkfs.ext4 -b 4096` 生成 mount.img。

## 修改指南与影响面

- 启用前必须补全 `todo!`/`panic!` 路径并对照
  [storage-contract 测试](../../../../harness/final-2026/storage-contract-test.c)
  逐项验证；当前阶段建议保持默认 ext4（lwext4）不动。
- 该包改动不影响默认构建产物（不编译），但启用后会与 ext4fs 形成双实现，需
  在 [modules/index.md](../index.md) 与本页明示差异。

## 验证入口

- 无专属 harness 脚本（默认构建不启用）；Makefile 的 `ROOT_FS=ext4_rs` 分支
  生成对应 mount.img 后可复用 [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)。

## 已知限制与证据

- 不适用：该包从未进入候选构建，无证据条目；"未验收/未启用"状态即是当前事实。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 若 roadmap 上无启用计划，本页保持"替代实现、未启用"定位；每次
  `make wiki-check` 只校验结构与链接。
- 补全功能时同步更新本页"关键数据结构与流程"与"验证入口"。

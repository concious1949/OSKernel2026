# devfs（/dev 设备文件系统）

`/dev` 设备文件系统：把各伪设备实现为 vfscore `INodeInterface`，用 `DevDir`
静态注册表挂到 `/dev`。设备节点分两层注册：devfs 内置节点 + fs crate 动态追加
的块设备节点（`Sdx`）。源码在
[kernel/filesystem/devfs](../../../../kernel/filesystem/devfs/)。

## 职责与边界

- 只提供设备节点的目录结构与被打开的 inode 行为，不做硬件驱动（驱动在
  [driver 层](../index.md)）。
- 挂载后注册表只读；新增节点通过 `DevDir::add` 在挂载前完成（fs crate 的
  `build_devfs()`）。

## 源码布局与入口

[lib.rs](../../../../kernel/filesystem/devfs/src/lib.rs) pub 导出：
`pub use sdx::Sdx; #[cfg(not(test))] pub use tty::Tty;`。
- `DevFS { root_dir: Arc<DevDir> }`（`new()`/`new_with_dir()`，`impl FileSystem`
  name="devfs"）；`DevDir { map: BTreeMap<&'static str, Arc<dyn INodeInterface>> }`
  （`new()` 预置 10 个节点：stdin/stdout/stderr/ttyv0（各 `Tty`）、null、zero、
  shm、rtc、urandom、cpu_dma_latency；`add(path, node)` 供外部追加）；
  `DevDirContainer`（lookup/read_dir/stat/statfs，fsid 0x0102_1994）。
- [null.rs](../../../../kernel/filesystem/devfs/src/null.rs)：`Null`（读 0、写全收、
  poll 即 ready、rdev 0x103）。[zero.rs](../../../../kernel/filesystem/devfs/src/zero.rs)：
  `Zero`（读填 0）。[shm.rs](../../../../kernel/filesystem/devfs/src/shm.rs)：`Shm`
  （仅 stat，目录型）。[rtc.rs](../../../../kernel/filesystem/devfs/src/rtc.rs)：
  `Rtc`（stat + ioctl 清零 `RtcTime`，硬件 RTC 未接入）。
- [sdx.rs](../../../../kernel/filesystem/devfs/src/sdx.rs)：`Sdx { device_id,
  mount_fn: fn(usize,&str)->Result<(),Errno>, umount_fn, mount_paths:
  Mutex<Vec<String>> }`（`mount` 回调 fs crate 传入的挂载函数，`umount` 弹栈执行）。
- [urandom.rs](../../../../kernel/filesystem/devfs/src/urandom.rs)：`Urandom`
  （`URANDOM_STATE: AtomicU64` xorshift 式伪随机）。
- [cpu_dma_latency.rs](../../../../kernel/filesystem/devfs/src/cpu_dma_latency.rs)：
  `CpuDmaLatency`（读返回 1 + 0 填充）。
- [tty.rs](../../../../kernel/filesystem/devfs/src/tty.rs)：`Tty { buffer:
  Mutex<VecDeque<u8>>, termios: Mutex<Termios>, pgid: Mutex<u32>, winsize:
  Mutex<WinSize> }`（读走 `devices::utils::get_char()`，写走 `puts()`；poll 预取
  一字符；ioctl 目前全部返回 EINVAL/EPERM）。

## 依赖与调用关系

- 第一方：vfscore、devices（utils 的 get_char/puts）、sync、syscalls、
  libc-types；第三方：log、bitflags。
- 注册点与调用方：[fs](fs.md) 的 `build_devfs()` 通过 `DevDir::add` 注册 `vda`
  （`Sdx::new(0, mount_ext4, umount_ext4)`）、`vda1`、`vda2`（SMP 下
  device_id=1，否则 `usize::MAX` → `mount_test_scratch` 挂 ramfs），随后
  `refresh_runtime_mounts()` 把 `DevFS` 挂到 `/dev`；标准流通过 `/dev/stdin` 等
  路径由 `File::open` 解析。

## 关键数据结构与流程

- `BTreeMap` 静态注册表（挂载后只读）；`DevDirContainer` 提供目录 inode。
- `Sdx` 用函数指针解耦块设备与挂载动作（fs crate 回填 mount_ext4/umount_ext4）。

## 不变量与并发

- 注册表在挂载后不可变（无锁）；`Urandom` 用 `AtomicU64`；`Tty` 各字段独立
  Mutex。
- tty 的 ioctl 语义未实现（返回 EINVAL/EPERM），是已知功能缺口。

## 架构和配置差异

- `tty` 模块 `#[cfg(not(test))]`（test 模式用桩 Tty）；其余无架构差异。

## 修改指南与影响面

- 新增设备节点：实现 `INodeInterface` 并在 `DevDir::new()` 预置或由 fs crate
  `build_devfs()` 追加；注意挂载后注册表不可变。
- tty 改动影响标准输入输出路径（CAgent 用例），需聚焦串口用例验证。

## 验证入口

- [null.rs](../../../../kernel/filesystem/devfs/src/null.rs) 内嵌 `#[cfg(test)]`
  单测（null 的 rdev/read/write/poll 语义）。
- 运行期依赖 `/dev` 节点存在性的 harness：storage-contract、
  [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)（CAgent
  组会读 `/dev/urandom`、`/dev/zero`）。

## 已知限制与证据

- 硬件 RTC 未接入（`RtcTime` 清零）、tty ioctl 未实现、cpu_dma_latency 为占位：
  均为已知功能缺口，见本页对应小节。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 节点清单（10 个内置 + vda 系列）变化时更新本页与
  [fs](fs.md) 的 build_devfs 说明。

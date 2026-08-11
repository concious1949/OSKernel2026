# libc-types（ABI 类型定义）

为内核系统调用层提供与 MUSL/Linux ABI 对齐的 `no_std` 纯数据定义 crate：各类 C
结构体、位标志、枚举常量与系统调用相关类型，按目标架构提供不同的 `Stat` 与
信号上下文布局。源码在 [kernel/crates/libc-types](../../../../kernel/crates/libc-types/)。

## 职责与边界

- 只定义类型与常量，不含运行时状态与逻辑。
- 布局必须与 MUSL/Linux ABI 逐字段对齐（源码中逐条标注 MUSL 链接）。
- 不实现系统调用语义，只做 syscall 层与用户态 ABI 之间的类型契约。

## 源码布局与入口

[lib.rs](../../../../kernel/crates/libc-types/src/lib.rs) 全部导出：
`consts`（`UTIME_NOW`/`UTIME_OMIT`）、`elf`（`AuxType`）、`epoll`
（`EpollEvent`/`EpollCtl`）、`fcntl`（`AT_*`、`FcntlCmd`、`OpenFlags`）、`futex`
（`FutexFlags`、`FUTEX_*`）、`internal`（`SigAction`、`KernelSigAction`）、`ioctl`
（`TermIoctlCmd`）、`mman`（`MapFlags`/`MmapProt`/`MSyncFlags`）、`others`
（`ArchPrctlCmd`）、`poll`（`PollEvent`/`PollFd`）、`resource`（`Rlimit`/`Rusage`）、
`sched`（`CloneFlags`）、`signal`（`SignalNum`、`SigInfo`）、`termios`（`Termios`
及 flags）、`time`（`ITimerVal`）、`times`（`TMS`）、`types`（`IoVec`/`TimeVal`/
`TimeSpec`/`StatFS`/`Dirent64`/`Statx`/`WinSize`/`SigSet`/`SigMaskHow`，并从
`arch` 重导出 `Stat`/`StatMode`）、`utsname`（`UTSname`）；私有 `mod arch` 与
`utils`（`bit!` 宏）。

## 依赖与调用关系

- 无第一方依赖；第三方仅 `bitflags 2.x`、`num_enum`。
- 调用方极广（40+ 文件）：`kernel/src/main.rs`、syscall 全部实现文件、
  tasks/{task,exec,initproc,filetable,stack}.rs、user/*、socket.rs、stallprobe.rs，
  以及 filesystem 下全部 7 个 crate（devfs/procfs/ramfs/ext4fs/ext4rsfs/vfscore/fs）。

## 关键数据结构与流程

- `Stat`：按架构布局不同（见下）；`Statx`/`StatxMask`：statx 系统调用契约，
  相关验证见 [syscalls](../kernel/syscalls.md)。
- `SigSet`：const 方法 `insert`/`remove`/`has`/`pop_one`/`handle`。
- `SignalNum`：`num_enum` 的 `TryFromPrimitive`，trap/syscall 层据此映射信号编号。
- `TimeSpec`/`TimeVal`：实现 `From<Duration>` 双向转换。
- `CloneFlags`/`Termios`/`MapFlags`/`OpenFlags`：syscall 参数解码的位契约。

## 不变量与并发

- 无全局状态，无并发问题。
- 编译期强制：`#![deny(warnings)]`、`#![deny(missing_docs)]`、
  `#![deny(clippy::all)]`。
- `#[repr(C)]` 布局与 MUSL 对齐是硬契约：修改字段必须同时核对 glibc/musl 头文件
  与 [user-signal](../kernel/user-signal.md) 的信号 ABI 页。

## 架构和配置差异

- `arch/{aarch64,loongarch64,riscv64,x86_64}.rs`：四套 `MContext`/`UContext`
  （riscv64：`gregs[32]+_fregs[66]`；loongarch64：`pc+gregs[32]+fcsr+scr[4]+
  fregs[32]+_reserved[512]`）。
- `types.rs` 的 `Stat`：x86_64 上 `blksize` 为 u64 且字段序不同
  （`cfg(target_arch = "x86_64")` 两个版本）；RISC-V64 与 LoongArch64 共用一份。
- `OpenFlags` 带 `cfg(any(riscv64, loongarch64, x86_64))`。

## 修改指南与影响面

- 新增系统调用参数类型先看本包是否已有定义；修改现有类型会同时影响 syscall 层
  与用户态 ABI，需要双架构回归（尤其 `Stat` 与 `SigSet`）。
- 修改后运行 `cargo build` 会因 `deny(missing_docs)` 强制补齐文档注释。

## 验证入口

- 无独立测试；ABI 正确性由官方测试组的系统调用结果间接验证（CAgent/BuildStorm，
  见 [harness-final-2026](../tooling/harness-final-2026.md)），网络套接字类型见
  [networking](../kernel/networking.md)。

## 已知限制与证据

- 不适用：该包无已知故障条目；涉及信号 ABI 的历史结论见
  [history.md](../../history.md) 的 C8/C9 阶段与
  [incidents.md](../../incidents.md)。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 对比上游 musl 头文件更新布局时，在本页"职责与边界"记录核对依据。
- 新增/删除导出类型时检查 [modules/index.md](../index.md) 的描述是否需要同步。

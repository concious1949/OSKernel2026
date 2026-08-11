# procfs（/proc 伪文件系统）

只读 `/proc` 伪文件系统：向用户态暴露内核/CPU 信息（uptime、cpuinfo、meminfo、
mounts、interrupts、stat、version、config、sysctl、`/proc/1` 与 `/proc/self`
目录）。多数内容是静态或动态生成的字符串。源码在
[kernel/filesystem/procfs](../../../../kernel/filesystem/procfs/)。

## 职责与边界

- 只提供 `/proc` 下的只读信息节点；无写入路径（writeat 走默认 ENOENT）。
- 内容要么静态（`StaticFile`/`StaticDir`），要么每次 `readat` 现场生成。
- 数据来自真实内核状态（uptime 用 `polyhal::timer::current_time()`），不得伪造
  时钟（[AGENTS.md](../../../../AGENTS.md) 的不可协商 gate 6）。

## 源码布局与入口

[lib.rs](../../../../kernel/filesystem/procfs/src/lib.rs) 内部 mod：interrupts、
meminfo、mounts；无 pub 模块导出。
- `ProcFS { root: Arc<ProcDir> }`（`impl FileSystem` name="procfs"）；
  `ProcDir::new()` 预置：mounts、meminfo、interrupts、uptime、sched_debug（空）、
  cpuinfo、stat、cmdline、version、config（gzip 常量 `PROC_CONFIG_GZ` +
  `CONFIG_EVENTFD=y`）、sys（StaticDir）、self 与 1（ProcPidDir）。
- `Uptime`（`current_time()` 格式化 "sec.msec 0.00"）、`CpuInfo`（按
  `get_cpu_num()` 循环，RV 输出 `isa: rv64imac`，LA 输出 `cpu family: LoongArch`）。
- `StaticFile { content: &'static [u8] }`、`StaticDir`（sys/kernel 下 tainted、
  pid_max、threads-max）。
- `ProcPidDir`（cmdline/comm/mounts/stat/statm/maps/exe）与 `ProcSelfExe`
  （`resolve_link` → "/bin/busybox"）。
- [interrupts.rs](../../../../kernel/filesystem/procfs/src/interrupts.rs)：`Interrupts`
  （readat 返回空串，真实中断计数 FIXME 注释掉）；
  [meminfo.rs](../../../../kernel/filesystem/procfs/src/meminfo.rs)：`MemInfo`
  （静态 1 GiB/512 MiB 文本）；[mounts.rs](../../../../kernel/filesystem/procfs/src/mounts.rs)：
  `Mounts`（静态三行：/dev/vda / ext4、proc、devtmpfs）。

## 依赖与调用关系

- 第一方：vfscore、sync、syscalls、libc-types、polyhal（`common::get_cpu_num`、
  `timer::current_time`）；第三方：log。
- 调用方：仅 [fs](fs.md) 的 `refresh_runtime_mounts()` 末尾
  `mount_fs(ProcFS::new(), "/proc")`。

## 关键数据结构与流程

- `ProcDir`/`StaticDir`/`ProcPidDir` 三层 BTreeMap 静态表 + 每文件动态 `readat`；
  `CpuInfo`/`Uptime` 每次 readat 现场生成字符串。

## 不变量与并发

- 表在 `new()` 时构建后不可变，无锁；无写入路径。

## 架构和配置差异

- `CpuInfo` 有 `#[cfg(target_arch = "riscv64")]` 与
  `#[cfg(target_arch = "loongarch64")]` 两种文本格式。

## 修改指南与影响面

- 新增 `/proc` 节点：在 `ProcDir::new()` 预置表，注意 key 是 `&'static str`
  节点名；动态内容走 `readat`。
- 修改 uptime/cpuinfo 内容时严格遵守"真实数据"约束，改动会进入 CAgent 用例的
  可见输出。

## 验证入口

- 无专属脚本；[capture-rv-uptime-startup-hang.sh](../../../../harness/final-2026/capture-rv-uptime-startup-hang.sh)
  读取 `/proc/uptime` 用于启动挂死诊断；CAgent 的 glibc 用例会读 `/proc/stat`、
  `/proc/version`、`/proc/self/maps` 等。

## 已知限制与证据

- interrupts 计数与 meminfo 为静态/空实现，属已知功能缺口（本页对应小节）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 节点清单变化时更新本页与 [modules/index.md](../index.md) 的描述。

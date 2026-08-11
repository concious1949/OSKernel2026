# 子系统排障索引（症状 → 模块）

本页按“症状可能落在哪一层”组织入口，只给症状、模块路由和验证入口。实时失败
案例和下一步见 [PLAN.md](../../PLAN.md)，已知故障签名见 [incidents.md](incidents.md)。
各层的详细职责、源码布局、调用关系和不变量见
[模块索引](modules/index.md) 下对应的包页面与 kernel 核心子域页面。

## `kernel/kernel`（进程、系统调用、生命周期）

**常见症状**

启动竞态、进程/线程退出、exec/clone/wait、调度活性、用户页故障、系统调用返回值、
测试组生命周期和 QEMU 是否正常退出。

**路由到模块**

- [kernel 包](modules/packages/kernel.md)：入口、trap、任务与系统调用的总览。
- [boot-trap](modules/kernel/boot-trap.md)：主/次核启动顺序与 trap 分发。
- [tasks-process](modules/kernel/tasks-process.md)：`UserTask`、exec、ELF 加载、
  clone/exit/wait 与 init 进程。
- [memory](modules/kernel/memory.md)：地址空间、页表、mmap/COW 与用户指针检查。
- [syscalls](modules/kernel/syscalls.md)：系统调用分派与按领域拆分的实现。
- [lifecycle-watchdog](modules/kernel/lifecycle-watchdog.md)：initproc 组流程、
  watchdog 超时与关机协调。

**相关验证入口**

[run-focused-regression.sh](../../harness/final-2026/run-focused-regression.sh) 用于聚焦回归，
[run-official-final.sh](../../harness/final-2026/run-official-final.sh) 捕获官方形态双架构证据。
具体应运行哪一个确定性案例由 [PLAN.md](../../PLAN.md) 指定。

## `kernel/filesystem`（VFS 与文件系统后端）

**常见症状**

open/read/write/seek/truncate、目录枚举、mmap 回写、fsync/sync、稀疏文件、缓存一致性、
动态链接器访问和 BuildStorm 中间产物完整性。

**路由到模块**

- [fs 包](modules/packages/fs.md)：根文件系统选择和运行时挂载。
- [vfscore 包](modules/packages/vfscore.md)：文件系统与 inode 接口。
- [ext4fs 包](modules/packages/ext4fs.md)：VFS 到 lwext4/块设备适配。
- [ramfs](modules/packages/ramfs.md)、[devfs](modules/packages/devfs.md)、
  [procfs](modules/packages/procfs.md)：内存、设备和 proc 文件系统。
- [syscalls](modules/kernel/syscalls.md)：fd 与 mm 层对文件系统契约的校验。

**相关验证入口**

[run-storage-contract.sh](../../harness/final-2026/run-storage-contract.sh) 覆盖 C11 存储契约，
官方完成性仍由 [run-official-final.sh](../../harness/final-2026/run-official-final.sh)
和对应 validator 判断。历史结论不要替代新鲜的 red/green 对照。

## `kernel/driver` 与 `kernel/crates/devices`（设备与共享硬件层）

**常见症状**

启动时设备缺失、中断不达、块读写损坏、DMA 连续性、flush 持久化、网络路径、
RISC-V MMIO 与 LoongArch PCI 差异。

**路由到模块**

- [devices 包](modules/packages/devices.md)：驱动注册、FDT 发现和 IRQ 关联。
- [kvirtio 包](modules/packages/kvirtio.md)：virtio transport 与块/网络/输入设备。
- [general-plic](modules/packages/general-plic.md)、[ns16550a](modules/packages/ns16550a.md)、
  [kgoldfish-rtc](modules/packages/kgoldfish-rtc.md)、[kramdisk](modules/packages/kramdisk.md)：
  平台中断控制器、串口、RTC 与编译期嵌入的 ramdisk。
- [boot-trap](modules/kernel/boot-trap.md)：设备发现与 IRQ 注册在启动序列中的位置。

**相关验证入口**

[run-dma-bounce-la.sh](../../harness/final-2026/run-dma-bounce-la.sh) 提供聚焦 DMA 入口，
[run-storage-contract.sh](../../harness/final-2026/run-storage-contract.sh) 覆盖块设备 flush
所参与的存储链。跨层损坏的证据边界见 [incidents.md](incidents.md)。

## `harness`（验证形态与证据）

**常见症状**

错误镜像或 QEMU 版本、超时分类错误、缺少 completion marker、日志证据不完整、
诊断运行被误标为官方，以及 host/container 路径契约问题。

**路由到模块**

- [harness-final-2026](modules/tooling/harness-final-2026.md)：runner 分类、官方与
  聚焦运行边界、证据产出和扩展方式。
- [build](modules/tooling/build.md)：离线双架构构建、配置与产物契约。

**相关验证入口**

先按 [development.md](development.md) 确认 sirgroup 和离线容器边界，再按
[verification.md](verification.md) 解释结果。不要把 runner 启动成功等同于 gate GREEN。

## 共享运行时与构建层

**常见症状**

涉及两个架构或多个上层子系统的修改，例如调度活性、堆/物理页分配失败。

**路由到模块**

[executor](modules/packages/executor.md)（异步调度）、
[runtime](modules/packages/runtime.md)（heap/frame allocator）、
[sync](modules/packages/sync.md)（同步原语）、
[libc-types](modules/packages/libc-types.md)（ABI 类型）、
[polyhal-trap](modules/packages/polyhal-trap.md)（架构 trap 层）。

**影响与验证**

这些共享层的修改可能同时影响两个架构和多个上层子系统。应从确定性聚焦案例开始，
再执行双架构累计验证；构建产物要求见 [verification.md](verification.md) 与
[build](modules/tooling/build.md)。

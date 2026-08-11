# 模块索引

按 Cargo 包、kernel 核心子域与工具链浏览源码模块。本索引覆盖
[kernel/Cargo.toml](../../../kernel/Cargo.toml) 的全部 19 个 workspace 成员。
包页面讲职责、边界与调用关系；kernel 子域页面讲跨包调用链；tooling 页面讲
构建与验证形态。实时状态始终见 [PLAN.md](../../../PLAN.md)。

## 包（19/19）

### `kernel/crates`（共享运行时与抽象）

| 包 | 源码范围 | 职责 | 文档 | 主要验证入口 |
|---|---|---|---|---|
| [devices](packages/devices.md) | `crates/devices/` | 设备抽象与登记：FDT 解析、linkme 驱动切片、IRQ 映射、设备查询 | [devices](packages/devices.md) | 启动日志、[run-official-final.sh](../../../harness/final-2026/run-official-final.sh) |
| [executor](packages/executor.md) | `crates/executor/` | 异步任务调度：FIFO 队列、`DEFAULT_EXECUTOR`、TLB epoch | [executor](packages/executor.md) | [run-official-final.sh](../../../harness/final-2026/run-official-final.sh) |
| [libc-types](packages/libc-types.md) | `crates/libc-types/` | MUSL/Linux ABI 对齐的类型与常量，按架构不同布局 | [libc-types](packages/libc-types.md) | CAgent/BuildStorm 系统调用结果 |
| [polyhal-trap](packages/polyhal-trap.md) | `crates/polyhal-trap/` | 跨架构 trap/中断入口与 `TrapFrame` 上下文 | [polyhal-trap](packages/polyhal-trap.md) | siginfo/fp 类聚焦 runner |
| [runtime](packages/runtime.md) | `crates/runtime/` | 内核堆（IRQ-safe buddy）与页帧分配器（200ms quarantine） | [runtime](packages/runtime.md) | 整轮 QEMU 运行 |
| [sync](packages/sync.md) | `crates/sync/` | 同步原语：spin 锁重导出与 `LazyInit` | [sync](packages/sync.md) | 启动挂死/panic 观察 |

### `kernel/filesystem`（文件系统）

| 包 | 源码范围 | 职责 | 文档 | 主要验证入口 |
|---|---|---|---|---|
| [devfs](packages/devfs.md) | `filesystem/devfs/` | `/dev` 伪设备文件系统（tty/null/zero/sdx 等） | [devfs](packages/devfs.md) | 内嵌单测、CAgent 组 |
| [ext4fs](packages/ext4fs.md) | `filesystem/ext4fs/` | 生产根 FS：VFS ↔ lwext4(C)/块设备适配 | [ext4fs](packages/ext4fs.md) | [run-storage-contract.sh](../../../harness/final-2026/run-storage-contract.sh)、ext4-lock |
| [ext4rsfs](packages/ext4rsfs.md) | `filesystem/ext4rsfs/` | 纯 Rust ext4 替代实现（未启用、不完整） | [ext4rsfs](packages/ext4rsfs.md) | 无（默认不编译） |
| [fs](packages/fs.md) | `filesystem/fs/` | 聚合层：挂载表、`File`、pipe、根 FS 选择与运行时挂载 | [fs](packages/fs.md) | [run-storage-contract.sh](../../../harness/final-2026/run-storage-contract.sh)、ramfs-readdir |
| [procfs](packages/procfs.md) | `filesystem/procfs/` | 只读 `/proc`（uptime/cpuinfo/meminfo/self 等） | [procfs](packages/procfs.md) | CAgent 组、uptime 诊断脚本 |
| [ramfs](packages/ramfs.md) | `filesystem/ramfs/` | 页帧承载的内存 FS（/tmp、/dev/shm、/home、/var） | [ramfs](packages/ramfs.md) | ramfs-readdir、storage-contract |
| [vfscore](packages/vfscore.md) | `filesystem/vfscore/` | VFS 接口层：`FileSystem`/`INodeInterface` 契约 | [vfscore](packages/vfscore.md) | 编译期完整性 + 上层 harness |

### `kernel/driver`（驱动）

| 包 | 源码范围 | 职责 | 文档 | 主要验证入口 |
|---|---|---|---|---|
| [general-plic](packages/general-plic.md) | `driver/general-plic/` | RISC-V PLIC 中断控制器（仅 RV） | [general-plic](packages/general-plic.md) | rv 整轮冒烟 |
| [kgoldfish-rtc](packages/kgoldfish-rtc.md) | `driver/kgoldfish-rtc/` | goldfish 模拟 RTC（当前无消费者） | [kgoldfish-rtc](packages/kgoldfish-rtc.md) | 初始化日志 |
| [kramdisk](packages/kramdisk.md) | `driver/kramdisk/` | 编译期嵌入的 RAM 块设备（物理板路径） | [kramdisk](packages/kramdisk.md) | 物理板用例（未验收） |
| [kvirtio](packages/kvirtio.md) | `driver/kvirtio/` | virtio 块/网络/输入；RV MMIO、LA/x86 PCI | [kvirtio](packages/kvirtio.md) | [run-dma-bounce-la.sh](../../../harness/final-2026/run-dma-bounce-la.sh)、storage-contract |
| [ns16550a](packages/ns16550a.md) | `driver/ns16550a/` | NS16550A 串口（`MAIN_UART`，包装 vendored 0.2.0） | [ns16550a](packages/ns16550a.md) | 所有 serial.log 路径 |

### 内核主包

| 包 | 源码范围 | 职责 | 文档 | 主要验证入口 |
|---|---|---|---|---|
| [kernel](packages/kernel.md) | `kernel/`（`kernel/kernel/`） | 入口、trap、任务、syscall、watchdog、initproc、关机 | [kernel](packages/kernel.md) | [run-official-final.sh](../../../harness/final-2026/run-official-final.sh) 等全部 runner |

## kernel 核心子域（7）

按跨包调用链组织，与包页面互为导航：

| 子域 | 文档 | 覆盖内容 |
|---|---|---|
| 启动与 trap | [boot-trap](kernel/boot-trap.md) | 主/次核启动序列、trap 分发、设备与 FS 初始化顺序 |
| 任务与进程 | [tasks-process](kernel/tasks-process.md) | `UserTask`、exec/ELF、clone/fork、exit/wait、initproc 组流程 |
| 内存 | [memory](kernel/memory.md) | 地址空间、页表、mmap/COW、用户指针与 TLB epoch |
| 系统调用 | [syscalls](kernel/syscalls.md) | 分派、用户指针拷贝、fd/mm/task/time 各域实现 |
| 用户信号 | [user-signal](kernel/user-signal.md) | 信号 ABI、信号帧、restorer、屏蔽与打断语义 |
| 网络 | [networking](kernel/networking.md) | socket syscall、lose-net-stack、AF_UNIX socketpair、virtio-net |
| 生命周期与 watchdog | [lifecycle-watchdog](kernel/lifecycle-watchdog.md) | initproc 组预算、watchdog 超时、关机路径 |

## tooling（2）

| 页面 | 覆盖内容 |
|---|---|
| [build](tooling/build.md) | 离线双架构构建、配置、产物契约 |
| [harness-final-2026](tooling/harness-final-2026.md) | runner 分类、官方与聚焦运行边界、证据产出、扩展方式 |

## 使用说明

- 按源码模块找：本页 → 包页面 → 源码文件链接。
- 按症状找：[subsystems.md](../subsystems.md) → 本页 → 对应子域/包页面。
- 按故障找：[incidents.md](../incidents.md) → 证据 packet。
- 校验：`make wiki-check`（见 [build](tooling/build.md)）。

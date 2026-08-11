# devices（设备抽象层）

设备注册与发现层：用 fdt-parser 解析设备树，通过 linkme 分布式切片收集各驱动
自注册的初始化函数，把 `Driver` 实现按类型登记到全局 `DeviceSet`，并向内核提供
中断注册与查询接口；同时重新导出页帧分配接口（`frame_alloc` 等）供驱动使用。
源码在 [kernel/crates/devices](../../../../kernel/crates/devices/)。

## 职责与边界

- 只做设备抽象与登记，不实现具体硬件协议（具体协议在 `kernel/driver/*`）。
- 负责 FDT 解析、驱动初始化函数的编译期收集（`DRIVERS_INIT`）、按 compatible
  字符串匹配工厂、IRQ 映射与注册。
- 向内核其他部分暴露块/网络/输入/中断控制器/串口/RTC 设备的查询入口。
- 不涉及任务调度、文件系统与系统调用；页帧分配接口来自 runtime，此处仅重导出。

## 源码布局与入口

- [lib.rs](../../../../kernel/crates/devices/src/lib.rs)：pub mod `device`、`utils`；
  重导出 `fdt`、`linker_use`、`VIRT_ADDR_START`、`PAGE_SIZE`、runtime 的
  `frame_alloc`/`frame_alloc_much`/`FrameReleaseClass`/`FrameTracker` 和 sync 的
  `LazyInit`/`Mutex`/`MutexGuard`。全局：`DEVICE_TREE`、`DRIVER_REGS`、
  `IRQ_MANAGER`、`INT_DEVICE`、`MAIN_UART`、`ALL_DEVICES`、`DRIVERS_INIT`。
  函数：`prepare_drivers`、`try_to_add_device`、`regist_devices_irq`、
  `register_device_irqs`、`node_to_interrupts`、`get_blk_device`/`get_blk_devices`、
  `get_int_device`/`get_main_uart`/`get_net_device`；宏 `driver_define!`。
- [device.rs](../../../../kernel/crates/devices/src/device.rs)：`DeviceType`、
  `DeviceSet`（`add_device` 按 wrapper 分流并初始化 `INT_DEVICE`/`MAIN_UART`）、
  trait `Driver`/`RtcDriver`/`BlkDriver`/`NetDriver`/`IntDriver`/`InputDriver`/
  `UartDriver`、`NetError`、`UnsupportedDriver`。
- [utils.rs](../../../../kernel/crates/devices/src/utils.rs)：`virt_to_phys`、
  `tlb_flush_all`、`fnv1a32`、`puts`、`get_char`。

## 依赖与调用关系

- 第一方依赖：`polyhal`、`sync`、`runtime`；第三方：`fdt-parser`、`linkme 0.3`、
  `log`、`timestamp`。
- 被 5 个驱动包调用：[ns16550a](../packages/ns16550a.md)、
  [kgoldfish-rtc](../packages/kgoldfish-rtc.md)、[kvirtio](../packages/kvirtio.md)、
  [kramdisk](../packages/kramdisk.md)、[general-plic](../packages/general-plic.md)。
- 内核侧调用方：`kernel/src/main.rs` 的 `prepare_drivers()`、
  `try_to_add_device`、`regist_devices_irq`；另有 `logging.rs`、`diag.rs`、
  `shutdown.rs`、tasks/syscall/user 各模块，以及文件系统侧的 `fatfs_shim.rs`、
  `devfs/tty.rs`、ext4fs、ext4rsfs。
- 初始化顺序（[boot-trap](../kernel/boot-trap.md)）：内核堆与帧分配器就绪后，
  main 先 `prepare_drivers`，再遍历 FDT 调 `try_to_add_device`，之后
  `regist_devices_irq`；全部发生在 executor 初始化之前。

## 关键数据结构与流程

- `DRIVERS_INIT`：linkme 分布式切片，`driver_define!` 在各驱动 crate 编译期挂入
  init 函数；`prepare_drivers` 遍历并逐个 `ALL_DEVICES.lock().add_device()`。
- `DRIVER_REGS`：compatible 字符串 → 工厂函数；`try_to_add_device` 按 FDT 节点
  compatible 匹配并实例化。
- `IRQ_MANAGER`：由 `register_device_irqs` 填充；`regist_devices_irq` 把每个 irq
  注册到 `INT_DEVICE`（PLIC）。
- `MAIN_UART`：串口设备全局句柄，`puts`/`get_char` 的输出通道。
- `virt_to_phys`：LoongArch 直映射地址直接取物理地址，其他架构走
  `PageTable::current().translate`。

## 不变量与并发

- 所有全局状态由 `sync::Mutex`（自旋锁）或 `LazyInit` 保护；`LazyInit::init_by`
  只允许一次（重复调用 panic）。
- `puts` 在 `MAIN_UART` 未初始化时回退到 `DebugConsole::putchar`，保证引导早期
  打印安全。
- 设备发现必须在 executor 初始化之前完成，避免与任务调度竞争。

## 架构和配置差异

- 无 `cfg(target_arch)` 分支；唯一的架构差异是 `virt_to_phys` 对 LoongArch
  直映射的特判（见 [memory](../kernel/memory.md) 中直映射说明）。

## 修改指南与影响面

- 新增驱动：实现对应 `*Driver` trait，用 `driver_define!` 挂入 `DRIVERS_INIT`，
  并在 `DeviceSet::add_device` 的 wrapper 分流处登记；不修改本包则驱动不会
  被发现。改动会同时影响两个架构的启动路径，必须双架构验证。

## 验证入口

- 无 crate 内单元测试；验证通过 QEMU harness 间接进行：
  [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)（启动时设备
  发现与 IRQ 注册）、[run-dma-bounce-la.sh](../../../../harness/final-2026/run-dma-bounce-la.sh)
  （DMA 路径）、[run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)
  （块设备链）。

## 已知限制与证据

- 设备/驱动层在 C11 libcore 诊断的 diag1 插桩范围内被排除（未发现 DMA 连续性
  误判、bounce buffer mutation 或设备 readback mismatch），见
  [incidents.md](../../incidents.md) 的 Libcore archive corruption 条目与
  [C11 packet](../../../../review_packets/2026-08-10-c11-libcore-integrity/README.md)。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 新增或改名驱动时同步更新 [modules/index.md](../index.md)、本页依赖/调用关系
  与 [subsystems.md](../../subsystems.md) 的驱动小节。
- 修改 `driver_define!` 或 `DeviceSet` 分流逻辑后，确认 5 个驱动包都能通过
  `make wiki-check` 指向的链接校验。

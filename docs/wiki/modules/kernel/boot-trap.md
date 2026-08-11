# 启动与 trap（boot-trap）

主/次核启动序列与 trap 分发：从 `polyhal_boot::define_entry!` 生成的入口到
`_interrupt_for_arch` 分发，再到 executor 运行。入口源码
[main.rs](../../../../kernel/kernel/src/main.rs)；架构级 trap 细节在
[polyhal-trap](../packages/polyhal-trap.md)。

## 职责与边界

把多架构启动与 trap 细节收敛到单入口：确定启动序列的次序与中断开关时机，并把
trap 分发到 syscall/timer/外部中断/页故障各路径。不实现任务调度与系统调用语义
本身（分别在 [executor](../packages/executor.md) 与 [syscalls](syscalls.md)）。

## 源码布局与入口

- [main.rs](../../../../kernel/kernel/src/main.rs)：`main`/`secondary` 入口、
  `_interrupt_for_arch` 钩子、`arm_watchdog_tick`、`raw_exception_code`。
- [polyhal-trap](../packages/polyhal-trap.md)：`TRAP_INIT` 构造与架构 trap 向量、
  `TrapFrame`/`TrapFrameArgs`。
- 相关包：[devices](../packages/devices.md)（设备发现与 IRQ）、
  [fs](../packages/fs.md)（根 FS 挂载）、[executor](../packages/executor.md)
  （调度循环）、[runtime](../packages/runtime.md)（堆/帧）。

## 依赖与调用关系

- 启动序列依序调用：runtime（堆/帧）→ devices（驱动与 IRQ）→ fs（挂载）→
  tasks（executor 与 initproc）。
- trap 分发依赖：polyhal-trap（TrapType/`_interrupt_for_arch`）、executor
  （`current_task`/`tlb_epoch_check`）、general-plic（外部中断）、
  [syscalls](syscalls.md)（SysCall 路径）、[memory](memory.md)（页故障修复）。
- 上游：无 crate 依赖本子域；本子域是内核的"最后组装者"。

## 关键数据结构与流程

核心流程即下方主/次核启动序列与 trap 分发路径（顺序即语义，修改必须先读本页
顺序列表）；关键上下文结构是 `TrapFrame`/`TrapFrameArgs`
（[polyhal-trap](../packages/polyhal-trap.md)）与 `DEFAULT_EXECUTOR` 的
`inited` 状态（[executor](../packages/executor.md)）。

## 主核启动序列（main.rs main）

按实际代码顺序：

1. `IRQ::int_disable()`（开中断前必须完成所有初始化）。
2. `runtime::init()`：初始化内核堆（[runtime](../packages/runtime.md)）。
3. 打印 banner；`polyhal::common::init(&PageAllocImpl)`（页表帧分配，
   `frame_alloc_persist` + `PAGE_TABLE_FRAMES`）。
4. `get_mem_areas()` 逐个 `runtime::frame::add_frame_map(start, start+size)`
   注册物理内存区。
5. `devices::prepare_drivers()`：跑 linkme `DRIVERS_INIT` 分布式切片
   （[devices](../packages/devices.md)）——LA/x86 的 kvirtio PCI 枚举、
   kramdisk 注册、各 `driver_define!` 注册 FDT 匹配表。
6. `get_fdt()` 遍历 `all_nodes()` 调 `devices::try_to_add_device(&node)`：
   RISC-V 的 virtio-mmio/plic/rtc/uart 在此注册。
7. `devices::regist_devices_irq()`：PLIC 注册 `IRQ_MANAGER` 全部中断。
8. `fs::init()`：`get_blk_devices()` 非空则挂 ext4@`/`，否则 RamFs；
   `refresh_runtime_mounts()` 挂 devfs@`/dev`、ramfs@`/tmp`、`/dev/shm`、
   `/home`、`/var`（[fs](../packages/fs.md)）。
9. mkdir `/var/tmp`、`/work`（BuildStorm 需要）。
10. `tasks::init()`：`DEFAULT_EXECUTOR.init(get_cpu_num())` +
    `thread::spawn_blank(initproc())`（注释：必须在开中断前）。
11. `arm_watchdog_tick()` + `IRQ::int_enable()`。
12. `tasks::run_tasks()` → `DEFAULT_EXECUTOR.run()`（[executor](../packages/executor.md)）。

## 次核启动序列（main.rs secondary）

仅 LoongArch 有 `polyhal_trap::trap::init_secondary()`；然后自旋等待
`executor_inited()`，再 `arm_watchdog_tick()` + `IRQ::int_enable()` →
`tasks::run_tasks()`。等待 executor 初始化避免中断早于调度器造成启动竞态。

## Trap 分发

- `TRAP_INIT` 构造函数（CtorType::Cpu）在每核安装架构 trap 入口
  （[polyhal-trap](../packages/polyhal-trap.md)）。
- 用户态陷入 → 架构 handler 转 `TrapType` → 内核 `_interrupt_for_arch`：
  - `SysCall` → `current_task().handle_syscall(...)`（[syscalls](syscalls.md)）。
  - `Timer` → `check_wall_deadline_from_timer`、`arm_watchdog_tick`、
    `tlb_epoch_check` 等（[lifecycle-watchdog](lifecycle-watchdog.md)）。
  - `SupervisorExternal`（RV）→ `get_int_device().try_handle_interrupt(u32::MAX)`
    （[general-plic](../packages/general-plic.md)）。
  - 三种 `PageFault` → `user_cow_int`（COW/demand-page 修复，
    [memory](memory.md)）。
  - `IllegalInstruction(addr)` → 用户态走 SIGILL 递送（默认终止/自定义
    handler，[user-signal](user-signal.md)）。
  - 其余 → 记录或 panic（fatal 路径见 [lifecycle-watchdog](lifecycle-watchdog.md)）。
- RISC-V scause=2 分发注意（post-C11 fix1）：`IllegalInstruction` 的
  `addr` 参数必须是 `sepc`——scause=2 时 stval 装的是故障指令位而非地址。
  旧的 stval 分发会让内核把垃圾值当用户地址翻译/递送，并在其低于
  `VIRT_ADDR_START` 时把内核态非法指令误送进用户 SIGILL 路径（空槽位
  `current_user_task()` panic 的已证实来源）。LA 一直用 `era`，故无此问题。

## 不变量与并发

- 中断全程关闭直到 executor 初始化完成；次核等 `executor_inited()`。
- 定时器 IRQ 内禁止分配与自旋锁重入（try_lock/原子，见
  [kernel](../packages/kernel.md) 的"不变量与并发"）。
- `current_task()` 在 executor 未 init 时 panic——trap 入口按 `is_inited`
  前置判断。

## 架构和配置差异

- 启动：LA 次核有 `init_secondary`；RV 无。
- 定时器：RV `set_next_timer(+10ms)`；LA `csrwr` 写 TICLR(0x41)。
- 外部中断：RV 经 PLIC；LA 对非定时器外部中断直接
  `panic!("unknown interrupt")`（virtio 靠轮询）。

## 修改指南与影响面

- 改变初始化顺序（如提前开中断、移动 fs::init）会同时影响双架构启动与整轮
  稳定性，从确定性失败案例开始聚焦验证。
- 新增 trap 类型：同步 [polyhal-trap](../packages/polyhal-trap.md)、
  [user-signal](user-signal.md) 与 [syscalls](syscalls.md) 的分发逻辑。

## 验证入口

[run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)（启动完整性）、
聚焦 runner（启动挂死类诊断，如
[capture-rv-uptime-startup-hang.sh](../../../../harness/final-2026/capture-rv-uptime-startup-hang.sh)）。

## 已知限制与证据

- Executor panic 与启动阶段无关但影响整轮结束（[incidents.md](../../incidents.md)）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 启动序列任何一步变化都更新本页顺序列表与
  [architecture.md](../../architecture.md) 的高层描述。

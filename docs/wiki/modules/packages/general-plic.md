# general-plic（RISC-V 平台中断控制器驱动）

RISC-V 平台级中断控制器（PLIC）驱动，面向 QEMU virt 等 RISC-V 机器 FDT 中
compatible 为 `"riscv,plic0"` 的节点；负责中断使能/优先级/claim-complete。源码在
[kernel/driver/general-plic](../../../../kernel/driver/general-plic/)。

## 职责与边界

- 只实现 PLIC 的寄存器语义：使能、优先级、阈值、claim/complete。
- 中断发生后由 [devices](devices.md) 的 `INT_DEVICE` 调度到本驱动处理；
  `try_handle_interrupt` 读 claim 后 complete，单次处理。
- 仅 RISC-V：LoongArch 平台没有该驱动（外部中断未实现，virtio 靠轮询）。

## 源码布局与入口

- [lib.rs](../../../../kernel/driver/general-plic/src/lib.rs)：`PLIC` 结构体，实现
  `devices::device::{Driver, IntDriver}`，`get_id()=="riscv-plic"`；
  `try_handle_interrupt`；`register_irq` 调 `set_irq_enable`+`set_priority(irq,7)`；
  入口 `init_driver(node)` 解析 `reg` 属性第 4..8 字节拼物理地址加
  `VIRT_ADDR_START`；结尾 `driver_define!("riscv,plic0", init_driver)`。
- [plic.rs](../../../../kernel/driver/general-plic/src/plic.rs)：MMIO 寄存器读写：
  `set_irq_enable(hart_id,is_smode,irq)`、`get_irq_claim`、`complete_irq_claim`、
  `set_thresold`、`set_priority`（base+0x2000 使能、base+0x200000 claim/complete、
  base+0x2000000 阈值）。

## 依赖与调用关系

- 仅 `devices`（workspace）+ `log`。
- 调用方：`devices::try_to_add_device` 按 FDT compatible 匹配后把
  `DeviceType::INT` 存入 `INT_DEVICE`；kernel `main.rs` 的
  `devices::regist_devices_irq()` 遍历 `IRQ_MANAGER` 调 `plic.register_irq`；
  外部中断入口 `main.rs` `TrapType::SupervisorExternal => get_int_device()
  .try_handle_interrupt(u32::MAX)`（该 trap 类型只在 polyhal-trap riscv64 产生）。

## 关键数据结构与流程

FDT 匹配 → `INT_DEVICE.init_by` → `regist_devices_irq` 逐个使能 IRQ → 中断到来时
claim/complete 单次处理。

## 不变量与并发

- 上下文固定 hart 0 M-Mode（`is_smode` 参数恒传 `true`，内部 M/S 分支按
  `hart_id*2+is_smode` 偏移）。
- 全是 volatile 读写，无锁（单核中断路径）。

## 架构和配置差异

- 仅 RISC-V：`byteos.yaml` 只有 riscv64 平台配置包含 general-plic。LoongArch
  的 trap 分发对非定时器外部中断直接 `panic!("unknown interrupt")`，virtio
  完全靠轮询（见 [kvirtio](kvirtio.md)）。

## 修改指南与影响面

- PLIC 寄存器偏移或中断编号语义改动影响 RISC-V 全部设备中断（virtio-blk、
  virtio-net、串口），必须 QEMU rv 全量验证。
- 本驱动不影响 LoongArch 构建产物（不链接，见 [build](../tooling/build.md) 的
  driver cfg 说明）。

## 验证入口

- 无独立测试脚本；随 [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)
  的 RISC-V 侧整体冒烟（设备中断路径）。

## 已知限制与证据

- 不适用：该包无已知故障条目；中断相关症状走
  [incidents.md](../../incidents.md) 分类。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- PLIC 驱动改动后确认 RISC-V 启动日志无中断注册失败，并跑一次 rv 聚焦用例。

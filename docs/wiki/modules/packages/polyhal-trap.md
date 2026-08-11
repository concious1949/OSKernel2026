# polyhal-trap（跨架构 trap/中断入口）

跨架构 trap/中断入口与上下文：提供统一的 `TrapType`/`EscapeReason`/`TrapFrame`
抽象，按架构实现中断向量、内核/用户态上下文保存恢复、LoongArch 页表 refill
（`tlb_fill`）、FPU/LSX 使能等；通过 polyhal 的 `ph_ctor!` 构造函数机制在 CPU
初始化时自动安装。源码在
[kernel/crates/polyhal-trap](../../../../kernel/crates/polyhal-trap/)。

## 职责与边界

- 负责"从用户态/内核态陷入"的架构级细节，向上提供统一抽象；trap 后的业务分发
  由内核 `_interrupt_for_arch` 实现（本包声明、内核按 `export_name` 提供）。
- 不实现系统调用语义、不调度任务；只做上下文保存/恢复与架构差异隔离。
- 通过 workspace 的 `[patch.crates-io]` 替换 crates.io 上的 polyhal-trap 0.4.0。

## 源码布局与入口

- [lib.rs](../../../../kernel/crates/polyhal-trap/src/lib.rs)：`pub mod trap;
  pub mod trapframe;`（`#![feature(naked_functions, used_with_arg)]`）。
- [trap/mod.rs](../../../../kernel/crates/polyhal-trap/src/trap/mod.rs)：`TrapType`
  （Breakpoint/SysCall/Timer/Unknown/SupervisorExternal/三种 PageFault/
  IllegalInstruction/Irq）、`EscapeReason`、`extern "Rust" _interrupt_for_arch`、
  `ph_ctor!(TRAP_INIT, CtorType::Cpu, init)`；`define_arch_mods!` 按 cfg 生成
  架构子模块。
- [trap/riscv64.rs](../../../../kernel/crates/polyhal-trap/src/trap/riscv64.rs)：
  `init`（stvec/kernelvec、`sstatus::set_fs(FS::Clean)` 开 FPU、
  `polyhal::timer::init`）、`kernel_callback`、naked 汇编 `kernelvec`/`uservec`/
  `user_restore`、`run_user_task`、`run_user_task_forever`。
- [trap/loongarch64.rs](../../../../kernel/crates/polyhal-trap/src/trap/loongarch64.rs)：
  `user_vec`/`user_restore`/`trap_vector_base`/`tlb_fill`（naked）、`enable_irq`/
  `disable_irq`、`tlb_init`、`init`、`init_secondary`、`loongarch64_trap_handler`
  （SXD/FPU 使能、非对齐访存仿真 `unaligned::emulate_load_store_insn`）。
- [trapframe/mod.rs](../../../../kernel/crates/polyhal-trap/src/trapframe/mod.rs)：
  `TrapFrameArgs`（SEPC/RA/SP/RET/ARG0-2/TLS/SYSCALL）、`TRAPFRAME_SIZE`；
  [trapframe/riscv64.rs](../../../../kernel/crates/polyhal-trap/src/trapframe/riscv64.rs)
  `TrapFrame { x:[usize;32], sstatus, sepc, fsx:[usize;33] }`；
  [trapframe/loongarch64.rs](../../../../kernel/crates/polyhal-trap/src/trapframe/loongarch64.rs)
  `TrapFrame { regs:[usize;32], prmd, era, vr:[u128;32], fcc, fcsr }`。

## 依赖与调用关系

- 依赖：`polyhal 0.4.0`、`polyhal-macro 0.4.0`、`bitflags`、`log`；架构条件依赖：
  riscv64 → `riscv`，loongarch64 → `loongArch64`，aarch64 → `aarch64-cpu`/
  `tock-registers`，x86_64 → `multiboot`/`raw-cpuid`/`x86`/`x86_64`。
- 调用方：`kernel/src/main.rs`（使用 `TrapType`、`TrapFrame`、`TrapFrameArgs`，
  `#[export_name = "_interrupt_for_arch"]` 实现钩子，`trap::init_secondary()`）、
  `kernel/src/tasks/stack.rs`（构造 `TrapFrame::new()` 并设 SP/SEPC）、
  `tasks/task.rs`、`user/{mod,signal,entry}.rs`、`syscall/{sys,task,signal,
  types/signal}.rs`。
- `TRAP_INIT` 构造函数在每核启动时调用（CtorType::Cpu）。

## 关键数据结构与流程

- `TrapFrame`：架构特定的完整上下文；`TRAPFRAME_SIZE` 用于在栈上分配
  `user_restore` 所需的保存区。
- `TrapFrameArgs`：跨架构的语义参数槽，索引映射随架构不同（RV 的 SYSCALL 在
  x17，LA 在 r11），是 syscall 层不感知架构的桥梁。
- 流程：`run_user_task` → `user_restore(cx)` 进入用户态；trap 后架构 handler 转
  `TrapType` 调 `_interrupt_for_arch`（内核分发到 syscall/irq/调度）；返回
  `EscapeReason`。
- LoongArch 特有：硬件 TLB refill 入口 `tlb_fill`（`tlb_init` 安装）与
  `init_secondary`（次核仅开本地 timer 中断）。

## 不变量与并发

- trap 上下文由裸汇编保存/恢复，`TrapFrame` 布局与各架构汇编宏强耦合
  （`TRAPFRAME_SIZE` 用于栈上分配），修改布局必须同步对应汇编。
- `_interrupt_for_arch` 由内核按 `export_name` 提供，缺失则链接失败。
- 中断处理期间内核自担 IRQ 开关：LA 用 PRMD.PIE，RV 用 SIE。

## 架构和配置差异

- 显著差异：RV 是 sscratch/stvec 模式 + SAVE_GENERAL/FP_REGS 宏；LA 是 KSAVE
  槽位 + 硬件 TLB refill + 非对齐访存仿真 + SXD/FPD 首次使用使能重试。
- la64 版 `TrapFrame` 含 `vr:[u128;32]`（LSX 全上下文）；riscv64 版含
  `fsx:[usize;33]`（FCSR+F0-31）。
- aarch64/x86_64 版本存在但本仓库不使用。

## 修改指南与影响面

- 修改 `TrapFrame` 布局或 `TRAPFRAME_SIZE` 是高风险操作：必须同步
  `tasks/stack.rs` 的初始化与 user 侧汇编，并做双架构聚焦回归。
- 新增 TrapType 变体需要同步 `_interrupt_for_arch` 的匹配与
  [user-signal](../kernel/user-signal.md)/[syscalls](../kernel/syscalls.md) 的
  分发逻辑。

## 验证入口

- 无独立测试；通过 QEMU harness 验证（启动、trap 往返、信号与 syscall 行为）：
  [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)、
  [run-siginfo-test-rv.sh](../../../../harness/final-2026/run-siginfo-test-rv.sh) 等
  siginfo/fp-context 相关 runner（清单见 [harness-final-2026](../tooling/harness-final-2026.md)）。

## 已知限制与证据

- 不适用：该包无独立故障条目；与 trap 相关的用户/内核 fault 分类已在 C9
  关闭，见 [history.md](../../history.md) 与 [incidents.md](../../incidents.md)。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 每次改动先确认双架构都可编译（`make kernel-rv kernel-la`），再跑聚焦
  siginfo/fp 类用例。
- 架构汇编与 `TrapFrame` 布局联动修改后，检查
  [boot-trap](../kernel/boot-trap.md) 与 [user-signal](../kernel/user-signal.md)
  的描述是否需要更新。

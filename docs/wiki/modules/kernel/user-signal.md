# 用户信号（user-signal）

信号 ABI、信号帧构造与递送语义：从 syscall（sigaction/sigprocmask/kill/
sigtimedwait）到用户态信号帧与 restorer，以及阻塞 syscall 的 EINTR 打断。
核心源码 [kernel/kernel/src/user/signal.rs](../../../../kernel/kernel/src/user/signal.rs)、
[user/entry.rs](../../../../kernel/kernel/src/user/entry.rs) 与
[syscall/signal.rs](../../../../kernel/kernel/src/syscall/signal.rs)。

## 职责与边界

信号的用户态 ABI 面：sigaction 表维护、信号帧构造与递送、restorer 安装、屏蔽
集合，以及阻塞 syscall 的 EINTR 打断语义。不包含任务退出机制本身
（[tasks-process](tasks-process.md)），但通过 `exit_with_signal` 与之协作；
ABI 类型布局在 [libc-types](../packages/libc-types.md)。

## 源码布局与入口

- [user/signal.rs](../../../../kernel/kernel/src/user/signal.rs)：`handle_signal`、
  `SIGNAL_RESTORER_CODE`、`install_signal_restorer`。
- [user/entry.rs](../../../../kernel/kernel/src/user/entry.rs)：`entry_point`
  循环与 `pending_interrupt_signal`。
- [syscall/signal.rs](../../../../kernel/kernel/src/syscall/signal.rs)：
  sigaction/sigprocmask/sigtimedwait/sigsuspend。
- [syscall/types/signal.rs](../../../../kernel/kernel/src/syscall/types/signal.rs)：
  `SignalUserContext` 的 store/restore。

## 依赖与调用关系

- 依赖包：libc-types（`SigAction`/`SigSet`/`SignalNum`/`MContext`/`UContext`）、
  polyhal-trap（`TrapFrame` 上下文恢复）、executor（阻塞 Future 唤醒）、
  [tasks-process](tasks-process.md)（`exit_with_signal`/`pending_siginfo`）。
- 调用方：syscall 分派（kill/tkill/sigreturn）、[memory](memory.md)（页故障
  失败挂 `pending_siginfo`）、[syscalls](syscalls.md)（EINTR 返回值）。

## 关键数据结构与流程

核心结构即下方各节：`sigaction` 表与屏蔽集合、`rt_sigframe` 布局、递送流程
与 EINTR 语义。修改信号帧前先核对 glibc/musl 的 rt_sigframe 布局
（[libc-types](../packages/libc-types.md) 的 MUSL 对齐契约）。

## 信号模型

- 每进程 `sigaction:[SigAction;65]`（PCB 内）；`SigSet`/`SigMaskHow` 在
  [libc-types](../packages/libc-types.md)（const 方法 insert/remove/has/
  pop_one/handle）。
- `SignalNum` 用 `num_enum` TryFromPrimitive；`pending_siginfo` 挂在任务上
  （页故障等异常路径填 si_code/si_addr）。
- syscall 侧：`sys_sigaction`（拒 KILL/STOP）、`sys_sigprocmask`、
  `sys_sigtimedwait`（`WaitSignal` Future）、`sys_sigsuspend`、`sys_tkill/kill`、
  `sys_sigreturn`。

## 递送流程（handle_signal）

1. SIG_IGN → 忽略；CANCEL/SEGV/ILL 默认 → 退出（`exit_with_signal`）。
2. 否则在用户栈搭 `rt_sigframe`：siginfo@sp + `SignalUserContext`@sp+
   SIGINFO_BYTES + restorer。
3. `SIGNAL_RESTORER_CODE` 按架构（riscv64 `li a7,139; ecall`；loongarch64
   `li.w $a7,139; syscall 0`）；RV 用 `SA_RESTORER=0x0400_0000` + `fence.i`；
   `sigaction.restorer` 优先于内置 restorer。
4. 处理 `SA_NODEFER`/`SA_SIGINFO` 语义。
5. 信号帧与 `sigreturn` 的上下文恢复用 `SignalUserContext(UContext)` 的
   store/restore/sig_mask（每架构一份，[libc-types](../packages/libc-types.md)
   的 `MContext`/`UContext`）。

## 阻塞 syscall 的打断语义（entry.rs）

- `UserTaskContainer::entry_point` 循环：`check_timer` → `check_signal` →
  `future::or(handle_syscall, 信号轮询)`。
- `pending_interrupt_signal`：未屏蔽且有实际动作的信号才以 EINTR 打断阻塞
  syscall；默认 SIGCHLD 不打断。
- `Interrupted` → 置 `-EINTR`；syscall 侧可恢复（如 nanosleep 重新计算剩余
  时间）。

## 与 exec/页故障的关系

- exec 时 `reset_sigaction_table` 防陈旧 handler（[tasks-process](tasks-process.md)）。
- 页故障修复失败挂 `pending_siginfo`（[memory](memory.md)）。

## 不变量与并发

- 信号递送发生在任务自身的执行上下文中（无跨任务竞争）；屏蔽集合读取与修改
  在 PCB Mutex 内。
- 信号帧布局与 `SignalUserContext` 的 ABI 对齐是硬契约（用户态 libc 依赖），
  修改必须双架构回归 siginfo/ppoll 类用例。

## 架构和配置差异

- `SIGNAL_RESTORER_CODE`（rv64 vs la64 汇编不同）；`SA_RESTORER` 与 `fence.i`
  仅 RV；`SignalUserContext` store/restore 每架构一份（含 x86_64，本仓库不用）。

## 修改指南与影响面

- 信号 ABI 改动影响全部 glibc 用例：先 siginfo/ppoll/fp 聚焦，再 CAgent 双架构。
- 新增默认动作或恢复语义时核对 libc（musl/glibc）的 rt_sigframe 布局。

## 验证入口

- siginfo/fp-context/signal-ppoll 聚焦 runner：
  [run-siginfo-test-rv.sh](../../../../harness/final-2026/run-siginfo-test-rv.sh)、
  [run-fp-context-la.sh](../../../../harness/final-2026/run-fp-context-la.sh)、
  [signal-ppoll-repro.c](../../../../harness/final-2026/signal-ppoll-repro.c)；
  CAgent 十例（glibc 信号语义）。

## 已知限制与证据

- C8（exec 后信号表复用问题）与 C9（fault 分类）已关闭（[history.md](../../history.md)）；
  相关 packet 记录在 [review_packets/README.md](../../../../review_packets/README.md)。
- RV SIGILL trap 参数（post-C11 fix1）：`IllegalInstruction` 的 `addr` 统一
  为 `sepc`（此前是 stval 指令位，例如 `.word 0xffffffff` 会以
  `0xffffffff` 作为地址进入本路径，导致 siginfo `si_addr` 错误；修复后
  `[SIGILL] @ 0x20000b46` 且 siginfo 正确）。修复经 RV sigill-test 8/8
  验证（binary `harness/final-2026/sigill-test-rv`，runner
  `run-sigill-test-rv.sh`）。一次运行中 custom-fault/blocked-fault 出现
  "retrapped forever" FAIL 且无任何 trap 记录，二次运行未复现——记为时序
  竞态、按 packet 决策回退，未叠加修复。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 信号帧或 restorer 变化同步更新本页与 [libc-types](../packages/libc-types.md)
  的信号小节、[polyhal-trap](../packages/polyhal-trap.md) 的 TrapFrame 说明。

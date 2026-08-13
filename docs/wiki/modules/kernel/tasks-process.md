# 任务与进程（tasks-process）

用户任务生命周期：`UserTask` 创建、exec/ELF 加载、clone/fork、exit/wait 与
initproc 测试组流程。入口源码 [kernel/kernel/src/tasks/](../../../../kernel/kernel/src/tasks/)；
调度机制见 [executor](../packages/executor.md)，地址空间见 [memory](memory.md)。

## 职责与边界

用户任务的全生命周期：创建（exec）、复制（clone/fork）、退出与等待，以及
initproc 对测试组的编排。不包含调度循环（[executor](../packages/executor.md)）
与地址空间细节（[memory](memory.md)），但通过 `AsyncTask` trait 与页表切换
与它们交互。

## 源码布局与入口

- [task.rs](../../../../kernel/kernel/src/tasks/task.rs)：`UserTask`/PCB/TCB 与
  生命周期方法（`cow_fork`/`thread_clone`/`thread_exit`/`exit_with_signal`）。
- [exec.rs](../../../../kernel/kernel/src/tasks/exec.rs) 与
  [elf.rs](../../../../kernel/kernel/src/tasks/elf.rs)：exec 与 ELF 加载。
- [initproc.rs](../../../../kernel/kernel/src/tasks/initproc.rs)：测试组流程。
- [filetable.rs](../../../../kernel/kernel/src/tasks/filetable.rs)（fd 表）、
  [shm.rs](../../../../kernel/kernel/src/tasks/shm.rs)（System V shm）、
  [stack.rs](../../../../kernel/kernel/src/tasks/stack.rs)（初始栈）、
  [async_ops.rs](../../../../kernel/kernel/src/tasks/async_ops.rs)（等待原语）。
- 入口函数：`tasks::init()`/`run_tasks()`/`add_user_task_with_cwd`/
  `current_user_task()`（[mod.rs](../../../../kernel/kernel/src/tasks/mod.rs)）。

## 依赖与调用关系

- 依赖包：executor（spawn/`AsyncTask`）、polyhal-trap（`TrapFrame`）、
  libc-types（CloneFlags 等）、[fs](../packages/fs.md)（exec 的路径与
  close_cloexec）、[runtime](../packages/runtime.md)（帧）、
  [sync](../packages/sync.md)（锁）。
- 调用方：syscall/task.rs（exec/clone/wait4/futex）、syscall/signal.rs
  （信号默认动作）、initproc 的组编排（[lifecycle-watchdog](lifecycle-watchdog.md)）。
- 被 executor 回调：`AsyncTask` 的 `before_run`/`try_acquire_execution`/
  `exit`/`exit_code`。

## 关键数据结构与流程

核心结构与流程即下方各节：`UserTask`/PCB 结构、exec 加载链、clone/fork 分支、
exit/wait 链与 initproc 组流程。修改生命周期语义时先读
[executor](../packages/executor.md) 的 `run_ready_task` 退出顺序。

## 任务模型

- `UserTask`（[task.rs](../../../../kernel/kernel/src/tasks/task.rs)）：
  `task_id`/`process_id`/`page_table`/`pcb: Arc<Mutex<ProcessControlBlock>>`/
  `parent: RwLock<Weak>`/`tcb: RwLock<ThreadControlBlock>`/`execution_token`/
  `wall_deadline_ns`。
- PCB 含 memset（地址空间）、fd_table、credentials、`sigaction:[SigAction;65]`、
  futex_table、shms、`timer:[ProcessTimer;3]`、threads、exit_code。
- 实现 `AsyncTask`（executor trait）：`before_run` = `check_wall_deadline` +
  `page_table.change()`；`try_acquire_execution`/`release_execution` 用
  `execution_token` 原子 CAS（防同一任务双核并发执行）。
- 创建路径：`tasks::add_user_task_with_cwd` → `exec_with_process` →
  `thread::spawn(task, user_entry())`（[executor](../packages/executor.md) 的
  `thread::spawn`）。

## Exec / ELF 加载（exec.rs + elf.rs）

- `exec_with_process` → `exec_with_process_inner`：路径解析
  （`resolve_program`/`resolve_interpreter`/`resolve_busybox` + busybox applet
  表）、shebang（`read_shebang`，`MAX_INTERP_RECURSION=4`）。
- `ExecStaging` 暂存帧（`FrameReleaseClass::ExecStaging`，Drop 时不清零直接
  `release_without_clear`）。
- PT_INTERP 双 ELF 映射（`collect_load_info` → `load_segments_from_buffer`）：
  main 基址 `USER_DYN_ADDR`（0x2000_0000），loader 基址 `USER_LDR_ADDR`
  （0x4000_0000）；auxv 填 AT_ENTRY/AT_PHDR/AT_BASE。
- 静态 PIE `.rela.dyn` RELATIVE 重定位收集与施加
  （`collect_relative_relocations`/`apply_relative_relocations`，含
  R_*_RELATIVE/R_RISCV_64）。
- exec 收尾：`close_cloexec_fds`、`reset_sigaction_table`（防陈旧 handler）、
  `memset.clear()` + `page_table.restore()`（顺序敏感）。

## Clone / Fork（syscall/task.rs + task.rs）

- `CLONE_THREAD` → `thread_clone`（同地址空间新线程）；否则 `cow_fork`：
  父页去 W 权限，子页 COW（首次写触发
  [memory](memory.md) 的 `user_cow_int`）。
- 支持 clear/set child tid、tls、stack 参数。
- x86_64 另有 `sys_fork`（本仓库不使用）。

## Exit / Wait

- `sys_exit`/`sys_exit_group` → `thread_exit`/`finish_process_exit`/
  `exit_with_signal`；退出码经 executor 的 `exit_code` 流程先退出再丢弃 future
  （[executor](../packages/executor.md) 的 `run_ready_task`）。
- C13 teardown 竞态（2026-08-12）：`kill_all_tasks` 曾对另一核正在轮询（
  mid-poll）的任务直接走完整退出路径释放帧，导致复用帧的 allocator 元数据
  损坏（RV buddy `clear_used` panic、读回垃圾）。修复：`kill_all_tasks` 对
  持有 execution token 的任务跳过 `exit`（`try_acquire_execution` 失败 →
  continue，drain 下一轮在任务空闲后再安全退出；`exit` 本身保持 C245 完整
  清理语义，期间持有 token）。两阶段 exit 方案（exit 请求 + finalize 清理）
  曾实现后因与 cagent-sh wedge 相关而被回退。
- `sys_wait4` 用 `WaitPid` Future（[async_ops.rs](../../../../kernel/kernel/src/tasks/async_ops.rs)），
  `sys_waitid` 相关语义在 `syscall/task.rs`。
- 信号导致的退出经 [user-signal](user-signal.md) 的默认动作路径。

## Initproc 测试组流程（initproc.rs）

- `initproc()` 创建竞赛环境 init：发现测试脚本、按组运行用户程序、输出组标记
  （[lifecycle-watchdog](lifecycle-watchdog.md) 详述组预算/超时/隔离名单）。
- 完成或明确 fatal 条件后 `kill_all_tasks` + `shutdown()`。

## 不变量与并发

- PCB 用 `Arc<Mutex<...>>`（进程级串行化）；TCB 用 `RwLock`。
- `execution_token` 原子 CAS 保证同一任务单核执行；`page_table.change()` 在
  调度进入时切换页表（TLB epoch 见 [memory](memory.md)）。
- exec 的清理顺序（close_fds → reset_sigaction → clear/restore）有注释约束，
  修改时保持。

## 架构和配置差异

- clone 参数序在 syscall/mod.rs 有 LA 不同分支；fork 仅 x86_64。
- 动态链接器探针路径 `ld-linux-riscv64-lp64d.so.1` vs
  `ld-linux-loongarch-lp64d.so.1`（initproc.rs）。

## 修改指南与影响面

- exec/clone/wait 改动影响所有用户程序生命周期：先并发/退出聚焦用例
  （wait4-chain/wait4-concurrent/thread-tlb/smp-parallel），再双架构累计。
- 修改 sigaction 重置或 fd 清理顺序会破坏信号与 fd 语义，需
  [user-signal](user-signal.md) 用例回归。

## 验证入口

- [run-focused-regression.sh](../../../../harness/final-2026/run-focused-regression.sh)
  的 wait4-chain、wait4-concurrent、thread-tlb、smp-parallel 等用例。
- [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)
  （initproc 组流程与关机）。

## 已知限制与证据

- Executor panic 会影响任务退出路径（[incidents.md](../../incidents.md) 第一条）；
  C8（exec 后信号表复用）与 C9（fault 分类）为已关闭历史阶段
  （[history.md](../../history.md)）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 任务生命周期语义变化同步更新 [kernel](../packages/kernel.md) 包页与
  [modules/index.md](../index.md)。

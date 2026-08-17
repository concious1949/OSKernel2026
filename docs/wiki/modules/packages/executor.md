# executor（异步任务调度器）

内核异步任务调度器：单 FIFO 队列加全局 `DEFAULT_EXECUTOR`，用 `poll` 驱动所有
任务（含用户进程），处理任务退出、页表切换（`BOOT_PAGE`）与跨核 TLB 世代
（epoch）失效。源码在 [kernel/crates/executor](../../../../kernel/crates/executor/)。

## 职责与边界

- 提供 `spawn`/`spawn_blank` 入口与 `run()` 调度循环，区分内核 `BlankKernel`
  任务与用户任务。
- 只负责调度本身：任务内容（`AsyncTask` trait 的各方法）由内核任务层实现。
- 不做时钟管理、不做事件通知（`Waker` 是空实现，纯轮询调度）。

## 源码布局与入口

- [lib.rs](../../../../kernel/crates/executor/src/lib.rs)：`mod executor; mod ops;
  pub mod task; pub mod thread;`，重导出 `executor::*`、`ops::*`、`task::AsyncTask`；
  自带 `Select`/`select`/`Either`（两个 Future 竞速）。
- [executor.rs](../../../../kernel/crates/executor/src/executor.rs)：`TaskId`；全局
  `TASK_MAP`（`LazyInit<Mutex<HashMap<usize, Weak<dyn AsyncTask>>>>`）、
  `TASK_QUEUE`（`Mutex<VecDeque<AsyncTaskItem>>`，crate 私有）、`DEFAULT_EXECUTOR`、
  `TLB_EPOCH`/`TLB_EPOCH_SEEN`（16 槽）/`TLB_EPOCH_SEEN_SLOTS`、`BOOT_PAGE`；
  `Executor`（`cores`/`waker`/`inited`/`boot_hart`）与 `new`/`is_inited`/`init`/
  `spawn`/`run`；`run_ready_task`、`hlt_if_idle`；`Waker`（`wake_by_ref` 空实现）；
  `task_id_alloc`/`tid2task`/`release_task`/`purge_exited_user_tasks`/
  `diagnostic_snapshot`/`current_task`/`set_current_task`/`boot_page_table`；
  `tlb_epoch_bump`/`tlb_epoch_check`。
- [task.rs](../../../../kernel/crates/executor/src/task.rs)：`AsyncTask` trait
  （`get_task_id`/`before_run`/`get_task_type`/`exit`/`exit_code`/
  `try_acquire_execution`/`release_execution`）、`TaskType`
  （BlankKernel/Monolithic/Micro/Unikernel/RTOS/UserDefined）、`PinedFuture`、
  `AsyncTaskItem`、`BlankKernelTask`。C13 结论（2026-08-12）：`exit` 保持
  C245 完整清理语义；teardown 竞态由调用方解决——`kill_all_tasks` 对持有
  execution token（另一核正在轮询）的任务跳过 `exit`（见
  [lifecycle-watchdog](../kernel/lifecycle-watchdog.md)），绝不释放运行中
  任务的帧。
- [ops.rs](../../../../kernel/crates/executor/src/ops.rs)：`Yield` future 与
  `yield_now`。
- [thread.rs](../../../../kernel/crates/executor/src/thread.rs)：`spawn(task, future)`
  与 `spawn_blank(future)`（自动分配 `BlankKernelTask`）。

## 依赖与调用关系

- 第一方依赖：`polyhal`、`sync`；第三方：`log`、`downcast-rs`、`hashbrown`。
- 主要调用方：`kernel/src/tasks/mod.rs`（`DEFAULT_EXECUTOR.init(get_cpu_num())`、
  `thread::spawn_blank(initproc())`、`DEFAULT_EXECUTOR.run()`）、`kernel/src/main.rs`
  （`is_inited`、`tlb_epoch_check`、`current_task`）、`kernel/src/syscall/task.rs`
  （`thread::spawn(new_task.clone(), user_entry())` 创建用户任务）、
  `tasks/{task,stack,exec,memset}.rs`（`tlb_epoch_bump`）、`user/*`、
  `syscall/{signal,socket,time,sys,fd}.rs`、`stallprobe.rs`。

## 关键数据结构与流程

- `spawn`：任务插入 `TASK_MAP`（Weak 引用）+ `TASK_QUEUE` 队尾。
- `run()`：无限循环 `run_ready_task` + `hlt_if_idle`（队空时
  `polyhal::instruction::hlt()`）。纯轮询、无事件唤醒。
- `run_ready_task`：先 `tlb_epoch_check`；弹队首；`BlankKernel` 任务只在
  `boot_hart` 上运行；若有 `exit_code` 先 `task.exit(exit_code)`（C245：
  先完成退出再丢弃 future）并移出 `TASK_MAP`；`try_acquire_execution` 失败
  放回队尾；运行期间 `cores[hart_id()]` 持有任务；用户任务结束时
  `BOOT_PAGE.change()` 恢复内核页表。
- `purge_exited_user_tasks`：移除队列中 `exit_code` 已设置的任务（队中任务
  不处于执行中）。
- `tlb_epoch_bump`：本核立即 `TLB::flush_all` 并递增全局世代；其他核在调度边界
  `tlb_epoch_check` 时补刷。用户页表切换依赖此机制，见
  [memory](../kernel/memory.md)。

## 不变量与并发

- `TASK_QUEUE`/`cores`/`TASK_MAP` 用自旋 `Mutex` 保护；`inited`/`boot_hart` 用
  `AtomicBool`/`AtomicUsize`（SeqCst），次核在 `run()` 开头自旋等待 `inited`。
- `init(cores)` 必须在 `run()` 前调用且只调用一次（`LazyInit` 断言）。
- `current_task()` 在 executor 未初始化时 panic；调用方（如 main.rs）必须前置
  判断 `is_inited`。

## 架构和配置差异

- 无 `cfg(target_arch)` 差异；核号经 `polyhal::hart_id()` 抽象。

## 修改指南与影响面

- 调度算法改动影响全部用户任务与内核任务，必须从确定性失败案例开始，再做
  双架构累计验证（[AGENTS.md](../../../../AGENTS.md) 的起步规则）。
- 任务生命周期改动（退出、exec 后清理）会同时触碰 syscall/task.rs 与
  tasks/*，见 [tasks-process](../kernel/tasks-process.md)。

## 验证入口

- 无 crate 内单元测试；通过 QEMU harness 间接验证：
  [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)（整轮调度与
  关机）、[run-focused-regression.sh](../../../../harness/final-2026/run-focused-regression.sh)
  （并发/退出语义）。

## 已知限制与证据

- 已知 `current_task()` 对 `None` unwrap panic：RISC-V 某后续测试组触发，
  记录位置为 `executor.rs:328`（行号可能随源码变化），见
  [incidents.md](../../incidents.md) 第一条。post-C11 调查（packet
  `review_packets/2026-08-11-post-c11-executor-slot/`）：已证明的触发源是
  RISC-V scause=2 分发用 `stval`（指令位）冒充地址，使内核态非法指令在
  stval 低于 `VIRT_ADDR_START` 时进入用户 SIGILL 路径，在空槽位上调
  `current_user_task()` unwrap panic（C7 packet 已证实的旧机制）。修复
  fix1 将 `IllegalInstruction` 参数统一为 `sepc`（与 LA 的 `era` 一致），
  该路径不再产生空槽位 panic。
- C15 2026-08-16 `182906Z` 的 `executor.rs:328` 空槽位 unwrap panic 已
  在 2026-08-17 **重新归因：探针自触发**——stallprobe 的 freeze probe 在
  定时器 IRQ 中调用 `current_task()`，冻结时空槽位直接 unwrap panic，
  **不是生产空槽位 panic 复现**；生产类至今未再复现（竞态），状态仍
  open。归因修正后 freeze probe 不再从 IRQ 路径调用 `current_task()`。
- 诊断基础设施：`TaskSlotSnapshot` + `current_task_slot_snapshot()`
  （无分配/非阻塞，`current_task()` 语义不变）；executor crate 的
  `execslotdiag` feature（由 kernel feature 传播）对 `current_task()`
  启用 `track_caller`，真实 unwrap panic 将打印调用点（调用链）；kernel
  feature `execslotdiag`（16 行限频 `[EXEC-SLOT-TRAP]`/`[EXEC-SLOT-MISS]`）
  已就绪，捕获到异常槽位后按 packet 决策表续修。
- 已关闭的 C10 executor 扫描/allocator liveness 工作属历史结论，见
  [history.md](../../history.md)。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 修改 `executor.rs` 后检查 `incidents.md` 中 panic 记录的行号引用是否需要更新
  （该页明确按错误签名而非行号定位）。
- 调度边界行为（epoch 检查点、退出顺序）变化时同步更新本页流程描述与
  [memory](../kernel/memory.md) 的 TLB 小节。

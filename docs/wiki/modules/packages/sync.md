# sync（同步原语基础库）

内核同步原语基础库：重新导出 `spin` crate 的锁类型，并实现一次性初始化容器
`LazyInit<T>`（带 panic 检查的 `static` 惰性初始化）。源码在
[kernel/crates/sync](../../../../kernel/crates/sync/)。

## 职责与边界

- 提供全仓库统一的锁类型与初始化容器；除 `LazyInit` 外不实现新原语。
- 不负责中断屏蔽：`spin::Mutex` 是自旋锁而非 IRQ-safe，IRQ-safe 由调用方
  （如 [runtime](runtime.md) 的堆分配器）自行关中断。
- 不实现信号量、条件变量等高级原语；内核使用 `Executor` 的轮询 + 阻塞 Future
  （见 [fs](fs.md) 的 `WaitBlockingRead/Write`）表达等待语义。

## 源码布局与入口

单文件 [lib.rs](../../../../kernel/crates/sync/src/lib.rs)：重导出
`spin::{Lazy, Mutex, MutexGuard, RwLock, RwLockReadGuard, RwLockUpgradableGuard,
RwLockWriteGuard}`；自有 `LazyInit<T>`：`new`/`init_by`/`is_init`/`try_get`/
`get_unchecked`(unsafe)/`get_mut_unchecked`(unsafe)，实现 `Deref`/`DerefMut`/
`Default`/`Debug`/`Drop`。

## 依赖与调用关系

- 无第一方依赖；第三方仅 `spin 0.9.8`（`mutex` feature）。
- 调用方是全仓库最广的（60+ 文件）：devices、executor、runtime 三个 crate，
  kernel/src 的 main/tasks/syscall/user/watchdog/diag/stallprobe/socket，以及
  filesystem 全部 7 个 crate 与 driver 全部 5 个 crate。

## 关键数据结构与流程

- `LazyInit<T>`：内核所有"只初始化一次"全局的基础（`DEVICE_TREE`、
  `DEFAULT_EXECUTOR.cores`、`TASK_MAP`、`BOOT_PAGE`、`MAIN_UART` 等）。
  内部为 `AtomicBool` + `UnsafeCell<MaybeUninit<T>>`：`init_by` 断言未初始化并以
  Release 存储；`is_init` Acquire 读；`try_get` 未初始化返回 None；`Deref` 在未
  初始化时 panic。
- `Mutex` 即 `spin::Mutex`（自旋，可重入性由调用方自己保证）。

## 不变量与并发

- `LazyInit` 有 `unsafe impl Send/Sync`（要求 `T: Send + Sync`）。
- `init_by` 只能调用一次（重复调用 panic）。
- `get_unchecked` 的契约：调用方必须保证已初始化（unsafe）。
- 自旋锁在单核忙等待时若与中断竞争可能死锁——这就是 [runtime](runtime.md) 在
  分配器上加 `irq_save` 的原因；新增全局锁时需同样评估中断上下文。

## 架构和配置差异

- 无 `cfg(target_arch)` 差异。

## 修改指南与影响面

- 改动会波及 60+ 调用方与全部子系统，先改语义再加回归，双架构验证。
- 新增原语（如读写锁的特定变体）时先确认 spin 0.9.8 是否已提供，避免重复实现。

## 验证入口

- 无独立测试；锁语义错误通常表现为启动挂死或 panic，通过 QEMU harness 观察：
  [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)（启动与整轮
  运行）、聚焦 runner（并发用例，清单见 [harness-final-2026](../tooling/harness-final-2026.md)）。

## 已知限制与证据

- 不适用：该包无已知故障条目；与锁相关的历史结论（C10 allocator liveness、
  lwext4 全局锁）见 [history.md](../../history.md) 与
  [incidents.md](../../incidents.md)。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 修改 `LazyInit` 的内存序或 `init_by` 断言后，检查所有"只初始化一次"全局的
  调用点是否需要同步更新（可用 `grep init_by kernel` 核对）。
- 文档注释是契约：`unsafe impl` 的要求变更时同步更新本页"不变量与并发"。

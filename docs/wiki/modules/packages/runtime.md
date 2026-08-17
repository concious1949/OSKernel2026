# runtime（内存管理运行时）

内核全局内存管理运行时：伙伴系统内核堆（`buddy_system_allocator`，带 IRQ 屏蔽
的全局分配器）和位图式页帧分配器（含 200ms 隔离期回收与 TLB 世代配合），并暴露
`FrameTracker` RAII 帧所有权。源码在 [kernel/crates/runtime](../../../../kernel/crates/runtime/)。

## 职责与边界

- 内核堆（`HEAP_ALLOCATOR`，全局分配器）与物理页帧分配（`FRAME_ALLOCATOR`）。
- 帧所有权通过 `FrameTracker` RAII 传递，按 `FrameReleaseClass` 分类回收。
- 只负责分配与回收，不解释页表；页表与地址空间在
  [memory](../kernel/memory.md)（tasks/memset.rs）与 polyhal 页表层。

## 源码布局与入口

- [lib.rs](../../../../kernel/crates/runtime/src/lib.rs)：`pub mod frame; pub mod
  heap;`，`pub fn init() { heap::init(); }`（只初始化堆，不初始化帧分配器）。
- [heap.rs](../../../../kernel/crates/runtime/src/heap.rs)：`HEAP`
  （`[u8; HEAP_SIZE]`，`#[link_section = ".bss.heap"]`）、`IrqSafeHeap(Mutex<Heap<30>>)`、
  `HEAP_ALLOCATOR`（`#[cfg_attr(target_os = "none", global_allocator)]`）、`init()`、
  `irq_save`/`irq_restore`；feature `c11diag` 下另有诊断模块。
- [frame.rs](../../../../kernel/crates/runtime/src/frame.rs)：`alignup`/`aligndown`、
  `FrameReleaseClass`（Unknown/UserMap/UserFault/ExecStaging/ReadBounce/
  WriteBounce/Ramfs/SharedMemory/Virtio）、`FrameTracker`、`FrameRegionMap`（位图 + `next_free_word` +
  65536 槽 `quarantine: VecDeque`）、`FrameAllocator`、`FRAME_ALLOCATOR`、
  `add_frame_map`、`init`、`frame_alloc`/`frame_alloc_much`/`frame_alloc_persist`
  (unsafe)/`frame_unalloc` (unsafe)/`get_free_pages`。
- [build.rs](../../../../kernel/crates/runtime/build.rs)：读 `HEAP_SIZE` 环境变量
  （默认 `0x1000_0000`，256 MiB）写入 OUT_DIR/consts.rs。

## 依赖与调用关系

- 第一方依赖：`polyhal`、`sync`；第三方：`buddy_system_allocator 0.9`、`log`、
  `bit_field`。
- 调用方：`kernel/src/main.rs`（`runtime::init()`；对 `get_mem_areas()` 每个区域
  `add_frame_map(start, start+size)`）、`syscall/mm.rs`、`syscall/sys.rs`
  （`get_free_pages()` 填 freeram）、`syscall/{fd,shm}.rs`、
  `tasks/{shm,memset,exec,task}.rs`、`user/mod.rs`、`filesystem/ramfs`、
  `crates/devices`（重导出 `frame_alloc` 等）。

## 关键数据结构与流程

- 初始化顺序：`runtime::init()`（堆）→ `add_frame_map`（帧区域）→
  `FRAME_ALLOCATOR` 就绪；`frame::init()` 未被调用方使用，仅作断言入口。
- `FrameRegionMap` 回收走 `quarantine` 延迟队列：释放帧先入队，`get_ticks()`/
  `get_freq()` 判断 200ms 窗口后由 `flush_quarantine` 在 alloc/dealloc 时顺带排空；
  队列满（65536 槽）则强制整队清空而非扩容（C10c 防堆碎片死锁）。
- `FrameTracker` 经 `Drop` 清页后回收到对应 region（UserMap/UserFault 免清）。
- 堆侧 `IrqSafeHeap` 每次 alloc/dealloc 先关中断再取锁（防定时器重入自旋死锁）。

## 不变量与并发

- `FRAME_ALLOCATOR` 用 `sync::Mutex`（自旋）；堆锁同样自旋但配 `irq_save`/
  `irq_restore` 关中断。
- `frame_alloc_persist`/`frame_unalloc` 为 unsafe 手动所有权接口，调用方必须自行
  保证配对与生命周期。
- `add_frame_map` 假设 `mm_start/mm_end` 为物理地址（`& !VIRT_ADDR_START` 只对
  直映射位有效）。

## 架构和配置差异

- 仅 [heap.rs](../../../../kernel/crates/runtime/src/heap.rs) 有差异：`irq_save`/
  `irq_restore` 两组内联汇编——LoongArch 用 CRMD CSR（`csrrd/csrwr 0x1`），其余
  目标用 RISC-V `sstatus` SIE。其他文件无 `cfg(target_arch)`。

## 修改指南与影响面

- 堆与帧分配是全局共享层：改动同时影响双架构和所有子系统（exec、mmap、ramfs、
  virtio DMA 缓冲等），必须双架构累计验证（[AGENTS.md](../../../../AGENTS.md)）。
- 回收延迟窗口（200ms）与 C10c 队列策略是防死锁设计，改动前先读
  [history.md](../../history.md) 的 C10 结论与 [PLAN.md](../../../../PLAN.md)。

## 验证入口

- 无 crate 内单元测试；通过 QEMU harness 间接验证：整轮运行（
  [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)）覆盖分配压力，
  storage-contract（[run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)）
  覆盖 mmap/回写路径。

## 已知限制与证据

- C10 executor 扫描/allocator liveness 工作已关闭（历史结论），当前无独立故障
  条目；分配相关异常按 [incidents.md](../../incidents.md) 的类别路由。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 修改回收窗口或 quarantine 策略后，在本页记录依据，并在
  [history.md](../../history.md) 的阶段结论处确认无冲突。
- `HEAP_SIZE` 默认值变化会影响产物大小契约，见
  [build](../tooling/build.md) 与 [verification.md](../../verification.md)。

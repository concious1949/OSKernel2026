# 内存（memory）

地址空间、页表、mmap/COW 与用户指针：内核如何管理用户虚拟内存，以及页故障
修复与跨核 TLB 失效。核心源码
[kernel/kernel/src/tasks/memset.rs](../../../../kernel/kernel/src/tasks/memset.rs)、
[kernel/kernel/src/user/mod.rs](../../../../kernel/kernel/src/user/mod.rs) 与
[user/entry.rs](../../../../kernel/kernel/src/user/entry.rs)；物理页来源在
[runtime](../packages/runtime.md)。

## 职责与边界

管理用户虚拟地址空间与页表：mmap 语义、COW/demand-page 页故障修复、内核访问
用户地址的指针校验，以及跨核 TLB 失效。不负责物理页分配本身
（[runtime](../packages/runtime.md)），也不解释 syscall ABI
（[syscalls](syscalls.md)），但为两者提供桥梁。

## 源码布局与入口

- [memset.rs](../../../../kernel/kernel/src/tasks/memset.rs)：`MemSet`/`MemArea`/
  `TrackerMap` 与映射操作（`sub_area`、Drop 写回）。
- [user/mod.rs](../../../../kernel/kernel/src/user/mod.rs)：`user_cow_int`
  页故障修复入口、`read_fault_csrs`。
- [user/entry.rs](../../../../kernel/kernel/src/user/entry.rs)：用户执行循环。
- [utils/useref.rs](../../../../kernel/kernel/src/utils/useref.rs)：`UserRef<T>`
  安全包装；[syscall/mod.rs](../../../../kernel/kernel/src/syscall/mod.rs)：
  `copy_from_user`/`copy_to_user`。
- [syscall/mm.rs](../../../../kernel/kernel/src/syscall/mm.rs)：brk/mmap/
  munmap/mprotect/msync/mincore。

## 依赖与调用关系

- 依赖包：polyhal（`PageTable`/`TLB`）、[runtime](../packages/runtime.md)
  （`frame_alloc`/`FrameReleaseClass`）、[executor](../packages/executor.md)
  （`tlb_epoch_bump`）、[sync](../packages/sync.md)。
- 调用方：syscall 全领域（用户指针拷贝）、[tasks-process](tasks-process.md)
  （exec 的地址空间重建、cow_fork）、[user-signal](user-signal.md)（信号帧在
  用户栈上构造）、[fs](../packages/fs.md)（MAP_SHARED 写回）。
- 被 trap 分发调用：页故障 → `user_cow_int`（[boot-trap](boot-trap.md)）。

## 关键数据结构与流程

核心结构即下方各节：`MemSet`/`MemArea` 布局、页表映射、COW/demand-page 修复
链、`UserRef` 契约与 TLB epoch 机制。修改映射语义前先读
[runtime](../packages/runtime.md) 的 quarantine 与 `FrameReleaseClass`。

## 地址空间结构（memset.rs）

- `MemSet`：`Vec<Vec<MemArea>>` 分块（`CHUNK_CAP`=256 KiB 每块、
  `CHUNK_SPINE_RESERVE`=65536），`alloc_chunk` 减半回退，抗 256 MiB 堆碎片；
  `unsorted: bool` 排序标记（C14：tail rule 置位，`sort_rebuild`/`new`/`clear`
  清位）。
- `MemArea { flags_mtype: u64（flags 0..10 | MemType 10..14）, mtrackers:
  TrackerMap, file_meta: Option<Box<FileAreaMeta>>, start, len }`。
- `MemType`：CodeSection/Stack/Mmap/Shared/ShareFile；`TrackerMap`：Empty/One/
  Many(BTreeMap) 内联小表。
- `sub_area`/`MemArea::sub`：munmap 分裂；**按 start 排序不变量**：探针
  （`partition_point`）与 walk 的提前 break 仅当列表按 start 有序时正确。C14
  起 `push` 用 tail rule 维护 `unsorted` 标记（append 起点低于旧尾即置位；
  已置位保持到重排），`sub_area` 入口先 `sort_rebuild` 再探针：
  逐块 `sort_unstable_by_key` + k-way merge 进 `alloc_chunk` 新固定容量块
  （输出块永不为空、绝不构建单个巨 Vec）。C14b（2026-08-15）修正 merge：
  原 min-head `swap_remove(0)` 会把块头换成块末元素，打乱块序导致输出带
  数千 inversion 却清 `unsorted` 标记（LA OJ-shape 第二 storm 根因，
  `[first-fault] vma-permission-denied` 命中陈旧 PROT_NONE VMA）；现改为
  取 max-tail `pop()`（O(1)、保序），末尾逆序块内与块序恢复升序。
  LA OJ rustc SIGSEGV storm 根因即 walk 在 in-order 区提前 break 未访问
  陈旧 PROT_NONE VMA。ShareFile 写回 `write_page`；TLB
  epoch bump（[executor](../packages/executor.md) 的 `tlb_epoch_bump`）。
- `Drop` 写回 MAP_SHARED 脏页。

## 页表与映射

- 页表由 polyhal 的 `PageTable` 管理；内核把物理页 `map_frames` 到用户虚拟
  地址（`FrameReleaseClass::UserMap`）。
- 用户地址常量（consts.rs）：`USER_DYN_ADDR`=0x2000_0000、
  `USER_LDR_ADDR`=0x4000_0000、`USER_STACK_TOP`=0x8000_0000、
  `USER_STACK_INIT_SIZE`=0x20000。
- 初始栈与 argv/envp/auxv 推入在 [stack.rs](../../../../kernel/kernel/src/tasks/stack.rs)
  （AT_BASE/AT_ENTRY/AT_PHDR/AT_PLATFORM 等，SEPC=loader_pc）。

## 页故障修复（COW / demand-page）

- `user_cow_int`（user/mod.rs）处理 store/load/instruction 页故障：
  `resolve_cow_write`（COW：分配新帧复制后恢复 W 权限）与
  `resolve_user_read`（demand-page）。
- 修复失败：记录 `[SIGSEGV]`、挂 `pending_siginfo`、SIG_DFL 则
  `exit_with_signal`（[user-signal](user-signal.md)）。
- LoongArch 有 `TLB::flush_vaddr`+`flush_user`（LA 软件 TLB 需要在指令级冲刷），
  RV 走 `tlb_epoch_bump`/`tlb_flush_all`。

## 内核访问用户地址

- `UserRef<T>`（utils/useref.rs）：内核在 SUM 位下直解引用用户地址，缺页由
  `fixup_kernel_fault` 兜底；VMA 不存在或非 U 权限则 `supervisor_fault_fatal`。
- `copy_from_user`/`copy_to_user`（syscall/mod.rs）：逐页 `page_table.translate`
  校验 `MappingFlags::U/W`，见 [syscalls](syscalls.md)。

## 系统调用入口（syscall/mm.rs）

- `sys_brk`、`sys_mmap`（约 250 行：`map_frames` + `MemType`）、`sys_munmap`、
  `sys_mprotect`、`sys_msync`（ShareFile 写回 + 全 blk `flush()`）、
  `sys_mincore`。

## TLB 世代（epoch）机制

- 用户页表切换时 `tlb_epoch_bump`：本核立即 `TLB::flush_all` 并递增全局世代；
  其他核在调度边界 `tlb_epoch_check` 补刷（16 槽 seen 数组，
  [executor](../packages/executor.md)）。
- 该机制是 SMP 下地址空间切换正确性的关键（thread-tlb 聚焦用例覆盖）。

## 不变量与并发

- 地址空间在 PCB 的 Mutex 保护内修改；跨任务共享的页（COW 父/子）靠 W 权限
  位保证单写者。
- `frame_alloc_persist` 的页表帧永不回收（`PageAllocImpl`）。
- 200ms quarantine 回收窗口影响用户帧释放时延
  （[runtime](../packages/runtime.md)）。

## 架构和配置差异

- LA：`read_fault_csrs`（ESTAT/ERA/BADV）读故障地址 + 指令级 TLB 冲刷；RV：
  经 polyhal 的 scause/stval + epoch 机制。
- LA 直映射窗口（`paddr|VIRT_ADDR_START`）别名陷阱见
  [kvirtio](../packages/kvirtio.md) 的 C244 注释。

## 修改指南与影响面

- mmap/COW/页故障修复改动影响全部用户程序：先 mmap/msync 聚焦用例与
  thread-tlb，再双架构累计。
- `MemSet` 分块策略（CHUNK_CAP/SPINE_RESERVE）与 256 MiB 堆碎片相关，改动前
  读 [history.md](../../history.md) 的 C10 结论；C14 `sort_rebuild` 同样只用
  `alloc_chunk` 固定容量块，仅在不排序 append 后触发（C10 fragment storm
  全为升序 append，tail rule 不置位，快速路径零开销），开销 O(K) 每 area
  （K=块数，实际触发场景列表远小于 C10 storm 规模）。

## 验证入口

- storage-contract（mmap 语义：[run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)）、
  [thread-tlb-repro.sh](../../../../harness/final-2026/thread-tlb-repro.sh)
  （TLB/地址空间切换）、siginfo/fp 用例（故障路径）。

## 已知限制与证据

- 不适用：该包无独立故障条目；C9（用户/内核 fault 分类与可恢复 fixup）已关闭，
  C10（allocator liveness）已关闭，见 [history.md](../../history.md)。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 地址常量或映射语义变化同步更新 [stack.rs](../../../../kernel/kernel/src/tasks/stack.rs)
  相关描述与 [architecture.md](../../architecture.md) 的内存小节。

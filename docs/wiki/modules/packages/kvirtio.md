# kvirtio（virtio 设备驱动）

virtio 家族驱动：块、网络、输入三类设备。RISC-V 走 FDT `"virtio,mmio"` 的 MMIO
transport；x86_64/LoongArch 走 PCI（ECAM）transport。QEMU rv/la 平台的根文件
系统块设备、网络与输入都在这里。源码在
[kernel/driver/kvirtio](../../../../kernel/driver/kvirtio/)。

## 职责与边界

- 只实现 virtio 协议层（transport 发现、queue、DMA/bounce、flush），通过
  `devices` 的 `BlkDriver`/`NetDriver`/`InputDriver` trait 向上提供服务。
- 不解释文件系统语义（块设备语义在 [ext4fs](ext4fs.md)/[fs](fs.md)）。
- 无中断驱动的轮询设备：`try_handle_interrupt` 默认 false（PLIC 的 external
  trap 处理除外，见 [general-plic](general-plic.md)）。

## 源码布局与入口

- [lib.rs](../../../../kernel/driver/kvirtio/src/lib.rs)：`init_mmio(node)`
  （`MmioTransport::new` 于 `VIRT_ADDR_START+reg`，按 `device_type()` 分发）；
  `enumerate_pci(mmconfig_base)`（`PciRoot::<MmioCam>`，`enumerate_bus(0)`，
  `set_command(IO|MEMORY|BUS_MASTER)`，`PciTransport::new`）；`virtio_device_probe`
  （Block/Network，直接 `ALL_DEVICES.lock().add_device`）；`dump_bar_contents`
  （LoongArch 下 `PCI_RANGES` 静态 `(0x4000_0000, 0x2_0000)` 给 0 地址 BAR
  分配）。`driver_define!`：非 x86/LA → `("virtio,mmio", init_mmio)`；
  x86_64 → `enumerate_pci(0xB000_0000|VIRT_ADDR_START)`；loongarch64 →
  `enumerate_pci(0x2000_0000|VIRT_ADDR_START)`。
- [virtio_blk.rs](../../../../kernel/driver/kvirtio/src/virtio_blk.rs)：
  `VirtIOBlock<T: Transport>`（`inner: Mutex<VirtIOBlk<HalImpl,T>>`，
  `unsafe impl Sync/Send`），`BlkDriver::read_blocks/write_blocks/capacity/flush`；
  `dma_safe_slice(ptr,len)` 逐页校验物理连续（C11 修复：每页边界都要查，不能
  只看首尾）；`C239Bounce { frames: Vec<FrameTracker> }` 私有物理连续 bounce
  （`frame_alloc_much` + `FrameReleaseClass::Virtio`）；`fallback_chunk`（≤1 页、
  扇区对齐 512）；feature `c11diag` 的写序 hash 环（`WREC`/`WHEAD`，
  `record_slice/record_write/check_read/check_slice`）。
- [virtio_net.rs](../../../../kernel/driver/kvirtio/src/virtio_net.rs)：`VirtIONet`，
  `NetDriver::recv/send`（注意 `get_id()` 误返回 `"virtio-blk"`）。
- [virtio_input.rs](../../../../kernel/driver/kvirtio/src/virtio_input.rs)：
  `VirtIOInput`（InputDriver 三个方法全部 `todo!()`，仅初始化）。
- [virtio_impl.rs](../../../../kernel/driver/kvirtio/src/virtio_impl.rs)：`HalImpl`
  实现 `virtio_drivers::Hal`：`dma_alloc`（`frame_alloc_much` + tracker 存
  `VIRTIO_CONTAINER: Mutex<Vec<FrameTracker>>`）、`dma_dealloc`（按物理页范围
  retain）、`mmio_phys_to_virt`、`share`（`virt_to_phys(...).unwrap_or(raw &
  !VIRTIO_ADDR_START)`）、`unshare` 空。

## 依赖与调用关系

- 依赖：`devices`、`polyhal`（workspace）、`virtio-drivers = "0.8"`（rcore-os，
  离线 vendored）、`log`；feature `c11diag`。
- 调用方：RISC-V 经 FDT `try_to_add_device`；LA/x86 经 `prepare_drivers()` 直接入
  `ALL_DEVICES`。块读写链：ext4fs（`get_blk_device` → `read_blocks/write_blocks`）
  → 内核 syscall（`sys_read` 读路径有 `SYS_READ_BOUNCE_PAGES=64` 页物理连续
  bounce；`sys_msync`；`sys_sync` 对 `get_blk_devices()` 逐个 `flush()`）。
- flush 链：`sys_fsync` → `fs::file::File::flush` → `Ext4FileSystem::flush`
  （`file_cache_flush()` + `dev.flush()`）→ `VirtIOBlock::flush` →
  `VirtIOBlk::flush`（VIRTIO_BLK_T_FLUSH）。

## 关键数据结构与流程

- transport 发现（FDT MMIO vs PCI ECAM 枚举）→ `virtio_blk::init`。
- 读写：先判 `dma_safe_slice`（物理连续则直 DMA），否则 `C239Bounce` 单块
  bounce，再不行按页扇区对齐分块；读一律走 bounce 后 `tlb_flush_all()` 再拷回；
  每次 `self.inner.lock()` 串行化 VirtIOBlk。

## 不变量与并发

- 所有设备共享 `Mutex<VirtIOBlk>`；`unsafe impl Send+Sync`（内部 Mutex 保护）。
- DMA 要求物理连续：`dma_safe_slice` 逐页检查、`C239Bounce` 保证 bounce 连续；
  分块时**禁止**对调用方非连续 buffer 直 DMA（`panic!` 而非降级，C239 语义）。
- `share` 用 `virt_to_phys`；LA 直映射窗口 `paddr|VIRT_ADDR_START` 直接返回
  （C244 注释说明低 39 位别名陷阱）。
- 无中断驱动，纯同步轮询。

## 架构和配置差异

- RISC-V：MMIO transport + FDT compatible `"virtio,mmio"` + PLIC 中断注册。
- LoongArch/x86_64：PCI（LA ECAM 基址 0x2000_0000，x86 0xB000_0000）；BarInfo
  为 0 时 LA 从 `PCI_RANGES`（0x4000_0000 起）分配并 `set_bar_64`；完成后直入
  `ALL_DEVICES` 绕过 FDT；LA 上 `VirtIOInput` 分支被注释掉。

## 修改指南与影响面

- 块读写路径的改动落在存储契约上：先
  [run-dma-bounce-la.sh](../../../../harness/final-2026/run-dma-bounce-la.sh)（C239/C242
  合约回归）与 [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)
  聚焦，再双架构累计。
- bounce 策略（页数、释放时机）影响 DMA 路径内存与 C11 诊断插桩的一致性。

## 验证入口

- [run-dma-bounce-la.sh](../../../../harness/final-2026/run-dma-bounce-la.sh) +
  [dma-bounce-test.c](../../../../harness/final-2026/dma-bounce-test.c)（故意构造物理
  散布缓冲，验证 256 KiB 大读写/跨页非对齐/guard 页不被写坏）。
- [run-c11-repro-rv.sh](../../../../harness/final-2026/run-c11-repro-rv.sh)（RV 上
  c11diag 短复现，验证写读 hash 环）、[run-io-stress-la.sh](../../../../harness/final-2026/run-io-stress-la.sh)。

## 已知限制与证据

- C11 diag1 在插桩范围内未发现 DMA 连续性误判、bounce buffer mutation 或设备
  readback mismatch，DMA/device 层在已插桩范围内被排除（
  [incidents.md](../../incidents.md) 的 Libcore corruption 条目）。
- `VirtIONet::get_id()` 误返回 `"virtio-blk"`、`VirtIOInput` 未实现：已知技术债。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 修改 DMA/bounce/flush 后运行 dma-bounce 与 storage-contract 双架构聚焦，并把
  结果回链到 [PLAN.md](../../../../PLAN.md)。
- C11 诊断结论变化时先改 packet，再更新本页与 [ext4fs](ext4fs.md)。

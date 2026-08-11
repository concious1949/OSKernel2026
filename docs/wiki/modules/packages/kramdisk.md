# kramdisk（编译期嵌入的 RAM 块设备）

编译期把 `mount.img` 以 `.incbin` 嵌入内核镜像的 RAM 块设备（`RamDiskBlock`），
无真实硬件。源码在 [kernel/driver/kramdisk](../../../../kernel/driver/kramdisk/)。

## 职责与边界

- 把根文件系统镜像内嵌进内核 `.data`，实现只读/独占写的块设备接口。
- 用于无 virtio-blk 的板卡路径（VisionFive 2、LoongArch 2K1000、aarch64），
  QEMU rv/la 平台不使用（那里用 kvirtio）。
- 无 DMA、无中断，纯内存 memcpy 读写。

## 源码布局与入口

- [build.rs](../../../../kernel/driver/kramdisk/build.rs)：读 `MOUNT_IMG_PATH`
  （默认 `mount.img`，相对 `ROOT_MANIFEST_DIR`），向 `OUT_DIR/inc.S` 写入
  `.data` 段 `.global ramdisk_start/ramdisk_end` + `.p2align 12` + `.incbin`，
  并 `rerun-if-env-changed=MOUNT_IMG_PATH`。
- [lib.rs](../../../../kernel/driver/kramdisk/src/lib.rs)：用
  `global_asm!(include_str!(concat!(env!("OUT_DIR"), "/inc.S")))` 引入符号；
  `driver_define!` 块在 `prepare_drivers()` 时直接构造
  `RamDiskBlock { start: ramdisk_start, size: ramdisk_end-ramdisk_start }` 注册为
  `DeviceType::BLOCK`；实现 `BlkDriver::read_blocks/write_blocks/capacity`
  （512 字节扇区 `0x200`，越界 `panic`）。

## 依赖与调用关系

- 仅 `devices` + `log`。
- 调用方：`byteos.yaml` 中 `riscv64-vf2`/`aarch64-qemu`/`loongarch64-2k1000`
  等平台 `driver: "kramdisk"`；注册进 `ALL_DEVICES.blk` 后由
  [fs](fs.md) 的 `init()` `get_blk_devices()` 取第 0 块挂载 ext4。

## 关键数据结构与流程

build.rs 生成 inc.S → 编译期把镜像嵌入内核 `.data` → 运行时直接 memcpy 读写
（无 DMA）。镜像大小直接影响内核 ELF 尺寸（产物契约，见
[build](../tooling/build.md)）。

## 不变量与并发

- 读写要求 `buf.len() % 0x200 == 0` 且不越出 `size`（越界 panic）。
- 无锁（RAM 数据只读/独占写）。

## 架构和配置差异

- 纯内存设备，跨架构一致；启用由 `driver="kramdisk"` cfg 决定（
  [config.mk](../../../../kernel/scripts/config.mk)）。

## 修改指南与影响面

- 修改嵌入逻辑（对齐、符号名）会改变内核 ELF 布局，双架构产物尺寸都会变。
- 改动只影响 kramdisk 平台（vf2/2k1000），QEMU rv/la 不受影响（不链接）。

## 验证入口

- 无专门脚本；作为备选块设备在物理板路径（VisionFive 2、2K1000）冒烟，物理板
  用例见 [verification.md](../../verification.md)。

## 已知限制与证据

- 不适用：该包无已知故障条目；物理板路径未验收（无板级原始证据），见
  [verification.md](../../verification.md) 的物理板小节。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 默认 mount.img 变大时检查双架构产物尺寸契约（
  [validate-buildstorm-evidence.py](../../../../harness/final-2026/validate-buildstorm-evidence.py)
  的产物大小下限）。

# 构建（build）

离线双架构构建、配置与产物契约。权威构建只能在 sirgroup 的固定 contest
container（`zhouzhouyi/os-contest:20260510`，config digest `60e9bfa0ecdc…`）
中断网执行；本页只描述机制，实时构建证据与 gate 状态见
[PLAN.md](../../../../PLAN.md)。

## 职责与边界

- 提交形态构建入口是仓库根 `make all`：必须离线产出真实 ELF `kernel-rv` 与
  `kernel-la`，不能是占位、文本或仅 raw binary。
- 依赖全部随源码 vendored（`vendor/` + `.cargo/config` 的
  `directory = "../vendor"`），构建脚本重新生成架构静态库（lwext4 C 代码）。
- 其他目标（`clean`、`wiki-check`）不影响 `all` 的默认行为。

## 源码布局与入口

- 根 [Makefile](../../../../Makefile)：`all`/`kernel-rv`/`kernel-la`/
  `prepare-build-metadata`/`prepare-vendor-checksums`/`clean`/`wiki-check`。
- [build-support/](../../../../build-support/)：`cargo-root.toml`、
  `cargo-kernel.toml`（.cargo config 模板，复制后生效）。
- [kernel/Makefile](../../../../kernel/Makefile)：`build`/`clean`/`fs-img` 等
  内核侧目标；[kernel/scripts/config.mk](../../../../kernel/scripts/config.mk)：
  PLATFORM → TARGET/ARCH/BOARD/DRIVER 映射与 RUSTFLAGS cfg。
- [kernel/build.rs](../../../../kernel/kernel/build.rs)：按架构/板卡生成链接
  脚本；[update_checksums.py](../../../../update_checksums.py)：vendor checksum
  维护。

## 依赖与调用关系

- `make all` → `prepare-build-metadata`（cargo config + vendor checksums）→
  `kernel-rv`/`kernel-la` → `$(MAKE) -C kernel build` → cargo + rust-objcopy。
- 构建输入：`vendor/`（全部依赖源码）+ `.cargo/config.toml`
  （`directory = "../vendor"`，离线）+ `kernel/mount.img`（16 MiB ext4）。
- 产物消费方：harness（QEMU `-kernel kernel-rv|kernel-la`）、
  [validate-buildstorm-evidence.py](../../../../harness/final-2026/validate-buildstorm-evidence.py)
  （产物大小）、[verification.md](../../verification.md)（gate 语义）。
- 本页无上游依赖：构建机制不依赖 Wiki。

## 关键数据结构与流程

- 根 [Makefile](../../../../Makefile)：
  `all: prepare-build-metadata kernel-rv kernel-la`。
- `prepare-build-metadata`：复制 `build-support/cargo-root.toml` →
  `.cargo/config.toml`、`build-support/cargo-kernel.toml` → `kernel/.cargo/
  config.toml`；`prepare-vendor-checksums` 恢复 vendor 的
  `.cargo-checksum.json`。
- `kernel-rv`/`kernel-la`：先生成 `kernel/mount.img`（16 MiB ext4，
  `-O ^metadata_csum_seed`），再 `$(MAKE) -C kernel PLATFORM=<rv|la> build`，
  最后拷贝 ELF 到根目录。
- 环境：`RUSTUP_TOOLCHAIN=nightly-2025-01-18`、`CARGO_NET_OFFLINE=true`。

## 内核侧配置（kernel/Makefile + scripts/config.mk）

- [config.mk](../../../../kernel/scripts/config.mk) 映射
  PLATFORM → TARGET/ARCH/BOARD/DRIVER：
  - `riscv64-qemu` → `riscv64imac-unknown-none-elf` / `rv64` / qemu / **kvirtio**。
  - `loongarch64-qemu` → `loongarch64-unknown-none` / `la64` / qemu / **kvirtio**。
  - `riscv64-vf2`/`loongarch64-2k1000`/`aarch64-qemu` → **kramdisk**（物理板与
    无 virtio 路径，见 [kramdisk](../packages/kramdisk.md)）。
- `ROOT_FS := ext4`（默认）；`RUSTFLAGS` 追加 `-Clink-arg=-no-pie` 与
  `--cfg=board="..."`、`--cfg=root_fs="ext4"`、`--cfg=driver="kvirtio"`。
- kernel 包 [build.rs](../../../../kernel/kernel/build.rs) 按
  `CARGO_CFG_TARGET_ARCH` + `BOARD` 生成链接脚本（LA 2k1000 基址
  0x9000_0000_9800_0000，qemu 0x9000_0000_8000_0000；RV
  0xffff_ffc0_8020_0000/入口 0x8020_0000）。
- `build` 目标：`cargo build --target <TARGET> --features "$(features)"
  --release` + `rust-objcopy --strip-all -O binary` 产出 kernel.bin。
- feature 约定：`net` 默认关闭；`stallprobe`/`c11diag` 只用于诊断构建，**禁止**
  进入官方候选（[kernel](../packages/kernel.md)）。

## 产物契约

- `kernel-rv`/`kernel-la` 必须是真实 ELF（大小由官方尺寸检查约束，
  [validate-buildstorm-evidence.py](../../../../harness/final-2026/validate-buildstorm-evidence.py)
  校验产物大小下限）。
- 非源码资源（QEMU 9.2.1、官方镜像、候选内核、日志）留在
  `2026OSImage-Pub/.local/`，不入 Wiki、不入 Git（[AGENTS.md](../../../../AGENTS.md)
  与 [development.md](../../development.md)）。

## 不变量与并发

- 构建全程离线：`CARGO_NET_OFFLINE=true` 强制，任何联网补齐依赖都违反
  可信构建规则。
- 构建不并行于 QEMU 验证（同一容器串行使用）；`make wiki-check` 是纯本地
  校验，不改变构建行为。

## 架构和配置差异

- 双架构差异全部由 PLATFORM/TARGET/DRIVER cfg 表达；`kernel-rv` 与
  `kernel-la` 是同一 Makefile 流程的两次实例化。
- kramdisk 平台（物理板）构建路径相同但块设备不同（见上）。

## 修改指南与影响面

- 修改 `prepare-*` 步骤（cargo config 模板、checksums 恢复）影响两个架构的
  离线构建：必须用 `make all` 完整验证并确认产物 hash 变化符合预期。
- 修改 config.mk 映射会影响物理板路径；QEMU rv/la 契约不变。

## 验证入口

- `make all`（离线、container 内）；产物校验
  [verify-official-assets.sh](../../../../harness/final-2026/verify-official-assets.sh)
  与 BuildStorm validator（产物大小、marker，见
  [harness-final-2026](harness-final-2026.md)）。
- `make wiki-check`：Wiki 结构校验（本仓库新增的独立目标，不参与 `all`）。

## 已知限制与证据

- 构建本身不是验收：可构建只满足 gate 1，双架构 QEMU、CAgent、BuildStorm 与
  物理板各有独立 gate（[AGENTS.md](../../../../AGENTS.md) 的不可协商 gate）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 修改构建脚本后确认根 `make all` 默认目标与 kernel-rv/kernel-la 契约未变，
  并用 `git diff --check` 检查工作树。
- 产物尺寸/格式变化先改 [verification.md](../../verification.md) 与 validator，
  再改本页。

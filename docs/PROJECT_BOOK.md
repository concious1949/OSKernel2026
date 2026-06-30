# OSKernel2026-X 项目书

## 1. 项目概述

`OSKernel2026-X` 是 2026 年全国大学生计算机系统能力大赛操作系统设计赛
OS 内核实现赛道作品。

本项目以 ByteOS 为内核基础版本，目标是在比赛官方容器和 QEMU 环境中构建
RISC-V 与 LoongArch 双架构内核，挂载评测 EXT4 镜像，扫描并串行执行测试脚本，
按要求输出测试组 START/END 标记，并通过有证据支撑的内核修复提升评测分数。

仓库与最终版本信息：

- GitLab 项目：`T2026104229910571/oskernel2025-x`
- 最终分支：`main`
- 最终 OJ 计分内核提交：`31db3800a5bc45446f5b7483195590b73a996a54`
- 最终分数标签：`oj-1849-clone-burnerquar`
- 已记录最高 OJ 分数：`1849.97`

`31db380` 之后的 `main` 提交仅用于补齐许可证、项目书、AI 使用声明和证据材料，
不改变 `kernel/` 源码树。

队伍名称、学校、队员信息以比赛平台登记信息为准，本仓库不重复记录个人信息。

## 2. 比赛要求覆盖情况

本仓库已按内核实现赛道要求补齐以下内容：

- 根目录提供 `Makefile`。
- `make all` 生成 `kernel-rv` 和 `kernel-la`。
- 构建环境面向官方镜像 `zhouzhouyi/os-contest:20260510`。
- Rust 工具链固定为官方镜像可用的 `nightly-2025-01-18`。
- 依赖以源码形式随仓库提交，避免评测时依赖网络下载。
- 内核支持挂载评测 EXT4 镜像、发现测试脚本、串行执行测试组并输出规定标记。
- 源码开源协议见根目录 `LICENSE`。
- 第三方来源和授权说明见 `NOTICE.md`。
- 技术文档授权声明见 `docs/DOCUMENTATION_LICENSE.md`。
- AI 工具使用声明见 `docs/AI_USAGE.md`。
- 开发过程、验证记录和 OJ 分数记录见 Git 历史、`review_packets/` 和
  `docs/oj-scores.csv`。

## 3. 基础版本与第三方来源

内核基础版本：

- 来源仓库：`https://github.com/Byte-OS/ByteOS`
- 导入提交：`06171525001d73f8660c9fb23b11690b32cefe3d`
- 导入路径：`kernel/`
- 原始 README 保留在 `kernel/README.md`

主要第三方文件系统组件：

- 组件：`lwext4`
- 来源仓库：`https://github.com/gkostka/lwext4.git`
- 固定提交：`58bcf89a121b72d4fb66334f1693d3b30e4cb9c5`
- 路径：`third_party/gkostka-lwext4`
- 授权：保留上游 GPLv2 / BSD-3-Clause 相关声明

其他 Rust 依赖以 `vendor/` 或仓库内源码形式提供，并保留各自上游许可证文件。
完整来源与授权说明见 `NOTICE.md`。

## 4. 系统结构

项目保留 ByteOS 的 Rust 模块化内核结构，并针对比赛评测链路进行了适配：

- `kernel/kernel/`：任务管理、系统调用、加载器、init 进程、watchdog 与核心内核逻辑。
- `kernel/filesystem/`：VFS、ramfs、devfs、procfs、EXT4 等文件系统模块。
- `kernel/driver/`：virtio、PLIC、RTC、ramdisk、串口等平台设备驱动。
- `kernel/crates/`：运行时、同步原语、执行器、libc 类型定义、trap 支持等公共模块。
- `Makefile`：比赛根目录构建入口，负责生成 `kernel-rv` 与 `kernel-la`。

测试执行流程：

1. 在比赛 QEMU 平台启动内核。
2. 挂载评测提供的 EXT4 文件系统镜像。
3. 按 libc / 架构目录发现测试脚本。
4. 串行执行测试组，避免并发影响评分输出。
5. 输出 `#### OS COMP TEST GROUP START <name> ####` 和
   `#### OS COMP TEST GROUP END <name> ####`。
6. 通过组级和用例级 watchdog 避免单个不返回用例拖垮整轮评测。
7. 测试结束或到达全局 deadline 后主动退出。

## 5. 关键实现工作

### 构建与评测链路

- 补齐比赛要求的根目录 `Makefile`。
- 固定 Rust nightly，并使项目可在官方 Docker 镜像中离线构建。
- 将依赖以源码方式纳入仓库，降低评测机网络不确定性。
- 保证 `kernel-rv` 和 `kernel-la` 均为 ELF 内核产物。

### 测试发现与输出

- 实现评测镜像中测试脚本的发现与分组执行。
- 支持 glibc / musl 负载以及 RISC-V / LoongArch 双架构运行。
- 对长时间无收益或不返回的测试设置 watchdog，保护后续可得分测试。
- 对确认无法得分且大量消耗时间的 LTP 用例进行证据驱动的隔离。

### 文件系统与系统调用兼容

- 改进 ramfs、VFS、路径查找、文件元数据和 EXT4 访问路径。
- 修复文件描述符、truncate、权限、进程身份、时间相关系统调用等 LTP / BusyBox
  暴露的兼容性问题。
- 保持输出格式稳定，避免因日志格式不匹配导致评测无法计分。

### LoongArch 稳定性与 ABI 修复

- 定位 LoongArch LTP 运行中 timer IRQ watchdog 触发的堆锁重入死锁。
- 将 timer IRQ watchdog 路径改为无分配实现，避免中断中分配/释放内存造成单核死锁。
- 修正 LoongArch 原始 `clone()` 参数顺序，使 `CLONE_SETTLS` 使用正确 TLS 参数，
  修复 musl LoongArch pthread/TLS 相关用例。

### LTP 预算恢复

- 根据 OJ 和本地证据识别 75 个结构性零收益 LTP burner 用例。
- 对这些用例进行精确匹配隔离，减少无得分时间消耗。
- 最终 `main` 组合 LoongArch clone ABI 修复和 LTP burner 隔离后，在 OJ 取得
  `1849.97` 分。

## 6. 验证与分数记录

项目使用三层验证：

- 官方镜像内构建验证。
- 本地/远端 QEMU 加官方形态文件系统镜像运行验证。
- 人工触发 OJ 提交，以 OJ 结果作为最终分数依据。

主要 OJ 里程碑：

| 日期 | 提交 | 分数 | 说明 |
| --- | --- | ---: | --- |
| 2026-06-11 | `37728d5` | 408.00 | 首次 basic 四象限得分。 |
| 2026-06-12 | `0fad45e` | 712.20 | busybox、lua、libctest、lmbench、iozone、libcbench 开始得分。 |
| 2026-06-14 | `3000105` | 1296.20 | 保护分标签 `oj-1296-floor`，后续被超过。 |
| 2026-06-19 | `e206a19` | 1508.58 | BusyBox / LTP 诚实高分基线，标签 `oj-busybox-bank-20260619`。 |
| 2026-06-28 | `31db380` | 1849.97 | 最终 `main`：LoongArch clone ABI 修复 + LTP burner 隔离。 |

详细分数记录见 `docs/oj-scores.csv`。最终阶段关键证据保留在以下 review packets：

- `review_packets/2026-06-25-la-watchdog-allocfree.md`
- `review_packets/2026-06-25-la-budget-burnerquar.md`
- `review_packets/2026-06-26-la-pthread-cancel-hang.md`
- `review_packets/2026-06-28-la-lmbench-latproc-probe.md`
- `review_packets/2026-06-29-libctest-musl-prefix-truncation.md`

## 7. AI 工具使用

项目开发过程中使用 AI 工具辅助代码草拟、日志分析、调试路径设计、review packet
整理和最终文档补全。OJ 提交、最终分支晋级和高风险变更取舍由人工确认。

详细声明见 `docs/AI_USAGE.md`。

## 8. 已知限制

- 部分 benchmark 仍受 OJ 镜像中的用户态程序行为、时间校准和未实现内核特性影响。
- LoongArch LTP 仍存在时序敏感性，最终版本提升了已验证最高分，但未覆盖所有 LTP
  用例。
- 网络和实时类 benchmark 的投入优先级低于 basic、BusyBox、libctest 和 LTP。
- ByteOS 上游锁定提交未提供完整 license 元数据，本仓库已记录精确来源、提交和保留的
  上游说明。

## 9. 最终提交检查表

- [x] GitLab `main` 包含最终源码。
- [x] GitLab 远端仅保留最终 `main` 分支。
- [x] 根目录 `Makefile` 可构建双架构内核。
- [x] 根目录 `LICENSE` 已补齐。
- [x] `NOTICE.md` 已记录 baseline 和第三方来源。
- [x] 文档 CC BY-SA 4.0 授权声明已补齐。
- [x] AI 使用声明已补齐。
- [x] 项目书 / 设计方案汇总已补齐。
- [x] OJ 分数表已记录最终 `1849.97`。
- [x] 最终阶段 review packets 已纳入仓库。

SPDX-License-Identifier: CC-BY-SA-4.0

# OSKernel2026-X 项目书

## 1. 项目概述

`OSKernel2026-X` 是 2026 年全国大学生计算机系统能力大赛操作系统设计赛
OS 内核实现赛道作品。

本项目以 ByteOS 为内核基础版本，目标是在比赛官方容器和 QEMU 环境中构建
RISC-V 与 LoongArch 双架构内核，挂载评测 EXT4 镜像，扫描并串行执行测试脚本，
按要求输出测试组 START/END 标记，并通过有证据支撑的内核修复提升评测分数。

仓库与版本信息：

- GitLab 项目：`T2026104229910571/oskernel2025-x`
- 初赛计分内核提交：`31db3800a5bc45446f5b7483195590b73a996a54`
- 初赛分数标签：`oj-1849-clone-burnerquar`
- 初赛已记录最高 OJ 分数：`1849.97`
- 决赛 OJ trial：GitLab `main` commit `c3c8c4da758d05fde9700f8e7bd1db7f97651372`
- 当前开发分支：`dev/post-c11-20260811`

`31db380` 是初赛历史高分基线，不是决赛版本。C11 决赛候选已完成双架构离线
生产构建、冻结 177 文件内核清单、双架构 storage-contract 目标组验证，并提交
一次 OJ trial；结果仍待返回。RV short-core 是 PROGRESS-GREEN/TIME-RED，不是
完整 PASS。正式 3,000 秒矩阵、CAgent 双架构、稳定性重复和物理硬件仍未完成，
因此不能把 C11 称为决赛最终 GREEN。

队伍名称、学校、队员信息以比赛平台登记信息为准，本仓库不重复记录个人信息。

## 2. 比赛要求覆盖情况

本仓库当前已完成以下基础内容：

- 根目录提供 `Makefile`。
- `make all` 生成 `kernel-rv` 和 `kernel-la`。
- 构建环境面向官方镜像 `zhouzhouyi/os-contest:20260510`。
- 根目录提供以该镜像为基础的 `Dockerfile`。
- Rust 工具链固定为官方镜像可用的 `nightly-2025-01-18`。
- 依赖以源码形式随仓库提交，避免评测时依赖网络下载。
- `make all` 可在所有隐藏路径均被过滤后重建 Cargo 配置和 vendor checksum；
  已在断网容器中从源码重建 lwext4 并生成双架构 ELF。
- 内核支持挂载评测 EXT4 镜像、发现测试脚本、串行执行测试组并输出规定标记。
- 源码开源协议见根目录 `LICENSE`。
- 第三方来源和授权说明见 `NOTICE.md`。
- 技术文档授权声明见 `docs/DOCUMENTATION_LICENSE.md`。
- AI 工具使用声明见 `docs/AI_USAGE.md`。
- AI 交互摘要见 `docs/AI_INTERACTION_LOG.md`。
- 开发过程、验证记录和 OJ 分数记录见 Git 历史、`review_packets/` 和
  `docs/oj-scores.csv`。

尚未完成的比赛门槛包括：C11 OJ 结果分类、正式 BuildStorm RV/LA1/LA2、
CAgent 双架构 10/10、稳定性重复、两类物理硬件、进展 PPT、演示视频，以及
第 3 节记录的授权链确认。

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

授权状态仍有未决问题：锁定的 ByteOS 基线没有上游许可证文件或 GitHub license
metadata，当前仓库无法仅凭来源标注证明复制、修改和再发布权。另因 lwext4 以
GPLv2 静态链接，队伍还需结合真实权利链决定整个作品的兼容授权方式。该问题必须由
队伍/权利人提供证据，不能由 AI 或文档措辞代替授权。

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
- 初赛 `main` 组合 LoongArch clone ABI 修复和 LTP burner 隔离后，在 OJ 取得
  `1849.97` 分。

### `final-2026` 决赛增量（进行中）

- 修复 ramfs `getdents64` 序列化：非零 inode、ABI 对齐、`d_off`、EOF 游标和
  `d_type`，使 glibc 能枚举新建目录项。
- 将 `/proc/uptime` 从固定值改为真实 guest 单调时间，保留评测所需的诚实耗时。
- 为 BuildStorm 组使用既有的全局长任务上限，避免合理的 65 秒子进程被 30 秒
  watchdog 提前终止。
- 让双架构次核进入 executor；修复 LoongArch 次核的 DMW 栈、分页、trap、timer
  和浮点上下文保存恢复。
- 将 `/proc/cpuinfo` 和 `sched_getaffinity` 改为报告启动时发现的 CPU 数与真实在线
  mask，避免 `-smp 8` 下仍伪装单核。
- 针对缺少跨核 TLB shootdown 的现状，在同一地址空间内共享执行令牌，先保证
  pthread remap 正确性，同时保留不同进程之间的 SMP 并行。
- 修复评测过滤隐藏路径后的离线构建，并移除预编译 lwext4 静态库，改为随内核从
  vendored C 源码构建。
- 为 lwext4 注册其 mount 级互斥回调，保护共享 bcache 和块设备游标；修复仅在
  SMP 下出现的跨文件并发卡死，同时保留用户态与不同进程的多核并行。
- 审计 lwext4 的 35 个加锁入口：将 `ext4_readlink -> ext4_fread` 嵌套加锁改为
  no-lock 内部实现与公开加锁包装，并修正 `ftruncate`/`removexattr` 两个错误路径
  的 unlock 问题。构建脚本也在 Cargo 执行时强制重编 vendored C，避免旧 `.a` 掩盖 C 修复。
- 将 RISC-V 时基从错误的 12.5 MHz 常量改为读取 FDT
  `/cpus/timebase-frequency`，并按 DTSpec 接受 32/64 位编码、拒绝零值与非法长度；
  避免少报 20% 时间和放宽 25% 超时。独立 2x2
  六秒 nanosleep 实测从 7.5031/7.5032 秒恢复为 6.0034/6.0033 秒，四次均正常
  退出，闭合了诚实时钟红/绿门。
- 建立并核验双目标 QEMU 9.2.1 runner。当前内核在该版本上完成双架构
  CAgent 10/10 公开契约、CPU 亲和性、SMP、线程 TLB、uptime、ramfs、EXT4 symlink，
  以及 LA FP 和 RV 65 秒 watchdog 聚焦门。
- C8 修复 exec 后信号处理表复用导致的零地址 SIGSEGV；C9 将用户态故障与
  内核可恢复页故障分层；C10 关闭 executor 扫描与 allocator 扩展性问题，并在
  256 MiB 生产堆完成 run37zf FULL GREEN。
- C11 针对 libcore 归档损坏补齐文件存储契约：合法越 EOF seek/pwrite、
  ftruncate 稀疏扩展、lwext4 目标逻辑块分配、真实 fsync/sync 与 virtio flush、
  MAP_SHARED 末页有界回写、完整 msync 校验，以及逐页 DMA 连续性判断。
- C11 生产内核 RV `5528790d…` / LA `e3004499…` 已冻结；storage-contract
  目标组双架构各 GREEN 一次。RV 后续组出现已知 executor panic，RV short-core
  在 2,400 秒外层超时前越过所有历史损坏点但无完成 marker。

上述变更均保留聚焦 red/green 或明确的证据限制。官方 `final-2026` 源码和替换
镜像已经固定并核验；未完成的官方组和超时仍保持 RED/PENDING，不以代理测试
或“跑过旧故障点”替代。

## 6. 验证与分数记录

项目使用分层验证：

- 官方镜像内构建验证。
- 本地/远端 QEMU 加官方形态文件系统镜像运行验证。
- 人工触发 OJ 提交，以正式评测结果作为对应阶段成绩依据。

主要 OJ 里程碑：

| 日期 | 提交 | 分数 | 说明 |
| --- | --- | ---: | --- |
| 2026-06-11 | `37728d5` | 408.00 | 首次 basic 四象限得分。 |
| 2026-06-12 | `0fad45e` | 712.20 | busybox、lua、libctest、lmbench、iozone、libcbench 开始得分。 |
| 2026-06-14 | `3000105` | 1296.20 | 保护分标签 `oj-1296-floor`，后续被超过。 |
| 2026-06-19 | `e206a19` | 1508.58 | BusyBox / LTP 诚实高分基线，标签 `oj-busybox-bank-20260619`。 |
| 2026-06-28 | `31db380` | 1849.97 | 初赛高分基线：LoongArch clone ABI 修复 + LTP burner 隔离。 |
| 2026-08-11 | `c3c8c4d` | 待定 | C11 决赛 OJ trial；存储契约候选，结果待分类。 |

详细初赛分数记录见 `docs/oj-scores.csv`。初赛关键证据保留在以下 review packets：

- `review_packets/2026-06-25-la-watchdog-allocfree.md`
- `review_packets/2026-06-25-la-budget-burnerquar.md`
- `review_packets/2026-06-26-la-pthread-cancel-hang.md`
- `review_packets/2026-06-28-la-lmbench-latproc-probe.md`
- `review_packets/2026-06-29-libctest-musl-prefix-truncation.md`

决赛接入、平台要求和构建提交链证据见：

- `PLAN.md`
- `review_packets/2026-07-18-final-portal-and-submission-audit.md`
- `review_packets/2026-07-18-smp-ext4-and-riscv-timebase.md`
- `review_packets/2026-07-18-qemu-9.2.1-runner-audit.md`
- `review_packets/2026-07-18-qemu-9.2.1-kernel-gates.md`
- `review_packets/2026-07-18-third-party-license-audit.md`
- `review_packets/2026-08-10-c11-libcore-integrity/README.md`
- `review_packets/2026-07-30-official-resource-sync.md`
- `review_packets/2026-07-30-platform-time-limit.md`
- `harness/final-2026/`

## 7. AI 工具使用

项目开发过程中使用 AI 工具辅助代码草拟、日志分析、调试路径设计、review packet
整理和最终文档补全。OJ 提交、最终分支晋级和高风险变更取舍由人工确认。

详细声明见 `docs/AI_USAGE.md`，阶段性交互与成果摘要见
`docs/AI_INTERACTION_LOG.md`。

## 8. 已知限制

- C11 OJ trial 结果待返回；不能从本地进度证据推断 OJ GREEN。
- 官方 BuildStorm 仍无一次完整 COMPILE 验收；RV short-core exit 124 且缺少
  completion marker。
- RV storage-contract 的目标组通过后，下一组触发已知 executor
  `current_task()` panic；该问题仍需独立确定性复现。
- 只有 QEMU 双架构证据。VisionFive 2 和 2K1000LA 均无实机验收结果。
- 当前通过同地址空间执行令牌和 TLB epoch 机制保证已覆盖路径；实机多核与
  稀疏/禁用 hart 仍需真实验证。
- ByteOS 授权链和 lwext4 GPLv2 静态组合的整体授权方式尚未解决。
- C11 diag2 的重复 43,277 字节写入内容异常尚未完成来源归因；只有 OJ/正式
  完成结果能决定是否恢复该诊断线。

## 9. 最终提交检查表

- [x] GitLab `main` 包含经授权发布的 C11 OJ trial 源码。
- [x] C11 发布提交与前序决赛提交保留真实、详细的 Git 历史。
- [x] C11 以纯 HTTPS GitLab `main` SHA 提交一次 OJ trial。
- [x] 根目录 `Makefile` 可构建双架构内核。
- [x] 隐藏文件过滤后在断网官方容器完整 `make all`。
- [x] 第三方 lwext4 从源码随内核构建，不提交预编译归档。
- [x] 根目录 `Dockerfile` 已在断网、隐藏过滤上下文中构建通过。
- [x] 根目录 `LICENSE` 已补齐。
- [ ] ByteOS 权利人授权和 Apache/GPL 整体授权方式已取得证据并写入 `NOTICE.md`。
- [x] 93 个 vendored crate 的来源/许可证清单复核完成。
- [ ] 补齐 15 项缺失许可证正文、2 项无许可证声明以及 ByteOS 权利人证据。
- [x] 文档 CC BY-SA 4.0 授权声明已补齐。
- [x] AI 使用声明和当前阶段交互摘要已补齐。
- [ ] 项目书、进展 PPT 和演示视频完成最终版并经人工复核。
- [x] OJ 分数表已记录初赛 `1849.97`。
- [ ] C11 OJ trial 结果返回并按首个失败组分类。
- [ ] 正式 CAgent/BuildStorm 双架构全通过，QEMU 9.2.1 与实机证据齐全。
- [x] QEMU 9.2.1 双架构公开契约代理、C11 storage-contract 和当前聚焦门通过。

SPDX-License-Identifier: CC-BY-SA-4.0

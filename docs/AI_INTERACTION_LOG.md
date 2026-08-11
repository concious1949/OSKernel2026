# AI 交互记录摘要

本文件公开可审计的交互摘要。它记录任务意图、使用的 AI、AI 采取的工程行动、
验证证据及仍由人工决定的事项；不记录账号口令、私有令牌或其他敏感信息。

## 2026-07-17 至 2026-07-18：线上决赛接入与双架构修复

- 人工任务：使用 OpenAI Codex 和 `xuan-production` 工程工作流完成
  `final-2026`，在隔离目录通过 `ssh cslab` 使用官方容器和 QEMU 验证；持续更新
  当时的 `agent.md`（现归档为
  `review_packets/2026-07-22-agent-progress-archive.md`），不伪造测试、时间、
  CPU 数或评分标记。
- AI 使用：OpenAI Codex / GPT-5 编程代理；用于仓库审计、需求提取、补丁草拟、
  远端隔离构建、QEMU 诊断、日志核对和文档维护。
- 主要结果：修复 ramfs `getdents64` ABI、动态 `/proc/uptime`、BuildStorm
  watchdog 预算、多核 executor、LoongArch 次核启动和浮点上下文，并以共享执行
  令牌规避缺少跨核 TLB shootdown 时的同地址空间并发错误。
- 验证：保留确定性 red/green 复现；RISC-V 和 LoongArch 聚焦用例均在 QEMU
  10.0.2 通过。由于正式资产尚未发布且双架构 QEMU 9.2.1 runner 尚未建立，
  这些结果明确标为诊断证据，不冒充官方验收。
- 证据：`PLAN.md`、归档进度交接、`harness/final-2026/` 和相应
  `review_packets/`；运行日志位于隔离的 `cslab` artifact 目录。

## 2026-07-18：比赛平台与提交链审计

- 人工任务：从已登录的 Edge 比赛页面读取完整赛题、评分、硬件、诚信、技术支持
  和提交要求，判断当前缺少什么。
- AI 行动：只读浏览平台，没有填写仓库 URL、点击提交或改变比赛状态；并只读核验
  公共 `final-2026` 分支和 releases。
- 主要发现：正式测试下载承诺在 2026-07-19 傍晚前提供；决赛还包括物理硬件、
  至少四次提交、设计文档、进展 PPT、演示视频、开源/来源说明及 AI 披露。
- 工程结果：修复隐藏文件过滤后的离线 Cargo 构建；移除预编译 lwext4 归档；
  验证双架构库从 vendored C 源码重建；增加并验证根 `Dockerfile`。
- 证据：`review_packets/2026-07-18-final-portal-and-submission-audit.md`。

## 2026-07-18：SMP EXT4 与诚实时基诊断

- 人工任务：在启用八核 executor 后继续双架构 CAgent 累积回归，必须保留真实
  时间和跨进程并行。
- AI 行动：将随机卡死缩成一核绿、二/八核红；用 GDB 抓取挂死双 hart；验证并
  撤回无效的进程固定 hart 假设；接入 lwext4 官方 mount-lock 接口，而非全局串行
  executor。并核对 QEMU/OpenSBI/FDT 后，将 RISC-V 错误的 12.5 MHz 时基改为
  动态 FDT 值。
- 验证：EXT4 修复后 RV 十项烟测主线 2/2、独立副本 2/2 通过，LA 十项也通过；
  最新隐藏过滤源导出在官方容器断网完整重建双架构。时钟独立 2x2 测量中，旧版
  六秒请求稳定耗时 7.5031/7.5032 秒，FDT 修复版为 6.0034/6.0033 秒，4/4 正常
  退出。正式资产和 QEMU 9.2.1 门槛仍保持开放。
- 证据：`review_packets/2026-07-18-smp-ext4-and-riscv-timebase.md`。

## 2026-07-18：参考运行器与许可证证据审计

- AI 行动：只读核验 `cslab` 的 QEMU、官方容器、历史源码/构建缓存及全部 93 个
  vendored crate；之后核对 QEMU 发行包签名指纹、精确 DTC commit 与固件，在隔离路径
  断网构建 RV/LA 双目标并做只读运行 smoke。未改脏工作树，未替用户作许可证选择。
- 结果：QEMU 9.2.1 双架构 runner 建立完成，当前内核的 CAgent 10/10 代理与
  CPU/SMP/TLB/FP/uptime/ramfs/EXT4/watchdog 门通过。93 项依赖与 Cargo.lock 完全对应，
  但 15 项缺许可证正文，其中 `lose-net-stack` 和 `timestamp` 同时无许可证声明。
- 证据：`review_packets/2026-07-18-qemu-9.2.1-runner-audit.md`、
  `review_packets/2026-07-18-qemu-9.2.1-kernel-gates.md` 和
  `review_packets/2026-07-18-third-party-license-audit.md`。

## 2026-07-18：lwext4 嵌套锁、稳定性与最新提交构建门

- AI 行动：对 lwext4 35 个加锁函数做机械审计，用 GDB 确认
  `readlink -> fread` 同 hart 嵌套锁；拒绝把 hart 等同于锁所有者，改为 C no-lock 内部
  函数拆分，并修正两个错误 unlock 路径。又识别 Cargo build script 复用旧 `.a` 的假绿，
  强制其执行时重编 C。
- 验证：QEMU 9.2.1 上 RV/LA 八核的短 symlink 和 73 字节块存储 symlink 都通过。
  RV uptime 一次首标记前卡住后，AI 保留失败、增加 GDB 捕获夹具，同镜像 21 次
  连续通过；因无可复现根因而没有猜测性修改内核。
- 构建证据：最新源码在过滤所有隐藏路径、`.a` 和 `.7z` 后，于官方容器断网
  恢复 93 份 checksum 并从 C 源码构建双架构 ELF；同一上下文的根 `Dockerfile` 也在
  `--network none` 下通过。

## 2026-07-19：UDP socket 缺陷修复

- 人工任务：依照交接文档完成正式资产公布前的工作，修复 candidate-7 网络测试
  中发现的两个确定性 UDP 缺陷。
- AI 行动：Claude（xuan-production 工作流）；分析 `getsockopt` 和 `setsockopt`
  实现，识别 `IPPROTO_UDP` 级别返回 `EOPNOTSUPP` 的问题及 `SO_REUSEADDR` 未存储
  的问题；实施代码修复并通过代码审查验证逻辑正确性。
- 主要结果：
  - `getsockopt` 在 `IPPROTO_UDP` 级别返回 0（之前返回 `EOPNOTSUPP`）
  - `SO_REUSEADDR` 现在被正确存储并在 bind 时检查
  - `UdpServer::close` 使用指针相等检查避免错误移除其他 socket 的 map 条目
  - `Socket::Drop` 用 `owns_binding` 保护 `close()` 调用，防止 reuse socket
    移除监听 socket 的端口
- 验证状态：代码修改已完成并通过审查。离线双架构构建、聚焦 red/green 测试和
  QEMU 9.2.1 回归需要 `cslab` 访问（macOS 和 mypc 均不可用）。
- 证据：`review_packets/2026-07-19-udp-socket-fixes.md`、`PLAN.md` 和归档进度交接。

## 2026-07-21：正式资源版本同步

- 人工任务：在恢复 `cslab`、登录百度网盘并提交开发板申请后，同步当前
  `final-2026` 正式资源；不修改官方测试和镜像，不提交或推送代码。
- AI 行动：将公共源码固定到 `d69becb8` / tree `5c237314`，在新的隔离资产根
  保存 clean detached clone；保留旧 `6852e65d` 根；以独立 inode 复用此前认证
  下载，并重新执行两份 gzip 和两张 15 GB EXT4 镜像的全量哈希与只读 fsck。
- 审查修正：区分“已知字节验证”和“当前百度分享新鲜度”。Runner 现在直接
  固定 RV/LA 镜像哈希并收紧日志路径；缺少 fresh-download attestation 时只标记
  `provisional`。Bash 路径诊断也不再把旧 `BASH_ECHO` 标记或非零 QEMU 退出误报
  为完整成功。
- 后续闭环：人工在已登录百度网盘中确认同一分享的最近修改日期仍为 7 月 19 日，
  并下载当前 RV/LA 文件。AI 对两份 fresh download 运行完整 SHA256 和 `gzip -t`，
  结果与 `cslab` 固定副本逐字节一致；随后写入只读 attestation，并以 red/green
  分类探针证明 runner 从拒绝不可证实元数据变为 `official`，且没有启动 QEMU。
  最终远端保存复核通过后，本机两份重复下载及空目录已删除；`mypc` 本次只读
  SSH 复查超时，未把旧的缺失状态冒充为新鲜结果。
- 证据：`review_packets/2026-07-21-official-resource-sync.md`、`PLAN.md`、
  归档进度交接，以及隔离 `cslab` 资产根内的固定哈希清单和日志。

## 人工保留的权限与决策

- AI 未提交或推送 Git 提交，未公开仓库，未提交 OJ，也未操作队伍成员或凭据。
- 后续至少四次决赛提交、GitLab 发布和 OJ 提交须由队伍明确授权并人工复核。
- ByteOS 基线授权、Apache/GPL 整体授权选择、实机型号冲突和物理硬件获取需要
  队伍、权利人或组委会提供真实证据；AI 不会虚构授权或硬件验收结论。

SPDX-License-Identifier: CC-BY-SA-4.0

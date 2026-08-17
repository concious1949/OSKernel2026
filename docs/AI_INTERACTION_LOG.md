# AI 交互记录摘要

本文件公开可审计的交互摘要。它记录任务意图、使用的 AI、AI 采取的工程行动、
验证证据及仍由人工决定的事项；不记录账号口令、私有令牌或其他敏感信息。

> 状态说明：2026-07 月条目按当时环境原样保留，其中的 CSLab、WSL、Hermes 和
> 多端 Git 流程均为历史记录，不是当前操作指引。当前权威流程见 `AGENTS.md`、
> `PLAN.md` 和 `GIT_WORKFLOW.md`。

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
- 当时工作状态中的主要结果：
  - `getsockopt` 在 `IPPROTO_UDP` 级别返回 0（之前返回 `EOPNOTSUPP`）
  - `SO_REUSEADDR` 现在被正确存储并在 bind 时检查
  - `UdpServer::close` 使用指针相等检查避免错误移除其他 socket 的 map 条目
  - `Socket::Drop` 用 `owns_binding` 保护 `close()` 调用，防止 reuse socket
    移除监听 socket 的端口
- 验证状态：当时的代码修改完成了审查，但没有完成离线双架构构建、聚焦
  red/green 和 QEMU 9.2.1 回归。2026-08-11 对 C11 源码的静态复核又确认
  `sys_setsockopt`、`sys_getsockopt` 和复用 bind 的完整修复并未保留；网络契约仍是
  待处理 RED，不得把本条当作当前候选已修复证据。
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

## 2026-08-06 至 2026-08-10：C8-C11 最终轮诊断与候选冻结

- 人工任务：修复 C10 候选在 OJ 复现的 libcore 归档损坏，在不弱化官方测试的
  前提下产出一个可提交的双架构候选。
- AI 行动：审计 OJ/本地证据，纠正把 TIME-RED 当作 GREEN 的旧结论；设计并运行
  feature-gated C11 诊断；实现和复核 lseek/pwrite、lwext4 稀疏扩展、块设备 flush、
  fsync/sync、MAP_SHARED/msync 和逐页 DMA 连续性修复；整理冻结 manifest 与证据包。
- 验证：存储契约目标组 RV/LA 各通过一次；RV 后续组触发已知 executor panic；
  RV short-core 越过历史损坏点但因 2,400 秒外层超时结束，故只记为
  PROGRESS-GREEN/TIME-RED。没有把它写成完整通过。
- 结果：feature-off 生产内核 RV `5528790d9de9…`、LA `e30044996f1c…`，冻结
  kernel manifest 177/177。完整状态见
  `review_packets/2026-08-10-c11-libcore-integrity/README.md`。

## 2026-08-11：C11 GitLab 发布、OJ 提交与权威端迁移

- 在人工逐步授权下，AI 在隔离 worktree 审计并构造发布快照，创建提交
  `c3c8c4da758d05fde9700f8e7bd1db7f97651372`，以非 force push 发布到 GitLab
  `main`，并回读远端 SHA。Git 凭据由操作者提供，只用于获授权的 Git 操作；
  本文不记录凭据内容。
- OJ trial 由人工触发，提交同一 GitLab SHA；截至本条记录，结果仍待返回，未自动
  重试。
- 后续权威模型改为 sirgroup 单一源码编辑、Git、构建和推送端；Mac 只保留 OJ
  界面和 One Way Safe 只读源码备份。旧 Two Way Safe 会话已退役。

## 人工保留的权限与决策

- AI 只在逐次人工授权后执行 Git 提交和推送；不得自行发布、force push 或重试
  OJ。OJ 提交仍由人工触发。
- Git 凭据曾由操作者提供给 AI 以完成已授权发布；凭据值不写入项目文档。账号、
  队伍成员和 OJ 状态不由 AI 自主更改。
- 后续 GitLab 发布和 OJ 提交仍须队伍明确授权并人工复核。
- ByteOS 基线授权、Apache/GPL 整体授权选择、实机型号冲突和物理硬件获取需要
  队伍、权利人或组委会提供真实证据；AI 不会虚构授权或硬件验收结论。

SPDX-License-Identifier: CC-BY-SA-4.0

## 2026-08-16：C15 BuildStorm 冻结根因定位与 write-bounce 修复（campaign 内）

- 冻结根因（focused timed-build 形状确定性冻结，~90 s、feature-off 内核
  亦复现）：ext4 写路径持 EXT4_GLOBAL 时 lwext4 从用户 buffer memcpy，
  非驻留 file-backed 页缺页进入 user_cow_int，其 readat 在同一 hart 重取
  EXT4_GLOBAL → 自死锁。最小复现 `write-bounce-repro.c`（mmap 后直接
  write FROM it）在旧内核 `write-begin` 处确定性冻结。
- 修复（内核改动）：sys_write/sys_writev/sys_pwrite 对普通文件先拷贝用户
  数据进 ≤64 页 kernel bounce（`SYS_WRITE_BOUNCE_PAGES`、
  `FrameReleaseClass::WriteBounce`、`read_user_bytes`）再进入 VFS；
  writev 合并单写（超限 POSIX 短写）、pwrite 显式偏移、pipe/device 不动。
  构建：feature-off RV `6fcc5241…` / LA `932a0160…`；stallprobe LA
  `cc0f2b41…`（另加 EXT4-GLOBAL owner 探针，feature-gated）。
- 验证：回归 RED→GREEN 双架构（哈希一致、`WB status=OK failures=0`）；
  存储契约双架构 ALL-GREEN；ext4-lock 双架构 PASS；wiki 26/26；focused
  timed-build 首次 **`BUILDSTORM_COMPILE mode=multi ok=true rc=0`**（312 s
  完整构建）；LA OJ 形状 41 crates 越过旧冻结点，但 rustc stdout-write
  断言 abort 复现（C11-adjacent 类，剩余 LA 阻塞项）——探针 OJ 运行在飞
  以记录 abort 的错误类。详细证据
  `review_packets/2026-08-16-buildstorm-e572f6c/README.md`。

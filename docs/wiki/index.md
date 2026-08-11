# OSKernel 2026 开发 Wiki

本项目是基于 ByteOS 的 2026 OS 内核竞赛作品，面向 RISC-V64 与
LoongArch64 两种架构。仓库包含内核源码、离线构建入口、QEMU 验证 harness
以及可追溯的诊断 evidence packet。

本 Wiki 是从源码和原始证据整理出的可导航知识层，不是事实数据库，也不是新的
项目管理系统。它只提供稳定的入口、概念关系和排障路线。

## 事实来源

出现冲突时，按以下优先级判断：

1. [AGENTS.md](../../AGENTS.md)、[PLAN.md](../../PLAN.md)、当前源码与新鲜测试证据。
2. [PLAN.md](../../PLAN.md) 当前指向的 evidence packet，以及
   [review packet 路由](../../review_packets/README.md)。
3. [PROJECT_BOOK.md](../PROJECT_BOOK.md) 等说明文档。
4. 本 Wiki。

[PLAN.md](../../PLAN.md) 是唯一的实时状态、当前任务和下一步来源。Wiki 不复制、
不替代 PLAN，也不把某次运行结果维护成第二份 dashboard。候选是否可接受、当前
该做什么以及 gate 是否变化，必须回到 PLAN 和对应原始证据确认。

## 页面导航

- [architecture.md](architecture.md)：需要理解启动、初始化、任务、内存、系统调用、
  文件系统、驱动和关机路径时使用。
- [subsystems.md](subsystems.md)：按故障影响面查找主要子系统、源码位置和验证入口时使用。
- [development.md](development.md)：开始编辑、构建或准备协作任务前，确认权威开发端和最短流程。
- [verification.md](verification.md)：解释构建产物、双架构 gate、QEMU、CAgent、
  BuildStorm、物理板以及结果标签时使用。
- [incidents.md](incidents.md)：从已知症状进入可靠证据、相关源码和处理状态。
- [history.md](history.md)：区分 current、superseded 和 historical 结论，避免复用旧操作方式。
- [log.md](log.md)：只记录 Wiki 自身的创建、链接修正和说明更新。

按模块深入源码时使用
[modules/index.md](modules/index.md)：19 个 Cargo 包（`kernel/crates`、
`kernel/filesystem`、`kernel/driver`）、7 个 kernel 核心子域（启动/trap、任务与进程、
内存、系统调用、用户信号、网络、生命周期与 watchdog）和 2 个工具链页面
（构建、final-2026 harness）。包页面讲边界与调用关系，子域页面讲跨包调用链。

## 快速使用

开发前先读 [AGENTS.md](../../AGENTS.md) 和 [PLAN.md](../../PLAN.md)，再只打开
PLAN 明确指向的 evidence packet。遇到源码问题，从 [子系统索引](subsystems.md)
进入；遇到已知失败签名，从 [故障索引](incidents.md) 进入；需要判断一次运行能否
关闭 gate 时，使用 [验证语义](verification.md)，最终仍以 PLAN 为准。

## 维护规则

Wiki 只记录相对稳定、能由源码或权威证据确认的派生知识。源码路径、架构说明或
证据链接变化时更新相关页，并在 [log.md](log.md) 留一条简短记录。不要在此记录
实时下一步、逐次测试、逐个 commit、长日志或敏感信息；旧结论需要保留时标记为
`superseded` 或 `historical`，不要改写原始证据。

# AI 工具使用声明

本项目在 2026 年 OS 内核实现赛开发过程中使用了 AI 编程与分析工具。AI 输出仅作为
草稿、建议和辅助分析材料；代码合入、测试验证、`main` 分支晋级、GitLab 发布和 OJ
提交均由人工负责。

## 使用的工具和模型

- OpenAI Codex / GPT-5 编程代理：仓库检查、代码修改、构建和回归命令执行、
  review packet 起草、文档整理和 Git 收尾。
- Claude：总体策略、根因分析、任务优先级、高风险设计复核。
- DeepSeek / Hermes 类代理（早期历史流程）：任务转交、机械验证记录、证据包整理
  和长任务状态维护；该多端执行流程现已退役。

## 主要使用场景

- ByteOS 基础版本选择、导入和比赛适配方案分析。
- 根目录 `Makefile`、依赖 vendoring、官方镜像离线构建链路调试。
- 评测脚本发现、START/END 标记输出、watchdog 策略和 OJ 输出格式修复。
- 内核 bug 分析与补丁草拟，包括系统调用、进程管理、watchdog、文件系统和
  LoongArch ABI 问题。
- 构建日志、QEMU 运行日志、OJ 分数和 review packet 摘要整理。
- 最终开源协议、来源说明、AI 使用披露和项目书补齐。

## 人工控制的环节

- GitLab 凭据曾由操作者提供给 AI，用于逐次明确授权的只读审计、提交和非 force
  push；AI 不得自主发布、轮换凭据或更改账号设置。
- OJ 提交由人工触发。
- `main` 分支晋级由人工授权，依据构建证据、本地/远端回归结果和 OJ 状态；
  C11 trial `c3c8c4da` 已于 2026-08-11 发布并由人工提交，结果待定。
- 对可能影响分数的高风险变更，人工根据证据决定合入、搁置或回退。

## 记录位置

AI 辅助工作的主要记录包括：

- Git 提交历史和提交说明。
- `DECISION_LOG.md`、`PLAN.md`、`STRATEGY.md`、`PROJECT_GOAL.md`。
- `review_packets/` 下的调查、验证和复盘记录。
- `docs/AI_INTERACTION_LOG.md` 中按阶段整理的提示、AI 行动、人工权限边界和结果摘要。
- `docs/oj-scores.csv` 分数历史。
- `NOTICE.md` 第三方来源和 AI 使用摘要。

## 诚信说明

- AI 工具未用于逆向工程 OJ 评测系统。
- 非本队来源代码和基础版本已在 `NOTICE.md` 中标注。
- 提交以源码构建为准，不依赖未说明的预编译二进制产物。
- 合入 `main` 的 AI 辅助代码均在影响内核行为前进行了编译或运行验证。

SPDX-License-Identifier: CC-BY-SA-4.0

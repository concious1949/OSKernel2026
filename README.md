# OSKernel2026-X

2026 年 OS 内核实现赛道作品仓库，基于 ByteOS，当前目标是
`final-2026` 决赛套件。

## Current Status / 当前状态

- GitLab `main`：`c3c8c4da758d05fde9700f8e7bd1db7f97651372`
- 状态：C11 OJ trial 已于 2026-08-11 提交，结果待定；不是最终验收 GREEN
- 冻结生产内核：RV `5528790d…`，LA `e3004499…`
- 内核源码清单：177/177，见
  `review_packets/2026-08-10-c11-libcore-integrity/evidence/kernel-source-manifest-c11.sha256`
- 当前开发分支：`dev/post-c11-20260811`

C11 已完成双架构离线生产构建和 storage-contract 目标组验证。RV
short-core 越过全部历史归档损坏点，但因 2,400 秒外层超时终止，定性为
PROGRESS-GREEN/TIME-RED，不是完整 PASS。正式 BuildStorm、CAgent、双架构
3,000 秒矩阵和实机验收仍未闭合。最新结论只以 `PLAN.md` 为准。

## Development / 开发

唯一源码、Git、构建和 QEMU 权威目录是：

```text
/data/users/yxzhang/projects/oskernel-final-2026
```

Git metadata 位于外置 gitdir：

```text
/data/users/yxzhang/.local/share/gitdirs/oskernel-final-2026.git
```

开发改动在 `dev/*` 分支按可解释 checkpoint 提交和推送；`main` 只保留经人工
授权的 OJ 候选。Mac 不编辑源码或执行 Git，仅通过 Mutagen One Way Safe 会话
`oskernel-final-2026--mac-backup` 接收 sirgroup 的只读源码备份。

## Build / 构建

评测入口：

```bash
make all
```

应生成真实 ELF：

- `kernel-rv`
- `kernel-la`

可信构建仅在固定官方容器 `zhouzhouyi/os-contest:20260510` 中断网执行，Rust
工具链为 `nightly-2025-01-18`。依赖和 lwext4 C 源码随仓库提供；构建脚本会
重新生成架构静态库，不依赖工作树中的旧 `.a`。

## Documentation / 文档入口

- 当前状态与唯一下一步：`PLAN.md`
- 工作规则：`AGENTS.md`
- 验收定义：`ACCEPTANCE_CRITERIA.md`
- 当前策略：`STRATEGY.md`
- Git 与发布流程：`GIT_WORKFLOW.md`
- 远端与同步拓扑：`REMOTE_EXECUTION.md`
- OJ 候选状态：`OJ-READY.md`
- 项目书：`docs/PROJECT_BOOK.md`
- Wiki 知识库：`docs/wiki/index.md`；按 Cargo 包 / kernel 核心子域 / 工具链深入：
  `docs/wiki/modules/index.md`（结构校验：`make wiki-check`）
- 证据路由：`review_packets/README.md`
- C11 主证据包：`review_packets/2026-08-10-c11-libcore-integrity/README.md`
- AI 使用声明：`docs/AI_USAGE.md`
- 第三方来源与授权：`NOTICE.md`

## Historical Preliminary Result / 初赛历史

初赛最高已记录结果为 commit `31db3800a5bc45446f5b7483195590b73a996a54`、
tag `oj-1849-clone-burnerquar`、分数 `1849.97`。它是历史行为基线，不是
`final-2026` 成绩。

## Baseline and License / 基础版本与授权

内核基线来自 `Byte-OS/ByteOS` commit
`06171525001d73f8660c9fb23b11690b32cefe3d`，保存在 `kernel/`。队伍修改源码
按根目录 `LICENSE` 声明，第三方组件保留上游许可证；详细权利链见
`NOTICE.md`。技术文档按 `docs/DOCUMENTATION_LICENSE.md` 声明。

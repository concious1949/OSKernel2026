# 开发与 AI 协作

本页是稳定的操作边界摘要。发生冲突时以 [AGENTS.md](../../AGENTS.md) 和
[PLAN.md](../../PLAN.md) 为准；PLAN 是唯一实时任务与下一步来源。

## 权威开发端

截至 2026-08-11，canonical sirgroup 目录
`/data/users/yxzhang/projects/oskernel-final-2026` 是唯一源码编辑、Git、构建和 push
权威端，使用外置 gitdir
`/data/users/yxzhang/.local/share/gitdirs/oskernel-final-2026.git`。

开始工作前至少确认：

```sh
pwd
uname -srm
git rev-parse --show-toplevel
git rev-parse --absolute-git-dir
git branch --show-current
git status --short --branch
```

不根据 SSH alias 或主机名猜测角色，按实际路径、操作系统和 gitdir 判断。保留所有
无关未提交修改；没有明确授权时不清理、不覆盖、不格式化用户已有工作。

## 只读端与已退休同步

- macOS 只作为 OJ 界面和只读源码备份，不编辑、不 commit、不 push。
- `oskernel-final-2026--mac-backup` 只允许从 sirgroup 单向复制源码到 macOS。
- CSLab 是历史只读 fallback，不构建，也不得覆盖其 dirty worktree。
- mypc 是只读归档，不是当前源码、Git 或构建权威端。
- 旧 Mutagen Two Way Safe sessions
  `oskernel-final-2026--{mypc,sirgroup,cslab}` 已退休，不得恢复。
- 不得把任何 session 重定向到旧 preliminary `oskernel2025-x` 路径。

旧 packet 中把 macOS、CSLab 或 two-way Mutagen 写成当前权威端的说明均为
`superseded`，不可作为操作指南。演变摘要见 [history.md](history.md)。

## 构建与分支边界

可信构建使用 sirgroup 上固定的 contest container，并保持网络关闭。`make all`
所需依赖必须随源码提供，不能靠临时联网补齐。QEMU、官方镜像、候选内核和日志等
非源码资源留在 `2026OSImage-Pub/.local/`，不要写入 Wiki。

开发 checkpoint 使用 `dev/*` 分支；`main` 保留给已评测候选。分支约定不构成提交
授权：AI 或自动化不得自行 commit、push、force-update、提交 OJ 或重试 OJ。
这些外部动作每次都需要用户明确授权。

## 最短开发工作流

1. 读取 [AGENTS.md](../../AGENTS.md) 与 [PLAN.md](../../PLAN.md)。
2. 只打开 PLAN 明确指向的 packet；当前路由入口是
   [review_packets/README.md](../../review_packets/README.md)。
3. 选择一个确定性失败案例，固定源码、内核、镜像、容器、QEMU 和时间限制身份。
4. 做能修复根因的最小共享内核修改，不顺带重构或整理无关文件。
5. 运行聚焦 red/green 测试，确认失败边界确实改变。
6. 执行 RISC-V64 与 LoongArch64 的累计验证，避免单架构局部成功掩盖回归。
7. 将完整命令、状态和日志保留在 evidence 位置；PLAN 只接收短 verdict、证据链接
   和唯一下一步。

具体要选择哪个失败案例、哪些 gate 尚未完成，只从 [PLAN.md](../../PLAN.md) 获取，
不从本页或聊天记录推断。

## AI 协作约束

给 AI 的任务应明确允许读取的 packet、允许修改的文件、禁止的外部动作和验证上限。
AI 应先报告工作区状态，围绕确定性证据做小范围修改，并把不确定判断标成假设。

不得把凭据、token、私钥或敏感环境变量写入 prompt、Wiki、日志摘要或 evidence
说明。不得为方便分析而复制大段源码、原始串口日志或官方测试内容到 Wiki。

## 结束前检查

- 只修改了任务允许的路径，用户原有改动仍保留。
- 聚焦结果与累计结果使用 [verification.md](verification.md) 的语义分类。
- 原始证据未被改写，结论可回链到源码、PLAN 或 packet。
- 没有产生第二份实时进度文件。
- 没有未经授权的 commit、push、OJ submit 或长时间 QEMU 运行。

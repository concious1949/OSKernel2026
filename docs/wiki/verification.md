# 构建与验证结构

本页说明 gate 的结构和结果标签，不维护当前结果。实时 dashboard、候选身份和下一次
行动全部见 [PLAN.md](../../PLAN.md)，权威约束见 [AGENTS.md](../../AGENTS.md)。

## 构建 gate

在仓库根运行 `make all` 是提交形态的构建入口：

```sh
make all
```

[根 Makefile](../../Makefile) 必须在离线 contest container 中从源码生成
`kernel-rv` 和 `kernel-la`。两个文件都必须是真实 ELF，不能是占位文件、文本、
预编译替代品或仅有 raw binary 的错误产物。内核目标映射见
[kernel/Makefile](../../kernel/Makefile) 与 [config.mk](../../kernel/scripts/config.mk)。

可信构建还需要记录源码/commit、容器身份、命令、退出状态和产物 hash。是否已有
满足条件的新鲜构建证据只查 [PLAN.md](../../PLAN.md) 及其当前 packet。

## 双架构 QEMU gate

所有验收路径都要覆盖：

- RISC-V64，产物 `kernel-rv`。
- LoongArch64，产物 `kernel-la`。

提交参考版本是 QEMU 9.2.1。其他版本的结果只能用于诊断，直到在 9.2.1 上复现。
官方形态 runner 是
[run-official-final.sh](../../harness/final-2026/run-official-final.sh)，它固定/核验
官方源码和镜像身份、contest container、QEMU、8 GiB、8 vCPU、`-snapshot`、
串口日志、QEMU 状态和 judge 输出。

官方平台总限制是 3,000 秒。任何不同 outer timeout 的本地运行都必须标为
diagnostic，不能称为官方验收证据；guest 内部更长的安全上限不会覆盖平台限制。

## CAgent

CAgent gate 要求两个架构各自通过全部十个 glibc cases，并保留真实 elapsed time。
不得伪造时钟、`/proc/uptime`、CPU 数或 benchmark 输出。聚焦 smoke 可帮助定位，
但不能替代官方形态的 10/10 结果。

C12 起内核组序为 CAgent-first（…ltp → cagent → buildstorm），保证 CAgent
score 在 BuildStorm 之前产生。OJ-shape 诊断 runner
[run-c12-cagent-first.sh](../../harness/final-2026/run-c12-cagent-first.sh) 使用
官方镜像独立副本与 OJ 命令形态（RV 16G/8vCPU、LA 36G/12vCPU、无 -snapshot、
3,000 秒上限）；由于本地固定镜像与 OJ 镜像 marker 已证明不完全一致，其结果
只能标为 **oj-shape-diagnostic**，不得称为 OJ 等价官方证据。官方 10/10 只能由
OJ 输出本身确认。

CAgent judge 输出由官方 runner 捕获；当前是否达到 10/10 只看
[PLAN.md](../../PLAN.md) 和相应 evidence，不在本页登记。

## BuildStorm

每个架构的有效 BuildStorm 证据至少要包含：

- `BUILDSTORM_TOOLCHAIN ok`
- `BUILDSTORM_MINIBUILD ok`
- `BUILDSTORM_COMPILE mode=multi ok=true ... arch=<a>`
- 满足官方下限的构建产物大小
- 正常组开始/结束、code 0 完成和完成后的正常 guest shutdown

[validate-buildstorm-evidence.py](../../harness/final-2026/validate-buildstorm-evidence.py)
校验 marker、架构、8 核、elapsed time、产物大小、fatal 签名、组完成顺序和关机。
只有 QEMU 启动、TOOLCHAIN 或 MINIBUILD 单项成功，都不足以关闭 COMPILE gate。

## 物理板

QEMU 成功不等于实机验收。后续现场决赛还要求：

- VisionFive 2，对应 RISC-V FU740 路径。
- LoongArch 2K1000LA。

物理板用例需要等待组织方发布并在硬件可用时执行。没有板级原始证据时必须保持
未验收，不能用 QEMU、代理测试或设计推断替代。

## 结果标签

**GREEN**

只表示命名范围内的确定性 gate 已满足全部预期 marker、退出状态和证据要求。
必须写明架构、案例、输入身份和重复次数；局部 GREEN 不自动提升为全局 GREEN。

**RED**

表示出现功能失败、panic、证据校验失败、必要 marker 缺失，或其他使该 gate
不能接受的结果。保留首个可靠失败边界，避免用后续噪声取代根因线索。

**TIME-RED**

表示 outer timeout 到期，例如 `qemu-status 124`，或运行结束前缺少完成 marker。
即使已经越过旧故障点也仍是 RED，不能当作 PASS 或“很可能通过”。

**PROGRESS-GREEN**

是诊断限定词，表示未完成运行已经越过一个已知历史失败边界，提供了有价值的进展
证据。它不关闭 gate；如果同一次运行超时，应明确写成
`PROGRESS-GREEN / TIME-RED`。

## 证据使用规则

聚焦测试只能证明其声明范围，累计双架构 gate 用于发现共享回归，官方 runner 与
judge 决定对应官方范围。任何当前结果、gate 变化和下一次行动都链接到
[PLAN.md](../../PLAN.md)，详细诊断链接到 PLAN 指定的 packet。不要在 Wiki、聊天
摘要或新 dashboard 中维护第二份状态。

# 项目阶段与决策演变

本页提供最短历史导航，帮助判断一条说明是 current、superseded 还是 historical。
详细事实回到 [PROJECT_BOOK.md](../PROJECT_BOOK.md)、[PLAN.md](../../PLAN.md) 和
[review packet 路由](../../review_packets/README.md)，不在此复制完整运行记录。

## Current

### Final-2026 工作线

项目当前面向 `final-2026` 决赛套件，而不是初赛计分 campaign。官方测试源码固定为
`b5ec6ef8497e1818cbdec3b54bb722f036e57972`，tree
`48bf203392eff13d85e7ad51674be4e615c4c2f1`；这两个身份来自
[AGENTS.md](../../AGENTS.md) 与 [review_packets/README.md](../../review_packets/README.md)。

当前候选 commit、结果与 gate 状态不在此页维护，只以 [PLAN.md](../../PLAN.md)
为准。

### Current 开发拓扑

sirgroup canonical 目录是唯一源码编辑、Git、构建与 push 权威端，使用外置 gitdir。
开发使用 `dev/*`，`main` 保留给 judged candidate；commit、push 和 OJ submit 仍需
逐次明确授权。macOS、mypc 和 CSLab 都不是当前开发权威端。操作细节见
[development.md](development.md)。

## Superseded

### C10 候选与 EXT4 归因

先前 RV `ef0eb930...` / LA `b979c64c...` 候选虽然有聚焦回归基线，但已因 libcore
archive corruption 被 OJ 拒绝，不能再称为决赛候选 GREEN。

“EXT4 global lock 已修复 archive corruption” 的归因也已撤回。一次 TIME-RED
运行越过旧 corruption point 只能说明故障点会变化，不能证明修复。全局锁仍作为
lwext4 共享缓存的 defense-in-depth 保留，但根因结论必须使用
[C11 packet](../../review_packets/2026-08-10-c11-libcore-integrity/README.md) 的修正。

### 旧 publication 与同步规则

把 macOS 写成 Git authority、把 sirgroup/CSLab 当作 source-only build endpoints，
或要求恢复 Mutagen Two Way Safe 的说明均已 superseded。当前规则只认
[AGENTS.md](../../AGENTS.md) 和 [development.md](development.md) 所述 sirgroup 权威端。

## Historical

### ByteOS 基线

内核由 ByteOS 导入，项目书记录的上游导入 commit 为
`06171525001d73f8660c9fb23b11690b32cefe3d`，源码位于 [kernel](../../kernel/)。
这是来源历史，不是当前候选身份。第三方来源与授权未决项见
[PROJECT_BOOK.md](../PROJECT_BOOK.md)，不由 Wiki 改写。

### Preliminary campaign

初赛高分基线 commit `31db3800a5bc45446f5b7483195590b73a996a54`、tag
`oj-1849-clone-burnerquar` 和分数 `1849.97` 只属于 historical preliminary
campaign。旧 LTP budget/quarantine、旧分数路线和 `oskernel2025-x` 工作目录不能
作为 final-2026 的当前开发指南。详细阶段记录见
[PROJECT_BOOK.md](../PROJECT_BOOK.md)。

### Final-2026 修复阶段

决赛工作从双架构、诚实时钟、SMP、离线构建和官方 QEMU 形态逐步进入证据驱动的
正确性闭环。当前路由保留以下阶段名称，只有具体回溯时才打开对应 packet：

- C8：exec 后信号表复用问题，closed。
- C9：用户/内核 fault 分类与可恢复 fixup，closed。
- C10：executor 扫描与 allocator liveness，closed。
- C11：libcore archive integrity 诊断和 storage contract candidate，current context。

阶段路由与状态来源是 [review_packets/README.md](../../review_packets/README.md)；
不要批量读取全部 packet。旧 preliminary campaign、旧 CSLab/mypc 执行端、macOS
Git authority 和 two-way Mutagen 都必须保持 historical 标记。

## 阅读旧证据的规则

先从 [PLAN.md](../../PLAN.md) 判断问题是否真的需要历史上下文，再由
[review_packets/README.md](../../review_packets/README.md) 选择一个 packet。
历史 plan archive 不是启动文档，只在当前文档无法确认某个具体历史结论时按需读取。
发现旧文档与新源码/测试冲突时，保留旧证据并标记 `superseded`，不要静默重写历史。

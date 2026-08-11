# Wiki 维护记录

本页只记录 `docs/wiki/` 自身的维护，不记录项目实时进度、测试运行、候选推进或
下一步。项目状态始终见 [PLAN.md](../../PLAN.md)。

## 2026-08-11 - 初始创建

**范围**

创建简单 Markdown Wiki，共八页：导航、架构、子系统、开发、验证、故障、历史和
本维护记录。没有引入网页框架、Wiki 引擎、数据库、检索服务、RAG、MCP、自动抓取
或生成脚本。

**事实来源**

- [AGENTS.md](../../AGENTS.md)：仓库规则、验收门槛、sirgroup 权威端和文档路由。
- [PLAN.md](../../PLAN.md)：2026-08-11 的 candidate context、结果分类语义和当前
  packet 指向；Wiki 未复制其唯一下一步。
- [review_packets/README.md](../../review_packets/README.md)：紧凑 evidence router。
- [C11 packet](../../review_packets/2026-08-10-c11-libcore-integrity/README.md)：
  executor panic、libcore corruption、storage contract/flush 的证据边界与状态。
- [PROJECT_BOOK.md](../PROJECT_BOOK.md)：项目来源、阶段背景和高层结构。
- [根 Makefile](../../Makefile)、[kernel Makefile](../../kernel/Makefile) 与
  [config.mk](../../kernel/scripts/config.mk)：双架构离线构建结构。
- [kernel main](../../kernel/kernel/src/main.rs)、
  [tasks](../../kernel/kernel/src/tasks/mod.rs)、
  [syscall](../../kernel/kernel/src/syscall/mod.rs)、
  [filesystem init](../../kernel/filesystem/fs/src/lib.rs)、
  [virtio](../../kernel/driver/kvirtio/src/lib.rs) 和
  [shutdown](../../kernel/kernel/src/shutdown.rs)：页面主题直接相关的源码入口。
- [official runner](../../harness/final-2026/run-official-final.sh)、
  [BuildStorm validator](../../harness/final-2026/validate-buildstorm-evidence.py) 与
  [storage contract runner](../../harness/final-2026/run-storage-contract.sh)：验证结构。

`docs/ACCEPTANCE_CRITERIA.md` 与 `docs/DECISION_LOG.md` 在创建时不存在，因此未作为
来源。未读取历史 plan archive，也未批量扫描 review packets、日志或历史归档。

**派生内容边界**

架构页只陈述从源码入口可确认的调用关系。验证页只定义 gate 结构和标签。故障页
按类别索引 packet，不拆分每次运行。历史页明确区分 current、superseded 和
historical。所有实时状态、gate 变化和下一步仍由 PLAN 独占。

**创建时检查目标**

- 八个页面使用普通 Markdown 和相对链接。
- 不保存凭据、token、私钥、敏感环境变量、长日志或大段测试输出。
- 不修改 AGENTS、PLAN、源码、测试、review packets 或既有历史文档。
- 不 commit、不 push、不提交 OJ，也不启动构建或 QEMU。

## 2026-08-11 - 模块化扩展（37 页 + 校验器）

**范围**

在 8 页横切基础上扩展为模块化知识库，共 37 页：

- `modules/index.md`：模块总索引，覆盖 `kernel/Cargo.toml` 全部 19 个 workspace
  成员（crates 6、filesystem 7、driver 5、kernel 1）。
- `modules/packages/`：19 个包页面，每页统一含职责与边界、源码布局与入口、
  依赖与调用关系、关键数据结构与流程、不变量与并发、架构和配置差异、修改指南
  与影响面、验证入口、已知限制与证据、维护检查 10 节。
- `modules/kernel/`：boot-trap、tasks-process、memory、syscalls、user-signal、
  networking、lifecycle-watchdog 7 个跨包核心子域页面。
- `modules/tooling/`：build.md（离线双架构构建与产物契约）、
  harness-final-2026.md（runner 分类与运行边界）。
- `harness/wiki/validate_wiki.py` + `test_validate_wiki.py` + 根 Makefile
  `wiki-check` 目标（仅标准库/tomllib，离线，不加入 `all`）。

**事实来源**

- 各包 `Cargo.toml`、`lib.rs`/`main.rs`/`mod.rs` 与直接调用方（grep 全树核实
  调用关系、行号、feature 与 cfg）。
- 现有 8 页横切页（保留其定位，subsystems.md 改为症状到模块路由页）。
- [AGENTS.md](../../AGENTS.md)、[PLAN.md](../../PLAN.md)、
  [C11 packet](../../review_packets/2026-08-10-c11-libcore-integrity/README.md)、
  [harness/final-2026](../../harness/final-2026/) 的 runner 头部注释与
  [verification.md](verification.md) 语义。
- 未读取 vendor/ 源码细节（除确认 vendored 依赖关系）、未复制长日志、未写
  实时状态——候选与 gate 仍由 PLAN 独占。

**派生内容边界**

- 包页面只陈述可从源码确认的入口/结构/流程；故障状态带
  [incidents.md](incidents.md) 与 packet 证据截止点。
- ext4rsfs 明确标注"未启用、不完整"；kgoldfish-rtc 标注"无消费者"；网络标注
  feature `net` 未进官方构建。
- README 文档入口增加 Wiki 链接；AGENTS 文档路由增加两条规则（模块开发只读
  相关模块页；接口/边界/不变量/架构差异/验证入口变化时同步更新并运行
  `make wiki-check`）。

**创建时检查目标**

- `make wiki-check` 离线退出 0：19/19 包、7/7 子域、2/2 tooling、28 模块页
  0 问题、16/16 单元测试通过。
- `git diff --check` 无空白错误；根 `make all` 默认目标与 kernel-rv/kernel-la
  契约未改变（wiki-check 独立于 all）。
- 未修改源码、测试、PLAN、evidence；未 commit、未 push、未提交 OJ。

## 2026-08-11 - 校验闭环与动态状态清理

**范围**

- `harness/wiki/validate_wiki.py` 加固：workspace 成员解析后逐成员读取
  `[package].name`（正则兜底同样解析 `[package]` 段），成员 manifest 缺失、
  缺少 `[package].name`、重复包名均报错；包页面按 `[package].name` 与成员
  一一对应。
- 数量动态计算：包、kernel 子域、tooling、模块页、Wiki 总页数的期望值不再
  硬编码 19/7/2/37，随 workspace 成员数自动变化。
- 目录精确约束：横切恰好 8 页、`modules/` 根恰好 `index.md`、
  `modules/packages/` 恰好对应包名、`modules/kernel/` 恰好 7 个子域、
  `modules/tooling/` 恰好 2 页；各目录孤立 Markdown 页面均报错。
- `modules/index.md` 检查从字符串包含升级为解析并规范化本地 Markdown 链接：
  至少链接全部包/子域/tooling 页面，重复链接允许，指向 `modules/` 内未知
  页面报错。
- CLI 与退出码不变（`python3 harness/wiki/validate_wiki.py [repo_root]`、
  `make wiki-check`），输出改为动态实际值/期望值。
- 单元测试 26 例（16 原有 + 10 新增，其中 7 例为计划列出的缺口 fixture：
  缺失横切页、孤立横切页、子域未进入索引、tooling 未进入索引、孤立固定
  模块页、目录名与 package name 不同、重复 package name；另 3 例覆盖计划
  #1/#3/#4 的成员 manifest 缺失、modules 根孤立页与索引重复链接允许）。
- 动态状态清理：[index.md](index.md) 不再硬编码当前 C11 packet，改由
  [PLAN.md](../../PLAN.md) 指向当前 packet；[history.md](history.md) 删除
  pending candidate commit 与 current candidate context 段落，当前候选、
  结果与 gate 只链接 PLAN.md。incidents.md 带证据截止日期的故障记录保留。

**事实来源**

- [kernel/Cargo.toml](../../kernel/Cargo.toml) 与 19 个成员 manifest 的
  `[package].name`（逐一核对，目录名与包名全部一致）。
- [PLAN.md](../../PLAN.md)：唯一实时状态来源（本次未改动）。

**创建时检查目标**

- `make wiki-check` 离线退出 0：19/19 包、7/7 子域、2/2 tooling、
  29/29 模块页、37/37 Wiki 页面、问题 0、26/26 单测通过。
- 七个新增负向缺口单独运行均返回非零（缺页/孤立页/缺索引链接/包名错配）。
- 全部新文件（docs/wiki/**、harness/wiki/**）尾随空格、末尾换行、占位章节、
  凭据特征、本地断链扫描通过；`git diff --check` 通过；根 Makefile 的 all、
  kernel-rv、kernel-la 目标未变化。
- 未修改源码、测试、PLAN、evidence 或 review packets；未 commit、未 push、
  未提交 OJ。

## 后续记录格式

新增记录时只写日期、修改的 Wiki 页面、修改原因和所依据的源码/权威证据。例如：

- 修正移动后的相对链接。
- 源码入口改变后更新架构说明。
- packet 已更正结论后更新故障状态标签。
- 权威开发拓扑改变后将旧说明标记为 `superseded`。

不要在这里写“当前正在修什么”“下一次运行什么”或最新 gate dashboard。那些内容
只属于 [PLAN.md](../../PLAN.md) 和相应 evidence packet。

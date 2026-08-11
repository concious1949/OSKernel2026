# OSKernel2026-X

2026 年 OS 内核实现赛道作品仓库。

Planned submission branch: `main`

Preliminary-round recorded OJ result:

- Commit: `31db3800a5bc45446f5b7483195590b73a996a54`
- Tag: `oj-1849-clone-burnerquar`
- Score: `1849.97`

The recorded OJ score above corresponds to the preliminary kernel tree at
`31db380`; it is not a `final-2026` acceptance result.  Current final-round
implementation and open gates are tracked in `PLAN.md`.

## Build / 构建

The contest evaluator runs the repository-root build target:

```bash
make all
```

期望输出：

- `kernel-rv`
- `kernel-la`

构建面向官方镜像 `zhouzhouyi/os-contest:20260510`，使用
`nightly-2025-01-18`，依赖已按离线源码方式准备。

评测会过滤隐藏路径；根 `Makefile` 会从可见的 `build-support/` 和 vendor
checksum 备份恢复 Cargo 构建元数据。根 `Dockerfile` 描述相同的官方镜像构建
环境。预编译第三方静态库不随仓库提交，lwext4 在 `make all` 中从 vendored C
源码构建。

## Documentation / 文档

- 当前状态和执行计划：`PLAN.md`
- 仓库工作规则：`AGENTS.md`
- 项目书 / 设计方案汇总：`docs/PROJECT_BOOK.md`
- AI 工具使用声明：`docs/AI_USAGE.md`
- 来源标注和第三方声明：`NOTICE.md`
- 文档授权声明：`docs/DOCUMENTATION_LICENSE.md`
- OJ 分数历史：`docs/oj-scores.csv`
- ByteOS 原始 README：`kernel/README.md`
- Wiki 知识库：`docs/wiki/index.md`；按 Cargo 包 / kernel 核心子域 / 工具链深入：
  `docs/wiki/modules/index.md`（结构校验：`make wiki-check`）

## Baseline / 基础版本

The kernel baseline is imported from `Byte-OS/ByteOS` at commit
`06171525001d73f8660c9fb23b11690b32cefe3d` under `kernel/`.

来源和授权说明记录在 `NOTICE.md`。

## License / 授权

除特别说明外，本仓库中队伍编写的源码修改按 Apache License 2.0 授权，见
`LICENSE`。

第三方组件保留上游许可证。技术文档和比赛报告材料按 CC BY-SA 4.0 授权，见
`docs/DOCUMENTATION_LICENSE.md`。

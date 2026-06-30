# OSKernel2026-X

2026 年 OS 内核实现赛道作品仓库。

Final submission branch: `main`

Final recorded OJ result:

- Commit: `31db3800a5bc45446f5b7483195590b73a996a54`
- Tag: `oj-1849-clone-burnerquar`
- Score: `1849.97`

Later commits on `main` may add documentation or compliance files; the recorded
OJ score above corresponds to the kernel tree at `31db380`.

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

## Documentation / 文档

- 项目书 / 设计方案汇总：`docs/PROJECT_BOOK.md`
- AI 工具使用声明：`docs/AI_USAGE.md`
- 来源标注和第三方声明：`NOTICE.md`
- 文档授权声明：`docs/DOCUMENTATION_LICENSE.md`
- OJ 分数历史：`docs/oj-scores.csv`
- ByteOS 原始 README：`kernel/README.md`

## Baseline / 基础版本

The kernel baseline is imported from `Byte-OS/ByteOS` at commit
`06171525001d73f8660c9fb23b11690b32cefe3d` under `kernel/`.

来源和授权说明记录在 `NOTICE.md`。

## License / 授权

除特别说明外，本仓库中队伍编写的源码修改按 Apache License 2.0 授权，见
`LICENSE`。

第三方组件保留上游许可证。技术文档和比赛报告材料按 CC BY-SA 4.0 授权，见
`docs/DOCUMENTATION_LICENSE.md`。

## Presentation / 演示

因为文件过大导致push失败，ppt以及视频文件见https://pan.baidu.com/s/1jEG2BiEqLUd4FMVP22AYXg?pwd=3322
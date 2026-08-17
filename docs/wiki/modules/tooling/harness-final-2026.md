# final-2026 harness（验证运行器）

决赛验证 harness：runner 分类、官方与聚焦运行边界、证据产出和扩展方式。
目录 [harness/final-2026/](../../../../harness/final-2026/)，共享入口
[common.sh](../../../../harness/common.sh)。harness 是验证入口，不是内核行为的
事实替代品；结果语义（GREEN/RED/TIME-RED/PROGRESS-GREEN）见
[verification.md](../../verification.md)。

## 职责与边界

- 固定容器、QEMU、镜像、超时、串口日志与 validator 形态，运行聚焦或官方
  验证并保留可审计证据。
- 不修改内核、官方测试或结果 marker；只记录与校验。
- 官方形态与聚焦形态有硬边界：诊断运行不得标为官方验收证据。

## 源码布局与入口

- [common.sh](../../../../harness/common.sh)：共享环境（TEST_GROUP/超时/内存/
  SMP、`check_kernel`、`fail`/`need_command`、cleanup）。
- [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)：
  官方入口；[run-focused-regression.sh](../../../../harness/final-2026/run-focused-regression.sh)、
  [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)、
  [run-cagent-smoke-*.sh](../../../../harness/final-2026/run-cagent-smoke-rv.sh)：
  聚焦入口。
- 测试注入：`install-*.debugfs`（镜像注入）、`*-testcode.sh`（guest 组脚本）、
  `*-repro.c`/`*-repro.sh`（复现程序与脚本）。
- 校验：[validate-buildstorm-evidence.py](../../../../harness/final-2026/validate-buildstorm-evidence.py)；
  资产：[verify-official-assets.sh](../../../../harness/final-2026/verify-official-assets.sh)、
  [qemu-921-rv-wrapper.sh](../../../../harness/final-2026/qemu-921-rv-wrapper.sh)。

## 依赖与调用关系

- runner 依赖：`2026OSImage-Pub/.local/`（official-assets、qemu-9.2.1、builds、
  logs）、固定 contest container、根产物 `kernel-rv`/`kernel-la`
  （[build](build.md)）。
- runner 的调用方：[PLAN.md](../../../../PLAN.md)（指定跑哪个）、
  [AGENTS.md](../../../../AGENTS.md)（gate 规则）、本 Wiki 各页的"验证入口"。
- validator 的调用方：run-official-final.sh（运行后校验）、人工核对。

## 关键数据结构与流程

一次运行的流程：准备/核验资产身份（SHA256/digest）→ 构建可注入镜像或使用官方
镜像 → 固定 QEMU 形态启动 → 捕获 serial.log + qemu-status + 元数据 →（官方）
跑 judge/validator → 证据归档到 `LOG_ROOT/RUN_ID`。关键数据结构是"证据目录"
（serial.log、QEMU 状态、命令元数据、judge 输出）与 marker 集合（
`BUILDSTORM_*`），语义见 [verification.md](../../verification.md)。

## Runner 分类

**官方（official）**

- [run-official-final.sh rv|la](../../../../harness/final-2026/run-official-final.sh)：
  唯一的官方形态入口。固定官方源码（`b5ec6ef8497e…`/tree
  `48bf2033…`）、contest container（两个 pinned digest）、QEMU 9.2.1、
  8 GiB、8 vCPU、`-snapshot`、平台 3,000 秒上限；镜像与归档按 SHA256 校验。
  输出目录含 serial.log、QEMU 状态、命令元数据与官方 judge 输出。
  `ALLOW_DIAGNOSTIC_IMAGE=1`/`ALLOW_DIAGNOSTIC_TIMEOUT=1` 才允许偏离并明确
  记录为 diagnostic。

**聚焦（focused，DIAGNOSTIC 类）**

- [run-focused-regression.sh](../../../../harness/final-2026/run-focused-regression.sh)：
  双架构聚焦矩阵（siginfo/futex-lost-wake/dma-bounce/signal-ppoll/wait4-chain/
  wait4-concurrent × {rv, la}），一次性镜像 + debugfs 注入，420 秒上限。
- [run-storage-contract.sh rv|la](../../../../harness/final-2026/run-storage-contract.sh)：
  C11 存储契约（ftruncate/pwrite/msync/flush），300 秒上限。
- [run-sigill-test-rv.sh](../../../../harness/final-2026/run-sigill-test-rv.sh) /
  [run-sigill-test-la.sh](../../../../harness/final-2026/run-sigill-test-la.sh)：
  C240 SIGILL 8 子项（default/custom/ignored/blocked-fault/kill + SEGV），
  240 秒上限；binary `sigill-test-rv/-la`（musl static），image
  `sigill-rv.img`/`sigill-la.img`。post-C11 为 RV 补齐 binary/injector/
  runner（此前只有 LA）。
- [run-cagent-smoke-rv.sh](../../../../harness/final-2026/run-cagent-smoke-rv.sh) /
  [run-cagent-smoke-la.sh](../../../../harness/final-2026/run-cagent-smoke-la.sh)：
  聚焦 CAgent 冒烟（不能替代官方 10/10）。
- [run-c12-cagent-first.sh rv|la](../../../../harness/final-2026/run-c12-cagent-first.sh)：
  C12 OJ-shape 诊断（DIAGNOSTIC，绝不等于官方）——官方镜像独立副本直写
  （无 `-snapshot`），OJ 命令形态（RV `-m 16G -smp 8` virtio-mmio、LA
  `-m 36G -smp 12` virtio-pci）、QEMU 9.2.1、3,000 秒平台上限；CAgent
  END/code 0 + toolchain/minibuild OK 后提前终止（RV 再观察 timed build
  窗口，LA 短宽限避免已知 SIGSEGV 洪泛）；本地镜像与 OJ 镜像 marker 已被
  证明不完全一致，结果只标 oj-shape-diagnostic。
- 诊断复现脚本（`run-*-repro.sh`/`*-repro.sh`、`*-testcode.sh`）与
  `install-*.debugfs`：单一故障签名的确定性复现。
- [run-e572f6c-buildstorm.sh rv|la](../../../../harness/final-2026/run-e572f6c-buildstorm.sh)：
  C15 BuildStorm OJ-shape 诊断（DIAGNOSTIC；outer cap 可 >3,000 s，每个
  此类运行标 `DIAGNOSTIC_NON3000`，绝不称 OJ 等价）——官方镜像副本直写
  （无 `-snapshot`）、OJ 命令形态、QEMU 9.2.1；CAgent END/code 0 +
  toolchain/minibuild OK 后提前终止（RV `BUILDSTORM_BEGIN + TIMED_WINDOW`，
  LA minibuild OK + `LA_GRACE`）。`CAPTURE_MONITOR=1`（2026-08-17）附加
  `-monitor unix:`，stallprobe 冻结 marker（`KERNEL-FREEZE-DETECTED`）出现
  时保存 `info cpus` + 每核 `info registers` + `info virtio` 到
  monitor-freeze.txt（[monitor-query.py](../../../../harness/final-2026/monitor-query.py)）；
  该运行标 `MONITOR_TAGGED`——带 monitor 的 OJ 资源形态诊断，官方 OJ 命令
  无 monitor，永不为官方。冻结 marker 本身不触发 watcher 提前终止；
  `panic:`/`EXEC-SLOT-MISS` 仍立即停止。

**辅助**

- [validate-buildstorm-evidence.py](../../../../harness/final-2026/validate-buildstorm-evidence.py)：
  校验 `BUILDSTORM_TOOLCHAIN ok`/`MINIBUILD ok`/`COMPILE mode=multi ok=true`、
  架构、8 核、elapsed time、产物大小、fatal 签名、组完成顺序与关机。
- [validate-c12-cagent-first.py](../../../../harness/final-2026/validate-c12-cagent-first.py)：
  校验 CAgent-first（START 顺序、END、code 0、十 testcase 恰各一次全 pass、
  官方 judge 10/10、toolchain/minibuild 仍过、OJ 内存/核数形态、无 panic/
  EXEC-SLOT、0/143 终止）。
- [verify-official-assets.sh](../../../../harness/final-2026/verify-official-assets.sh)、
  [qemu-921-rv-wrapper.sh](../../../../harness/final-2026/qemu-921-rv-wrapper.sh)/
  la-wrapper：资产与 QEMU 身份核验。
- 自测：[test-run-official-final-paths.sh](../../../../harness/final-2026/test-run-official-final-paths.sh)、
  [test-validate-buildstorm-evidence.sh](../../../../harness/final-2026/test-validate-buildstorm-evidence.sh)、
  [test-c12-validator-negative.sh](../../../../harness/final-2026/test-c12-validator-negative.sh)
  （C12 validator 负向：顺序颠倒/缺重复 testcase/reject/缺 END/错内存核数/
  snapshot/panic/124/分类等 16 项必须 RED）。

## 官方与聚焦运行边界

- 官方运行：固定一切身份（源码、镜像、容器、QEMU、内存/CPU、-snapshot、
  outer timeout=3000）。任何不同 outer timeout 的本地运行必须标为 diagnostic。
- 聚焦运行：允许自定义镜像注入与较短超时，只证明声明范围；聚焦 GREEN 不
  自动提升为全局 GREEN。
- guest 内部更长的命令守卫（14,400 秒）只是内层安全界，不覆盖平台限制。
- 同一容器不并行运行两套 QEMU（focused runner 注释明确"official 运行在飞时
  勿跑"）。

## 证据产出

- 每次运行创建独立目录（`LOG_ROOT/RUN_ID`，默认
  `2026OSImage-Pub/.local/logs/`）：serial.log、QEMU 退出状态、命令元数据、
  hash、judge 输出。
- 聚焦二进制注册在 `2026OSImage-Pub/.local/builds/focused-binaries-20260809/`；
  官方资产在 `2026OSImage-Pub/.local/official-assets/b5ec6ef8/`。
- 验收结论回链 [PLAN.md](../../../../PLAN.md) 与相应 packet，harness 只留证据。

## 不变量与并发

- 证据身份三要素：源码/commit、容器、QEMU/镜像——缺一即 diagnostic。
- 不做联网校验；所有资产 SHA256 钉死；marker 由 validator 强校验，不手工
  认定。

## 架构和配置差异

- rv/la 使用各自的官方镜像（sdcard-rv-pub.img / sdcard-la-pub.img，SHA256
  钉死）、QEMU 可执行与 QEMU 参数形态（virtio-blk-mmio vs virtio-blk-pci）。

## 修改指南与影响面

- 新增聚焦用例：写 testcode（组脚本替换）+ `install-*.debugfs` + 可选的
  repro C 源，注册进 `run-focused-regression.sh` 的 TESTS 列表或独立
  `run-*.sh`；二进制放入 focused-binaries 目录并记录来源。
- 修改官方 runner：必须保持身份核验语义（digest/SHA256/超时），并用
  `test-run-official-final-paths.sh` 自测。

## 验证入口

- 本页即验证入口的目录：官方 [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)、
  聚焦 [run-focused-regression.sh](../../../../harness/final-2026/run-focused-regression.sh)、
  存储契约 [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)。
  具体跑哪个由 [PLAN.md](../../../../PLAN.md) 指定。

## 已知限制与证据

- QEMU 9.2.1 是提交参考版本；其他版本结果只能诊断（
  [verification.md](../../verification.md)）。
- 物理板（VisionFive 2 / 2K1000LA）无板级 harness，未验收。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 新增/删除 runner 时同步更新本页分类表与 [subsystems.md](../../subsystems.md)
  的 harness 小节。
- 资产 SHA256 或容器 digest 变化必须先改 `run-official-final.sh` 与
  `verify-official-assets.sh`，再改本页。

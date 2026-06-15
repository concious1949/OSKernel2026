# PLAN — OS 内核实现赛 · 主计划与衔接锚

> 这是精简工作流后的**唯一活跃主文档**。新会话/新模型接手先读它 + `docs/PLAYBOOK.md`（硬核环境教训）+ `docs/oj-scores.csv`（分数史）。
> 最近更新：2026-06-15（TASK-024 softfloat 落地后；Hermes 多 agent 编排已退役）。

## 0. 工作流（已精简）

- **Claude**：定策略、选下一个目标、写验收标准、把关红线。
- **本机 Codex（goal 模式）**：在 Mac 上实现代码。所有编程在本机进行。
- **远端 WSL**（`ssh -p 22 lenovo@100.92.143.96`，x86_64）：**只跑回归/模拟**，用官方镜像 `zhouzhouyi/os-contest:20260510`。
- **代码送到远端**：Mutagen `oskernel-sync`（Mac `/Users/.../内核实现赛` ↔ 远端 `/home/lenovo/oskernel2025-x`）。
- **OJ 提交永远是人点。** 远端无 GitLab 凭据，`git push` 从 Mac。

## 1. 现状坐标（2026-06-15）

- 分支 `main` @ `0d08d56`（Merge TASK-024 softfloat），`main:kernel == a29c4ef…`。已 push origin/main。
- Tags：`oj-712-floor`、`oj-1296-floor`、`oj-glibcrv-floor`(=0d08d56)。
- **分数态势**：
  - banked 高分 **1296.25**（tag `oj-1296-floor`，kernel tree `116cdcf8`）**含水分**：LTP-glibc-la 靠 garbage overflow（bind06=1.36e9 等）顶 ~500 CAP，**非真过**；当时 rv-glibc 整列=0、真实 LTP musl/rv=0。
  - `main` = **诚实线（~1010）+ TASK-024 rv-glibc 真增益**。**仍低于 1296.25**（诚实估分，未越）。**未提交 OJ**，`OJ-READY.md` = HOLD。
- **TASK-024 已落地真增益**（官方镜像、clean build、实测）：rv-glibc 原本 0 分整列，现 busybox-glibc 55/55、lua-glibc 9、libctest-musl 190 Pass!、libcbench/iozone/lmbench 均真跑到 END。basic-4 四象限全绿。

## 2. 长期计划（按 ROI；目标=诚实总分真越 1296.25 并继续上探）

> 每一步都过同一道门：clean build → `file kernel-rv`=soft-float → basic-4 不回归（RV ≥240s）→ 目标组实测 delta 为正。**绝不灌 garbage TBROK，绝不伪造/削弱 harness。**

- **P1 稳定性 + LTP 地基（最高 ROI，当前焦点）**
  1. 修 **RV `ltp-musl` 内核 panic**：`[Core 0] panic: 'kernel page error: 0xffffffcd7d155000 sepc: 0xffffffc080268fb4'`（ltp-glibc 跑完后、ltp-musl 第 ~15 例）。解锁 rv-musl 整条 LTP。
  2. 修 **LA `ltp-glibc` stall**（600s 无输出，老毛病）。解锁 la LTP，把 1296 的 garbage 换成真过。
  3. **LTP TBROK 根因分类**：当前两边都是少量真 TPASS（rv-glibc 116、la-glibc 103）+ 海量 garbage TBROK（13万/28万，多为 overlay/umount EINVAL、缺 /proc、设备节点、缺 syscall）。先修**命中最多**的基础设施 blocker —— 一个 infra 修复常一次解锁几十例。原始日志：远端 `~/oskernel-artifacts/full-{rv,la}.log.gz`。
- **P2 LTP 广度 × 四象限**：按类（syscalls/fs/mm/ipc/sched）逐项补内核缺口，每例 harness 实测确认。musl LTP 是**可达的大池**（历史判断："musl LTP works；glibc 是更小的一侧"）。把 rv-glibc/rv-musl/la-glibc/la-musl 四条 LTP 列诚实拉起。
- **P3 perf 与收尾组**：lmbench/iozone/libcbench 调优（延迟/吞吐计分）；LA-glibc busybox 27/55 补齐；可回收 `wip/TASK-028`(network)/`wip/TASK-029`(perf)/`wip/TASK-027`(ltp) 里的工作。
- **P4 提交合规**：设计文档 + **AI 使用声明（赛规强制）** + ≥8 次提交节奏 + 干净仓库；诚实实测**稳过 1296.25** → 写 GO 版 `OJ-READY.md` → 人点提交。

## 3. 铁律（红线）

1. **basic-4 非回归强制**：rv-glibc/rv-musl/la-glibc/la-musl 四象限 basic 必须全绿。任一退化 → 停，不许合 main。
2. **真实输出**：绝不伪造、绝不削弱/跳过/绕过 harness；LTP 只认真 TPASS/真整例，**不认 garbage TBROK 溢出**。
3. **OJ 人点**：写好 `OJ-READY.md` + 通知即可，绝不自动提交。
4. **保护已 banked 提交**：`oj-1296-floor`(kernel `116cdcf8`) 是受保护的提交锚，别覆盖；新工作产生新 kernel 树是预期内的。
5. **假阴性铁律**：增量编译会悄悄链旧 hard-float 对象、产出"看着 soft-float 实则崩 139"。任何信任的跑之前先 `file kernel-rv` 确认 `soft-float`；存疑 `rm -rf kernel/target` 重编。
6. **Codex 执行纪律**：不悄悄扩范围、不做架构/baseline 决策、同一测试失败两次或涉及 >3 模块或触及 license/测点解读不清 → 升级给 Claude/人。
7. **雷区**：不要碰 cancel-signal-futex 路径（历史上 RV basic 712→289 崩盘，`wip/quarantine-rvcancel-91eb559`）。

## 4. 构建 & 回归 recipe（远端 WSL，官方镜像）

**`make clean` 是坏的**（顶层没传 `PLATFORM`）。干净构建用 `rm -rf kernel/target`：

```bash
# 干净构建（双架构）
docker run --rm --network none -e RUSTUP_TOOLCHAIN=nightly-2025-01-18 \
  -v /home/lenovo/oskernel2025-x:/workspace -w /workspace zhouzhouyi/os-contest:20260510 \
  bash -lc 'rm -rf kernel/target kernel-rv kernel-la kernel/mount.img; make -B all; \
            file kernel-rv kernel-la; readelf -h kernel-rv | grep -i flags'
# 期望：kernel-rv = "RVC, soft-float ABI"；kernel-la = LoongArch

# basic-4 门（RV 慢，给够 ≥240s；真·OJ 镜像在 ~/Downloads/oscomp-sdcard/）
docker run --rm --network none -v /home/lenovo/oskernel2025-x:/workspace -w /workspace \
  -v /home/lenovo/Downloads/oscomp-sdcard:/oj zhouzhouyi/os-contest:20260510 \
  bash -lc 'TIMEOUT_SECONDS=240 TEST_IMAGE=/oj/sdcard-rv.img TEST_IMAGE_LAYOUT=nested \
            EXPECTED_GROUPS=basic-glibc,basic-musl bash harness/run-rv.sh'   # run-la.sh 同理

# 全量回归（双架构并行，长尾 LTP）：见历史脚本思路——TIMEOUT_SECONDS=6600 STALL=600，
# EXPECTED_GROUPS 全列；从 transcript 自己逐组统计（不要信 harness 最后那行判定）。
```

**逐组打分器**（去 CRLF，按 group 计 success/Pass!）：
```awk
{ sub(/\r$/,"") }
/#### OS COMP TEST GROUP START / { g=$7; next }
/#### OS COMP TEST GROUP END / { g=""; next }
g!="" && /success$/ { s[g]++ }  g!="" && /^Pass!$/ { p[g]++ }
END { for (k in s) print k, "success="s[k]; for (k in p) print k, "Pass!="p[k] }
```
LTP 计数：`grep -c "RUN LTP CASE" / "TPASS" / "TFAIL" / "TBROK"`（TBROK 海量=单例刷屏 garbage，非真过）。

## 5. 已知问题（P1 入口）

- **RV `ltp-musl` 内核 panic**：kernel page error `sepc 0xffffffc080268fb4`。用 `kernel-rv` 符号 `addr2line`/`nm` 定位该地址所在函数。
- **LA `ltp-glibc` stall**：600s 无输出被杀；历史多次记载。

## 6. 知识与证据指针

- 分数史：`docs/oj-scores.csv`
- 证据包：`review_packets/`（含 `2026-06-15-TASK-024-softfloat-full-regression.md`、`2026-06-14-TASK-027-ltp-sweep-batch1.md`）
- 硬核环境教训：`docs/PLAYBOOK.md`；决策史：`DECISION_LOG.md`
- TASK-024 FPU 根因（落地修复的原理，设计文档素材）：`docs/task024-fpu-findings.md`
- 远端留底原始回归日志：`~/oskernel-artifacts/full-{rv,la}.log.gz`、`mygate-*.log.gz`
- 提交闸门状态：`OJ-READY.md`（当前 HOLD）
- 远端执行/同步细节：`REMOTE_EXECUTION.md`；提交流程：`GIT_WORKFLOW.md`；赛题/测点：`contest_capture/`

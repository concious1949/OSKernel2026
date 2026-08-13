# 生命周期与 watchdog（lifecycle-watchdog）

initproc 测试组流程、全局/子任务超时看门狗与关机路径：一轮官方运行如何从
init 到全部组完成再到关机。核心源码
[kernel/kernel/src/tasks/initproc.rs](../../../../kernel/kernel/src/tasks/initproc.rs)、
[kernel/kernel/src/watchdog.rs](../../../../kernel/kernel/src/watchdog.rs) 与
[kernel/kernel/src/shutdown.rs](../../../../kernel/kernel/src/shutdown.rs)。

## 职责与边界

一轮运行的生命周期编排：initproc 按组调度测试、watchdog 分层超时（全局 + 子
任务）、fatal 条件与关机路径。不包含任务机制本身
（[tasks-process](tasks-process.md)），但通过 `kill_all_tasks`/exit_code 与
之协作；验收语义（正常完成 marker/关机顺序）由
[harness-final-2026](../tooling/harness-final-2026.md) 判定。

## 源码布局与入口

- [initproc.rs](../../../../kernel/kernel/src/tasks/initproc.rs)：组发现与
  编排、组/任务预算、隔离名单、`kill_all_tasks`。
- [watchdog.rs](../../../../kernel/kernel/src/watchdog.rs)：全局与子任务
  deadline、`check_*_from_timer`。
- [shutdown.rs](../../../../kernel/kernel/src/shutdown.rs)：关机路径。
- [panic.rs](../../../../kernel/kernel/src/panic.rs)：panic 处理与 `!TEST
  FINISH!` marker。

## 依赖与调用关系

- 依赖包：[executor](../packages/executor.md)（任务枚举/退出）、
  [fs](../packages/fs.md)（测试脚本发现）、polyhal（timer）、
  [sync](../packages/sync.md)（WATCHED_USER_TASKS 锁）。
- 调用方：main.rs 的 Timer trap（`arm_watchdog_tick`/deadline 检查）、
  [boot-trap](boot-trap.md) 的启动序列；本子域是唯一关机协调者。

## 关键数据结构与流程

核心结构即下方各节：组预算表、`GLOBAL_DEADLINE_NS`/`wall_deadline_ns`、
`WATCHED_USER_TASKS` 与关机调用点。修改超时语义前先读
[verification.md](../../verification.md) 的结果标签与平台 3,000 秒限制。

## Initproc 测试组流程

- `initproc()` 发现测试脚本（`/glibc/buildstorm_testcode.sh` 组脚本等）、按组
  运行用户程序、输出组标记。
- 组预算 `group_budget`（basic 180s、ltp=全局、buildstorm=全局、cagent
  600s…）、单任务预算 `task_budget`（ltp 15s、cagent 90s）、30s heartbeat。
- C12 起组序为 …ltp → cagent → buildstorm（CAgent-first）：官方 cagent 脚本
  十个用例并行、脚本内单用例超时上限 35s，600s/90s 预算覆盖整批 + 慢 QEMU
  余量；OJ 镜像上 cagent 曾因不在 `GROUP_ORDER` 中而排在永不完成的 buildstorm
  之后（CAgent NOT REACHED，见 C12 packet）。
- 超时 → `kill_all_tasks(WATCHDOG_EXIT_CODE=124)`；每 LTP case 前
  `kill_all_tasks(REAPER_EXIT_CODE=137,16)` 清理。
- C13（2026-08-12）：`kill_all_tasks` 对持有 execution token（另一核正在
  轮询）的任务跳过 `exit` —— 绝不释放运行中任务的帧（否则 buddy
  `clear_used` panic / 读回垃圾）；drain 下一轮在任务空闲后安全退出。
- LTP 隔离名单 `ltp_case_quarantined` + `zero_yield_budget_burner`（历史问题
  用例，见 [history.md](../../history.md) 的 C 阶段）。
- 完成或明确 fatal 条件后 `kill_all_tasks` + `shutdown()`。

## Watchdog 机制（watchdog.rs）

- 全局：`GLOBAL_DEADLINE_NS`/`GLOBAL_DEADLINE_FIRED`；`arm_global_deadline_after`/
  `disarm_global_deadline`。initproc 默认 `GLOBAL_DEADLINE_SECS=6600`，可用
  `/.watchdog_global_deadline_secs` 覆盖。`check_global_deadline_from_timer`
  在 Timer trap 中调用，到点且未 fired 则打印后 `shutdown()`。
- 子任务：`CHILD_TASK_BUDGET_NS` + `CHILD_TASK_BUDGET_EXEMPT_ID`；每任务
  `wall_deadline_ns`（`set_wall_deadline_after`）。
- `check_user_task_deadlines_from_timer` → `UserTask::check_wall_deadline_from_timer`：
  定时器上下文中**零分配**（try_lock、CAS 置 0、exit_code=124、
  `try_clear_child_tid_from_timer`、`signal_parent_from_timer`）——注释明确
  heap 自旋锁在中断上下文重入会死锁（LA-LTP wedge）。
- `WATCHED_USER_TASKS: Mutex<Vec<Weak<UserTask>>>`，`register_user_task` 里
  prune 死弱引用（把 dealloc 移出 IRQ 路径）。

## 关机路径（shutdown.rs + panic.rs）

- LoongArch：写 GED（`0x100e001c|VIRT_ADDR_START` 写 0x34）后 `idle 1` 循环；
  其余架构 `polyhal::instruction::shutdown()`。
- 调用点：`panic_handler`（先打 `!TEST FINISH!`，panic 内不碰堆锁）、
  `check_global_deadline_from_timer`、initproc 末尾。
- 验收语义：正常完成 marker、退出状态与关机顺序由
  [validate-buildstorm-evidence.py](../../../../harness/final-2026/validate-buildstorm-evidence.py)
  判定（[verification.md](../../verification.md) 的 BuildStorm 小节）。

## 不变量与并发

- 定时器 IRQ 上下文：禁止分配、只用 try_lock 与原子（与
  [kernel](../packages/kernel.md) 的不变量一致）。
- `GLOBAL_DEADLINE_FIRED` 防重复关机；watchdog 计时与 initproc 组预算互不
  覆盖（全局 vs 子任务分层）。

## 架构和配置差异

- 定时器武装：RV `set_next_timer(+10ms)`；LA `csrwr` 写 TICLR(0x41)，
  `(freq/100)&!3|1`。
- 关机：LA GED 寄存器 vs 其余 `polyhal::instruction::shutdown()`。

## 修改指南与影响面

- 预算/超时参数改动直接影响官方运行是否超时或被误杀：从确定性失败案例
  （watchdog repro）开始，改动结果回链 [PLAN.md](../../../../PLAN.md)。
- 修改 IRQ 上下文代码必须保持零分配约束。

## 验证入口

- [buildstorm-watchdog-repro.sh](../../../../harness/final-2026/buildstorm-watchdog-repro.sh) +
  [run-buildstorm-watchdog-rv.sh](../../../../harness/final-2026/run-buildstorm-watchdog-rv.sh)；
  官方形态 [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)
  （3,000 秒平台限制下的完整组流程）。
- C12 OJ-shape 诊断：
  [run-c12-cagent-first.sh](../../../../harness/final-2026/run-c12-cagent-first.sh) +
  [validate-c12-cagent-first.py](../../../../harness/final-2026/validate-c12-cagent-first.py)
  （RV 16G/8vCPU、LA 36G/12vCPU、无 -snapshot、CAgent 先于 BuildStorm、
  参考 judge 10/10；结果仅标 oj-shape-diagnostic）。

## 已知限制与证据

- Executor panic 否定整轮正常关机（[incidents.md](../../incidents.md) 第一条），
  与 watchdog 超时是不同故障签名。
- 官方平台总限制 3,000 秒覆盖 watch 参数；本地其他超时只算 diagnostic
  （[verification.md](../../verification.md)）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 组预算表（group_budget/task_budget）变化同步更新本页与
  [tasks-process](tasks-process.md) 的 initproc 小节。

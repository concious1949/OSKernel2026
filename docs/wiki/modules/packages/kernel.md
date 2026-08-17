# kernel（内核主包）

竞赛内核主体：主/次核入口、trap 分发、任务与进程生命周期、ELF 加载、系统调用、
watchdog、init 测试流程和关机协调。依赖所有共享 crate 与驱动 crate。源码在
[kernel/kernel](../../../../kernel/kernel/)。

## 职责与边界

- 唯一真正"连接一切"的包：通过 `polyhal_boot::define_entry!(main, secondary)`
  提供双架构入口，串起 runtime/devices/fs/tasks/syscall/user/watchdog。
- 不重复实现共享层（堆、帧、调度、设备、文件系统后端），全部委托给
  [crates 层](../index.md) 与 [filesystem 层](../index.md) 的包。
- feature 约定：`net` 开启网络；`stallprobe`/`c11diag`/`execslotdiag`/
  `c13diag` 是诊断插桩，**禁止**进入官方候选构建。`execslotdiag` 传播
  executor crate 的同名 feature（`current_task()` 的 `track_caller`
  调用点报告，C15 2026-08-17）。

## 源码布局与入口

- [main.rs](../../../../kernel/kernel/src/main.rs)：主核/次核启动序列与
  `_interrupt_for_arch` 钩子（见 [boot-trap](../kernel/boot-trap.md)）。
- [tasks/](../../../../kernel/kernel/src/tasks/)：`mod.rs`（任务层入口与
  re-export）、`task.rs`（`UserTask`/PCB/TCB）、`exec.rs`（exec 与 ELF 加载）、
  `elf.rs`（ELF 解析与相对重定位）、`initproc.rs`（测试组流程）、`memset.rs`
  （地址空间）、`filetable.rs`（fd 表）、`shm.rs`（System V 共享内存）、
  `stack.rs`（初始栈与 argv/auxv）、`async_ops.rs`（等待原语与 futex）。
- [syscall/](../../../../kernel/kernel/src/syscall/)：`mod.rs`（分派与用户指针
  拷贝）、`fd.rs`（fd 全家族）、`mm.rs`（brk/mmap/munmap/mprotect/msync/
  mincore）、`task.rs`（exec/clone/wait4/futex/signal 相关）、`signal.rs`、
  `time.rs`（时钟与 timer）、`socket.rs`（AF_INET/AF_UNIX）、`shm.rs`、`sys.rs`
  （杂项）、`types/`（mm/poll/signal/time 的辅助类型）。
- [user/](../../../../kernel/kernel/src/user/)：`mod.rs`（用户态入口、
  `user_cow_int` 页故障修复）、`entry.rs`（syscall 循环与信号打断语义）、
  `signal.rs`（信号帧构造）、`socket_pair.rs`（AF_UNIX socketpair）。
- 其他：`watchdog.rs`、`shutdown.rs`、`panic.rs`、`logging.rs`、`consts.rs`、
  `socket.rs`、`diag.rs`、`stallprobe.rs`、`utils/`（hexdump、`UserRef`）。

## 依赖与调用关系

- 第一方 workspace 依赖：devices、executor、polyhal、polyhal-boot、
  polyhal-trap、libc-types、sync、runtime、fs、vfscore、kvirtio、
  kgoldfish-rtc、kramdisk、general-plic、ns16550a。
- 第三方：log、xmas-elf、async-recursion、bit_field、hashbrown、futures-lite、
  syscalls（git jasonwhite）、lose-net-stack（git byte-os，feature `net`）。
- 被谁调用：无 crate 依赖本包；它是最终产物（`kernel-rv`/`kernel-la`）。
- 驱动链接约定：构建时 `kernel/build.rs` 按 `CARGO_CFG_TARGET_ARCH` + `BOARD`
  生成链接脚本，`scripts/config.mk` 的 `--cfg driver="kvirtio"` 决定哪些驱动
  被链接（linkme `DRIVERS_INIT` 只收集被链接者），见 [build](../tooling/build.md)。

## 关键数据结构与流程

- `UserTask { task_id, process_id, page_table, pcb: Arc<Mutex<ProcessControlBlock>>,
  parent: RwLock<Weak>, tcb: RwLock<ThreadControlBlock>, execution_token,
  wall_deadline_ns, ... }`；PCB 含 memset、fd_table、credentials、
  `sigaction:[SigAction;65]`、futex_table、shms、timer、threads、exit_code。
- 启动流程（main → secondary）与 trap 分发见
  [boot-trap](../kernel/boot-trap.md)；exec/clone/exit/wait 见
  [tasks-process](../kernel/tasks-process.md)。
- `syscall()` → `syscall_inner` 巨型 match（约 250 个 Sysno，含 x86_64 专属与
  LA clone 参数序 cfg 分支），用户指针经 `copy_from_user`/`copy_to_user` 逐页
  校验并触发 COW/demand-page（[syscalls](../kernel/syscalls.md)）。
- C15 写 bounce（2026-08-16）：`sys_write`/`sys_writev`/`sys_pwrite` 对普通
  文件先把用户缓冲拷贝进 ≤64 页连续 kernel bounce（`SYS_WRITE_BOUNCE_PAGES`，
  `FrameReleaseClass::WriteBounce`）再进入 VFS——EXT4_GLOBAL 临界区内不再有
  用户缺页（fault 解析会 re-enter readat 申请同一把锁，focused timed-build
  冻结类）。write 分块循环、writev 合并单写（超限短写）、pwrite 显式偏移；
  `read_user_bytes` 为 `copy_from_user` 的公开包装。
- `check_wall_deadline_from_timer`：定时器上下文内全 alloc-free
  （try_lock + CAS，超时置 exit_code=124），见
  [lifecycle-watchdog](../kernel/lifecycle-watchdog.md)。

## 不变量与并发

- 定时器 IRQ 内禁止分配（堆自旋锁重入死锁——panic.rs/watchdog.rs/stallprobe.rs
  多处注释），只用 `try_lock` 与原子操作。stallprobe `freeze_check` 的
  IRQ 路径零分配且**不调用 `current_task()`**（2026-08-16 `182906Z`
  空槽位 unwrap panic 已归因为该探针自触发，2026-08-17 修正）：改记录
  `current_task_slot_snapshot()` 槽位类 + 被中断 hart 的 trapframe
  （SEPC/SP/用户内核态）。
- 中断开关点：主核 `int_disable()` 在 `runtime::init` 之前、`int_enable()` 在
  `tasks::init()` 之后；次核等 `executor_inited()` 再开中断（防未初始化
  executor 时 timer trap 打到 `current_task()`）。
- unsafe 假设：`UserRef`/`copy_from_user` 直解引用用户地址（SUM 位 + 共享页表），
  缺页由 `fixup_kernel_fault`/`user_cow_int` 修复，VMA 不存在或非 U 权限则
  `supervisor_fault_fatal`；`force_cx_ref` 返回 `&'static mut TrapFrame`；
  `frame_alloc_persist` 的页表帧永不回收。

## 架构和配置差异

- [main.rs](../../../../kernel/kernel/src/main.rs)：
  `arm_watchdog_tick`（LA 写 TICLR CSR 0x41，RV `set_next_timer(+10ms)`）、
  `raw_exception_code`（ESTAT 0x5 vs scause）、次核 `init_secondary`（仅 LA）。
- [shutdown.rs](../../../../kernel/kernel/src/shutdown.rs)：LA 写 GED
  `(0x100e001c|VIRT_ADDR_START)` 值 0x34 后 idle；其余走
  `polyhal::instruction::shutdown()`。
- [user/signal.rs](../../../../kernel/kernel/src/user/signal.rs)：`SIGNAL_RESTORER_CODE`
  按架构（rv64 `li a7,139; ecall`，la64 `li.w $a7,139; syscall 0`），
  `SA_RESTORER` 与 `fence.i` 仅 RV。
- [tasks/initproc.rs](../../../../kernel/kernel/src/tasks/initproc.rs)：动态链接器
  探针路径 `ld-linux-riscv64-lp64d.so.1` vs `ld-linux-loongarch-lp64d.so.1`。
- 大量 x86_64 专属 syscall 分支（本仓库不使用）；链接脚本基址按架构/板卡不同
  （kernel/build.rs）。

## 修改指南与影响面

- 本包任何改动都是内核级改动：从确定性失败案例开始，最小共享修改，聚焦 +
  双架构累计验证（[AGENTS.md](../../../../AGENTS.md) 工作规则）。
- 跨模块修改（exec 与 syscall、watchdog 与 initproc）先读对应子域页的调用链，
  再动手。
- 诊断 feature（stallprobe/c11diag）永不进官方构建：改完必须确认官方构建
  feature 列表干净。

## 验证入口

- [run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)
  （官方形态双架构）、[run-focused-regression.sh](../../../../harness/final-2026/run-focused-regression.sh)
  （聚焦回归矩阵）、[run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)、
  [run-c11-repro-rv.sh](../../../../harness/final-2026/run-c11-repro-rv.sh)
  与 [c14-wait-and-run.sh](../../../../harness/final-2026/c14-wait-and-run.sh)
  （c11diag 诊断；C14 round-2 起 syscall 层 [C14K] 记录携带
  pid/fd/path_hash/真实偏移/前后哈希，由
  [analyze-c14-serial.py](../../../../harness/final-2026/analyze-c14-serial.py)
  按 path_hash+偏移+长度+时间序配对，歧义报 AMBIGUOUS；round-3 起识别
  `.temp-archive/` 临时归档路径，并对"归档写入存在但 shadow 未绑定"报
  PROBE-BIND-MISS）。具体跑哪个由
  [PLAN.md](../../../../PLAN.md) 指定。

## 已知限制与证据

- Executor `current_task()` panic（RV 某后续组，`unresolved`）与 Libcore archive
  corruption（`unresolved`）是本包相关的主要未决故障，证据边界见
  [incidents.md](../../incidents.md) 与
  [C11 packet](../../../../review_packets/2026-08-10-c11-libcore-integrity/README.md)。
- 当前候选、gate 与下一步始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 子域页（boot-trap/tasks-process/memory/syscalls/user-signal/networking/
  lifecycle-watchdog）与本页互为导航：改动本包结构时同步检查这 7 页与
  [modules/index.md](../index.md)。
- 每次 `make wiki-check` 校验结构与链接；产物契约变化走
  [build](../tooling/build.md) 页维护。

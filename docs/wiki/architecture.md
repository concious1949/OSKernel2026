# 高层架构

本文描述可从当前源码入口确认的结构。候选身份、实时 gate 和下一步始终见
[PLAN.md](../../PLAN.md)；项目背景与来源见 [PROJECT_BOOK.md](../PROJECT_BOOK.md)。

## 构建到入口

仓库根 [Makefile](../../Makefile) 将 `riscv64-qemu` 和 `loongarch64-qemu`
分别映射为 `kernel-rv` 与 `kernel-la`。内核侧的 [Makefile](../../kernel/Makefile)
和 [config.mk](../../kernel/scripts/config.mk) 选择目标三元组、架构、板型、根文件系统
与驱动集合。

内核的 Rust 入口位于 [main.rs](../../kernel/kernel/src/main.rs)。文件末尾通过
`polyhal_boot::define_entry!(main, secondary)` 连接主核与次核入口，具体架构启动
细节由 `polyhal-boot`/`polyhal` 层提供。

## 启动与内核初始化

主核入口按可见调用顺序完成：

1. 关闭中断并调用 `runtime::init()` 初始化内核堆。
2. 注册页表页分配器，并将平台报告的物理内存区加入 frame allocator。
3. 准备静态驱动，遍历 FDT 发现设备，再注册设备 IRQ。
4. 调用 `fs::init()` 挂载根文件系统与运行时文件系统。
5. 调用 `tasks::init()` 初始化 executor 并创建 init 任务。
6. 设置 timer/watchdog，开启中断并进入 `tasks::run_tasks()`。

次核入口同样在 [main.rs](../../kernel/kernel/src/main.rs)。它等待 executor 完成初始化，
然后设置定时器、开启中断并进入任务循环，避免中断早于 executor 初始化造成启动竞态。

## 进程与线程

[tasks/mod.rs](../../kernel/kernel/src/tasks/mod.rs) 是任务层入口，公开 `UserTask`、
进程内存区域和等待原语，并把新用户程序交给
[exec.rs](../../kernel/kernel/src/tasks/exec.rs) 加载。具体任务状态与进程控制块在
[task.rs](../../kernel/kernel/src/tasks/task.rs)。

[initproc.rs](../../kernel/kernel/src/tasks/initproc.rs) 创建竞赛环境的 init 流程，
发现测试脚本、按组运行用户程序、输出组标记，并在完成或明确 fatal 条件后进入关机。
用户态执行循环与 trap 后的返回路径位于
[user/entry.rs](../../kernel/kernel/src/user/entry.rs)。

## 调度

[tasks/mod.rs](../../kernel/kernel/src/tasks/mod.rs) 以平台发现的 CPU 数初始化
`DEFAULT_EXECUTOR`，主核和已启动次核都运行 executor。异步任务、线程创建、
yield、当前任务和任务映射的实现集中在
[crates/executor](../../kernel/crates/executor/)；核心循环见
[executor.rs](../../kernel/crates/executor/src/executor.rs)。timer trap 还负责
watchdog 检查和 TLB epoch 检查。

## 内存

[runtime/heap.rs](../../kernel/crates/runtime/src/heap.rs) 提供 IRQ-safe buddy heap，
[runtime/frame.rs](../../kernel/crates/runtime/src/frame.rs) 管理物理页框。
[tasks/memset.rs](../../kernel/kernel/src/tasks/memset.rs) 维护用户地址空间的内存区域、
文件映射元数据和映射跟踪；页故障、COW 以及内核访问用户地址时的可恢复 fault
入口可从 [main.rs](../../kernel/kernel/src/main.rs) 进入任务内存逻辑。

## 系统调用

系统调用总入口与编号分派在 [syscall/mod.rs](../../kernel/kernel/src/syscall/mod.rs)。
文件描述符、内存映射、进程任务、信号、时间和 socket 等实现分别位于同目录的
`fd.rs`、`mm.rs`、`task.rs`、`signal.rs`、`time.rs` 和 `socket.rs`。用户指针在
分派层按页检查并在需要时触发读映射或 COW 写映射。

## 文件系统

[filesystem/fs](../../kernel/filesystem/fs/) 提供内核使用的文件、目录项、路径和 pipe
抽象，[vfscore](../../kernel/filesystem/vfscore/) 定义 VFS 接口。
[fs/src/lib.rs](../../kernel/filesystem/fs/src/lib.rs) 根据块设备选择 EXT4 根文件系统，
无块设备时回退到 ramfs，并挂载 `/dev`、`/tmp`、`/dev/shm`、`/home`、`/var`
和 `/proc` 等运行时文件系统。

EXT4 适配层位于 [ext4fs/src/lib.rs](../../kernel/filesystem/ext4fs/src/lib.rs)，向下
连接 vendored lwext4 与块设备，向上实现 VFS inode/file 接口。ramfs、devfs 和
procfs 分别位于 [ramfs](../../kernel/filesystem/ramfs/)、
[devfs](../../kernel/filesystem/devfs/) 和 [procfs](../../kernel/filesystem/procfs/)。

## 驱动

[devices/src/lib.rs](../../kernel/crates/devices/src/lib.rs) 保存设备集合、驱动注册表和
IRQ 映射。内核先运行静态驱动初始化，再依据 FDT compatible 字符串发现设备。
[kvirtio](../../kernel/driver/kvirtio/) 为 QEMU 平台提供 virtio block、network 和
input；RISC-V 使用 MMIO transport，LoongArch 的相关路径支持 PCI transport。
PLIC、串口、RTC 和 ramdisk 驱动位于 [kernel/driver](../../kernel/driver/)。

## 关机路径

[initproc.rs](../../kernel/kernel/src/tasks/initproc.rs) 在脚本处理结束后调用关机；
[watchdog.rs](../../kernel/kernel/src/watchdog.rs) 和
[panic.rs](../../kernel/kernel/src/panic.rs) 也会在明确超时或 panic 路径调用关机。
[shutdown.rs](../../kernel/kernel/src/shutdown.rs) 对 LoongArch 写入关机设备寄存器，
其他目标调用 `polyhal::instruction::shutdown()`。正常完成标记、退出状态和关机顺序
是否满足验收要求，由 [验证页](verification.md) 所列 harness 与 validator 判定。

# 系统调用（syscalls）

系统调用分派、用户指针拷贝与按领域拆分的实现。总入口
[kernel/kernel/src/syscall/mod.rs](../../../../kernel/kernel/src/syscall/mod.rs)；
ABI 类型契约在 [libc-types](../packages/libc-types.md)，文件语义在
[fs](../packages/fs.md)，任务语义在 [tasks-process](tasks-process.md)。

## 职责与边界

把用户态 syscall 请求解码为内核操作：Sysno 分派、用户指针安全拷贝与各领域
实现。不包含任务/文件/网络/内存的机制本身（分别见
[tasks-process](tasks-process.md)、[fs](../packages/fs.md)、
[networking](networking.md)、[memory](memory.md)），syscall 层是 ABI 与机制
之间的薄边界，同时承载边界校验（C11 storage contract 修复点）。

## 源码布局与入口

- [mod.rs](../../../../kernel/kernel/src/syscall/mod.rs)：`syscall()`/
  `syscall_inner` 分派、`copy_from_user`/`copy_to_user`、有界字符串读取。
- 领域文件：`fd.rs`/`mm.rs`/`task.rs`/`signal.rs`/`time.rs`/`socket.rs`/
  `shm.rs`/`sys.rs`（各领域 syscall 实现，见下方"各领域实现"）。
- [types/](../../../../kernel/kernel/src/syscall/types/)：mm/poll/signal/time
  的辅助类型。
- 入口函数：`syscall(SYSCALL, args)`，由 [user-signal](user-signal.md) 的
  `handle_syscall` 调用。

## 依赖与调用关系

- 依赖包：libc-types（ABI 类型）、vfscore/fs（文件操作）、executor（阻塞
  Future）、polyhal-trap（`TrapFrame` 参数）、runtime（`get_free_pages`）、
  [kvirtio](../packages/kvirtio.md)（sync 的 flush）。
- 调用方：`user/entry.rs`（syscall 循环）、stallprobe（记录 `cur_syscall`）。
- 被依赖：无 crate 依赖 syscall 模块；它向上服务用户态，向下调用全部子系统。

## 关键数据结构与流程

核心流程即下方各节：分派结构、各领域实现与文件系统边界。修改 syscall 语义前
先读 [user-signal](user-signal.md) 的 EINTR/打断语义与
[fs](../packages/fs.md) 的 `File` 并发模型。

## 分派结构

- `syscall()`（stallprobe 记录 `cur_syscall`）→ `syscall_inner` 巨型 match
  （约 250 个 Sysno 分发，含 x86_64 专属与 LA clone 参数序等 cfg 分支）→
  返回 `SysResult`。
- 用户指针安全：`copy_from_user`/`copy_to_user` 逐页
  `page_table.translate` 校验 `MappingFlags::U/W`，需要时触发 COW/demand-page
  （[memory](memory.md)）；`read_user_cstr_bounded`（`MAX_USER_CSTR_LEN=4096`）、
  `read_user_cstr_array_bounded`（256 项）做有界字符串拷贝。

## 各领域实现

- [fd.rs](../../../../kernel/kernel/src/syscall/fd.rs)：fd 全家族——
  dup/dup3/dup2、read（`SYS_READ_BOUNCE_PAGES=64` 页物理连续 bounce 后
  `write_user_bytes` 拷回）、write（`SYS_WRITE_BOUNCE_PAGES=64` 页 bounce，C15
  同 hart EXT4_GLOBAL 重入修复）、readv/writev、close/close_range、openat
  （O_CREAT/O_NOFOLLOW 分支；空路径名在解析前返回 ENOENT，不落入 PathBuf 根
  路径表示——C16 修复；目录 O_WRONLY/O_RDWR → EISDIR 在
  [fs](../packages/fs.md) 的 `from_resolved`）、fstatat/statx/statfs、pipe2、
  pread/pwrite、mount/umount2、getdents64/lseek/ioctl/fcntl/flock/utimensat/
  readlinkat/sendfile、ppoll/poll/pselect/select、truncate/ftruncate/fsync
  （真 flush）、sync（`get_blk_devices().flush()`）、fallocate、
  epoll_create1/ctl/wait/pwait2、copy_file_range、symlinkat。
- [mm.rs](../../../../kernel/kernel/src/syscall/mm.rs)：brk、mmap、munmap、
  mprotect、msync（ShareFile 写回 + 全 blk flush）、mincore（[memory](memory.md)）。
- [task.rs](../../../../kernel/kernel/src/syscall/task.rs)：chdir/fchdir/chroot/
  getcwd、exit、execve（`/bin/true` 特判 exit(0)）、clone（thread_clone /
  cow_fork）、fork（x86_64）、wait4、sched_yield、futex（WAIT/WAKE/BITSET/
  REQUEUE）、tkill/kill、sigreturn、getrusage、exit_group、setsid、
  sched_getaffinity（[tasks-process](tasks-process.md)）。
- [signal.rs](../../../../kernel/kernel/src/syscall/signal.rs)：sigtimedwait
  （WaitSignal）、sigprocmask、sigaction（拒 KILL/STOP）、sigsuspend、pause
  （x86_64）（[user-signal](user-signal.md)）。
- [time.rs](../../../../kernel/kernel/src/syscall/time.rs)：`REALTIME_OFFSET_NS`
  （clock_settime 调校）、`realtime_now`、gettimeofday、nanosleep（select 信号）、
  times、clock_gettime/settime/res、setitimer、clock_nanosleep；`WaitUntilsec`
  Future。
- [socket.rs](../../../../kernel/kernel/src/syscall/socket.rs)：socket/bind/
  listen/accept/accept4/connect/recvfrom/sendto/getsockname/getpeername/
  setsockopt/getsockopt/shutdown + `NET_SERVER`（[networking](networking.md)）。
- [shm.rs](../../../../kernel/kernel/src/syscall/shm.rs)：shmget（`SHARED_MEMORY`
  表，`FrameReleaseClass::SharedMemory`）、shmat、shmctl。
- [sys.rs](../../../../kernel/kernel/src/syscall/sys.rs)：uname/prlimit64、
  uid/gid 家族、chmod/chown 家族、xattr noop、capget/capset/personality/prctl/
  umask、klogctl、sysinfo、sched_*、getrandom、arch_prctl（x86_64）。
- [types/](../../../../kernel/kernel/src/syscall/types/)：mm（map_mprot_to_flags）、
  poll（`EpollFile` + INodeInterface）、signal（`SignalUserContext` 按架构
  store/restore）、time（`ProcessTimer`）。

## 与文件系统层的边界

- 文件系统实现细节在 [fs](../packages/fs.md)（挂载表、File、pipe）与
  [vfscore](../packages/vfscore.md)（INodeInterface 契约）；syscall 层只做
  ABI 解码、权限/边界校验（C11 storage contract 修复点）与薄包装。
- fd 表在 [filetable.rs](../../../../kernel/kernel/src/tasks/filetable.rs)
  （`new()` 预填 fd 0/1/2 为 `/dev/ttyv0`；rlimits 16 项，
  `RLIMIT_STACK=8MiB`、`RLIMIT_NOFILE=255`）。

## 不变量与并发

- 用户指针拷贝必须逐页校验（U/W 权限）并处理 COW；绕过 `copy_*` 直解引用
  的路径（`UserRef`）依赖 `fixup_kernel_fault`（[memory](memory.md)）。
- 阻塞类 syscall（wait4/read/ppoll/nanosleep/futex）通过 executor 的 Future
  挂起，信号到达时经 [user-signal](user-signal.md) 的 EINTR 语义唤醒。
- fd 与文件 offset 的并发语义（clone 共享 offset）见
  [fs](../packages/fs.md) 的"不变量与并发"。

## 架构和配置差异

- clone 参数序（LA 不同）；x86_64 专属 syscall 分支（open/stat/lstat/poll/
  fork/select/mkdir/chmod/readlink/symlink/arch_prctl/unlink/rmdir/pipe/dup2/
  pause/rename/access）；`SignalUserContext` 每架构一份 store/restore。

## 修改指南与影响面

- 新 syscall：先在 [libc-types](../packages/libc-types.md) 查类型，在
  `syscall_inner` 注册 Sysno 分发，实现后补聚焦用例（测试组注入）。
- 修改校验语义（指针边界、offset 边界）会直接影响官方测试结果：先聚焦
  storage-contract 类用例，再双架构累计。

## 验证入口

- [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)
  （fd/mm 边界校验）、[run-focused-regression.sh](../../../../harness/final-2026/run-focused-regression.sh)
  （futex/wait4/signal 语义）、[run-official-final.sh](../../../../harness/final-2026/run-official-final.sh)
  （CAgent 十例 + BuildStorm）。

## 已知限制与证据

- C11 storage contract 修复在聚焦范围已 GREEN（RV/LA 各一次 ALL-GREEN），
  不代表总体验收（[incidents.md](../../incidents.md) 第三条）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- Sysno 表变化同步更新本页"分派结构"；ABI 变化先改
  [libc-types](../packages/libc-types.md)。

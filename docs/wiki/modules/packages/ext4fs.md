# ext4fs（EXT4 根文件系统适配层）

生产根文件系统：把 vfscore 的 `FileSystem`/`INodeInterface` 适配到 `lwext4_rust`
（封装 C lwext4 库）。默认 `ROOT_FS=ext4` 时 `fs::init()` 使用的正是这个包。
源码在 [kernel/filesystem/ext4fs](../../../../kernel/filesystem/ext4fs/)。

## 职责与边界

- 唯一职责是 VFS ↔ lwext4/块设备适配：磁盘格式语义由 lwext4 负责。
- 提供 `Ext4FileSystem::new(blk_id)`（`devices::get_blk_device(blk_id)` 对应的
  块设备）与全量 `INodeInterface` 实现。
- feature `c11diag`（仅诊断构建）提供只读/写探针（C14 round-2 起为单 inode
  2 MiB 字节级 shadow，见下），官方构建禁用。
- feature `stallprobe`（仅诊断构建，C15）提供 `EXT4_GLOBAL` 持有者元数据
  探针：acquire 记录 owner hart/op（原子，无分配），release 清除；等待者
  自旋 ~50M 次后一次性打印 `[stallprobe] EXT4-WAIT hart=… op=…
  owner_hart=… owner_op=… reentry=…`（`reentry` = owner-hart==waiter-hart，
  即同核重入故障签名）。官方构建禁用。

## 源码布局与入口

单文件 [lib.rs](../../../../kernel/filesystem/ext4fs/src/lib.rs)：
- `EXT4_GLOBAL: Mutex<()>`：全局串行化锁（见"不变量与并发"）。
- `Ext4DiskWrapper { block_id, offset, blk_id }`：实现 `lwext4_rust::KernelDevOp`
  （关联类型 `DevType=Self`），`read`/`write`/`seek`/`flush` 委托
  `devices::get_blk_device(blk_id)`，块大小 `BLOCK_SIZE=0x200`（512）。
- `Ext4FileSystem` + `unsafe impl Send/Sync`；`new(blk_id)`；`impl FileSystem`：
  `name()="ext4"`、`supports_atomic_rename()=true`、`atomic_rename()`。
- `Ext4FileWrapper { file_type, inner: Mutex<Ext4File> }`：`impl INodeInterface`
  全量实现；`path_deal_with` 把相对路径拼成 lwext4 要求的绝对路径；
  `map_ext4_type`/`map_ext4_err`；`stat()` 用 `ext4_dir_open`/`ext4_dir_close`
  拿目录 inode，dev 恒为 1（ld.so 的 st_dev 身份）。
- `#[cfg(feature="c11diag")] mod c11diag`：对 libcore/.rlib/`.temp-archive/`/target 路径记录
  FNV1a 哈希（C11 libcore 损坏诊断用）。C14 round-2 起以真实 ext4 inode 为
  身份（跨 rename 可比对），并把 round-1 的 64K exact-range 比较环替换为
  **单 inode、2 MiB 字节级 shadow**：shadow 绑定到第一个归档候选路径写入
  inode（包括 Rust 的 `.temp-archive/tmp.a` 临时路径；构建产物归档，临时名写入→rename→最终名读回）；对 shadow inode 的
  读按字节比对，首个错误字节输出 `SHADOW-MISMATCH`（文件偏移、expected/
  actual、32 字节窗口）；容量溢出（`SHADOW-OVERFLOW`）与第二写入 inode
  （`SHADOW-OTHER-INODE`）显式上报，不静默丢弃。C14 round-3：`.temp-archive/`
  路径（带斜杠，排除 `libc.a.temp-archive-*.a`）与一般路径使用**独立记录
  配额**（归档 4096 条 / 一般 1024 条），临时路径的 OPEN/写入记录不会被
  一般配额挤掉；analyzer 对"有归档写入但无 shadow 绑定"明确报
  `PROBE-BIND-MISS`。

## 依赖与调用关系

- 第一方：vfscore、syscalls、sync、devices、polyhal（c11diag 的 println）、
  libc-types；第三方：`lwext4_rust`（git Azure-stars rev `ee5131c`，vendored
  `vendor/lwext4_rust-0.2.0/`）。
- lwext4 是 C：`lwext4_rust` 是 Rust 外壳（bindings、`KernelDevOp`/
  `Ext4BlockWrapper`、`Ext4File`/`InodeTypes`），其 build.rs 用
  `make musl-generic ARCH=riscv64 OUT_ARCH=riscv64imac` 编译内嵌 `c/lwext4`
  C 子模块（RV 无 FP 时加 `-march=rv64imac -mabi=lp64`），`links = "lwext4"`。
- 调用方：`fs/src/lib.rs`（`mount_ext4`、`mount_test_scratch`、`init`）；
  `/dev/vda*` 节点注册在 `fs/src/lib.rs::build_devfs()`（`devfs::Sdx::new(0,
  mount_ext4, umount_ext4)`），见 [devfs](devfs.md)。

## 关键数据结构与流程

- 链路：`Ext4DiskWrapper`(KernelDevOp) → `Ext4BlockWrapper`（lwext4 挂载）→
  `Ext4FileWrapper`(Mutex&lt;Ext4File&gt;)。路径即 inode 身份，每次 lookup 新建
  wrapper。
- 读写流程：拿 `EXT4_GLOBAL` → 锁 `self.inner` → `file_open(O_RDONLY/O_RDWR)` →
  `file_seek` → `file_read/file_write` → `file_close`。
- C15 写路径（2026-08-16）：syscall 层（sys_write/sys_writev/sys_pwrite）对普通
  文件在进入 VFS 前先把用户数据拷贝进 ≤64 页的连续 kernel bounce
  （`FrameReleaseClass::WriteBounce`，`SYS_WRITE_BOUNCE_PAGES`），lwext4 的
  `file_write` 只从内核页拷贝——EXT4_GLOBAL 临界区内不再发生用户缺页（fault
  路径 `user_cow_int`/`resolve_user_read` 的 file-backed 解析会 re-enter
  `readat` 申请同一把锁）。超大请求分块（write/pwrite）或返回 POSIX 合法的
  短写（writev 合并后单次写入，超过 bounce 上限即截断）；pipe/device 保持原
  直通路径。
- `flush()` = `file_cache_flush()` + 遍历 `devices::get_blk_devices()` 逐设备
  `flush()`（VIRTIO_BLK_T_FLUSH 直通）。
- `lookup` 依次探测 DIR/REG/SYMLINK/FIFO。

## 不变量与并发

- `EXT4_GLOBAL` 串行化所有 lwext4 入口（文档注释明确：lwext4 自带挂载锁只覆盖
  fopen/fread/fwrite，dir_read/stat/fsync/readlink 与裸 inode 路径无锁，多任务会
  竞争共享块缓存 LRU/引用计数与块分配器；此为 defense-in-depth）。
- 2026-08-10 注记：该锁未证明修复 libcore rlib 损坏（见
  [incidents.md](../../incidents.md)）。
- C15 死锁证据（2026-08-16，gdbstub 捕获，LA focused timed-build 冻结态）：
  冻结时 5 个 hart 在 `EXT4_GLOBAL` 自旋（readat/stat/lookup，含
  `user_cow_int` 的 file-backed 缺页解析），持有者卡在 virtio-blk
  `read_blocks` 的完成轮询（used-ring idx 不前进）。用户缓冲 fault 在持锁
  路径内发生（写路径）或等待持锁者（fault 路径）——写 bounce 消除前者；
  后者是同一锁的排队，随持有者释放而消散。
- lwext4 侧另有 `EXT4_MOUNT_LOCKED: AtomicBool` 自旋锁（
  `vendor/lwext4_rust-0.2.0/src/blockdev.rs`），仅覆盖 file ops。
- 每文件 `Mutex<Ext4File>` 不能覆盖跨文件共享。

## 架构和配置差异

- feature `c11diag` 只出现在诊断构建（`harness/final-2026/wait-c11-preflight-and-run.sh`
  引用 `kernel-rv-c11diag-*` 内核；C14 round-2 低负载补跑由
  `harness/final-2026/c14-wait-and-run.sh` 执行，需要连续 5 分钟安静窗口后
  才启动 3000 s RV 运行，`NO_WINDOW` 不消耗一次性运行配额）。
- RV 无 FP 时 lwext4 以 rv64imac 编译（见 build.rs）。

## 修改指南与影响面

- 任何 flush/缓存/锁策略改动都落在存储契约上：先
  [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh) 聚焦，
  再双架构累计。
- 修改 `EXT4_GLOBAL` 覆盖范围（扩大/缩小）需要先读 C10/C11 证据，避免重开
  竞争或死锁。

## 验证入口

- [run-ext4-lock-rv.sh](../../../../harness/final-2026/run-ext4-lock-rv.sh) /
  [run-ext4-lock-la.sh](../../../../harness/final-2026/run-ext4-lock-la.sh) +
  [ext4-lock-reentrancy-repro.sh](../../../../harness/final-2026/ext4-lock-reentrancy-repro.sh)
  （lwext4 嵌套挂载锁回归：短/长 symlink create+readlink）。
- [run-storage-contract.sh](../../../../harness/final-2026/run-storage-contract.sh)
  （落盘语义，涉及 flush 路径与 kvirtio 的 virtio-blk）。
- [tests/ext4/sparse_read_test.c](../../../../tests/ext4/sparse_read_test.c)。

## 已知限制与证据

- C13 dma-bounce 末扇区写损坏（2026-08-12 曾归因于 lwext4 cache 写回）已被
  exonerate：2026-08-13 根因定位到 kvirtio `dma_safe_slice` 的 span 误判
  （非页对齐 slice 直 DMA 写错物理帧，见 [kvirtio](kvirtio.md)）。lwext4 侧
  无改动，`EXT4_GLOBAL` 保留（无 "fixed corruption" 归因）。
- Libcore archive corruption：C11 diag 已排除 DMA/device 层在插桩范围内的嫌疑，
  FS 写侧到工具链之间仍未完成归因，状态 `unresolved`，见
  [incidents.md](../../incidents.md)。
- "EXT4 global lock 已修复 archive corruption" 的说法已撤回（
  [history.md](../../history.md)）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 锁范围、flush 语义或 c11diag 探针变化时更新本页与
  [fs](fs.md)/[kvirtio](kvirtio.md) 的交叉引用。
- C11 结论更新时先改 packet 与 PLAN，再改本页与 incidents。

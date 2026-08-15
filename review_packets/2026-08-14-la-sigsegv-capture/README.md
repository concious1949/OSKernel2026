# LA rustc 固定 PC SIGSEGV — 决定性捕获（2026-08-14）

Created 2026-08-14. 按用户指示（C14 路线关闭后的 BuildStorm/executor 转向）
对 LA OJ 形态 rustc SIGSEGV storm 做确定性调查。结果：**根因类别已确定**
（用户态 arena 分配器的 chunk 释放后写入），内核在 fault 点行为与 Linux
一致；与 Linux 基线的分歧点在更早的 mmap/munmap/MAP_FIXED 语义。

## 背景证据（C11 OJ，`LoongArch输出 (5).txt`）

- 413× 相同 `[SIGSEGV] task=247 rustc pc=0x200ab7e20 fault_addr=0x220156168
  sp=0x20f78d230`（group time ~541 s，timed build 解析阶段）。
- backtrace：`hashbrown::raw::RawTable::reserve_rehash` ←
  `indexmap::inner::get_hash(BindingKey)` ←
  `rustc_resolve::imports::NameResolution`（`CmRefCell` ref_mut）。
- 成对打印（8 对后单打印）= 无条件 <8 + loader_trace（OJ 镜像带
  `/.loader_trace` 标记）；无 [first-fault] 记录因为 OJ 内核树
  `767ad4ce` 早于该记录（`git show 767ad4ce:…user/mod.rs` first-fault=0）。

## 捕获运行（用户授权，2 次，LOAD-CONTENDED）

- `execslot-la-ojshape-20260814T1125Z`（kernel-la-capture-616f7543…，cagent
  first，nogate 变体，LA_GRACE=2400，watcher 首 SIGSEGV 停）：捕获
  `[SIGSEGV] task=355 pc=0x20daf6300 fault_addr=0x21e334000（页对齐）
  sp=0x20f790530`——但无 [first-fault]（本地镜像无 /.loader_trace）。
- 工具修正：nogate 变体向 disposable 镜像注入空 `/.loader_trace`（本地
  诊断镜像，官方镜像不动；与 execslot v1→v2 同类修正）。
- `execslot-la-ojshape-20260814T1205Z`（同上）：**捕获决定性记录**。

## 决定性 [first-fault] 记录（1205Z serial 52682-52684）

```
[SIGSEGV] task=351 rustc pc=0x200fe8098 fault_addr=0x223135130 sp=0x20f790f50
[first-fault] reason=vma-permission-denied task=351 pid=322 rustc
  required=MappingFlags(W) ecode=0x2 esubcode=0x0 estat=0x20800
  era=0x200fe8098 badv=0x223135130 pc=0x200fe8098 sp=0x20f790f50
  fault_va=0x223135130 page=0x223135000 raw_pte=0x0 translated=None
  vma=[0x222f40000,0x2232c4000) vma_flags=MappingFlags(0x0)
  mtype=Mmap file_present=false file_offset=0x1f5000
  tracker_present=false tracker_count=0
```

## 机制（serial 51074-52678 的 mmap 序列，task=351）

- L51074 `mmap-request requested=0x222f40000 len=0x384000 prot=R|W
  flags=PRIVATE|FIXED|ANONYMOUS` → result U|R|W（该地址已有映射被
  MAP_FIXED 覆盖，`[mmap-trace] MAP_FIXED overlap`）。
- L51077 相邻块 0x2232c4000 len=0x1c4000 RW；随后 0x2234xxxxx 起**逐页
  0x4000 MAP_FIXED mmap** 向上生长（arena 每页一个 mmap 调用）。
- L52676 `mmap-request requested=0x222f40000 len=0x384000 prot=MmapProt(0x0)
  mapping_flags=MappingFlags(0x0) flags=PRIVATE|FIXED|ANONYMOUS` →
  result flags=0x0 —— **chunk 释放：PROT_NONE 覆盖**；此后**无任何
  mprotect**（7352 条 mprotect 请求均不覆盖该范围）。
- 随后写 0x223135130（释放的 chunk 内）→ vma-permission-denied →
  SIGSEGV → rustc handler 打印 backtrace 时反复重入（fault 循环）。

## 归因

- **内核在 fault 点行为 == Linux**：PROT_NONE VMA + 写 → SIGSEGV（匿名
  mmap 惰性不建帧，raw_pte=0x0 正确）。SIGSEGV 投递（siginfo code=
  SEGV_ACCERR，C7 语义）正确。
- **跨运行地址漂移**（0x220156168 / 0x21e334000 / 0x223135130，pc 亦
  不同）= 每次运行的 arena 布局不同——同一机制类，非固定地址内核 bug。
- **分歧点在更早处**：同一程序在 Linux 基线上完成构建，说明 Linux 上
  分配器不会"释放后写入"；本内核上发生了 → 某个更早的 mmap/munmap/
  MAP_FIXED 覆盖语义差异改变了分配器状态（UAF/double-release 模式）。
- **候选审计点**：`MemSet::sub_area`（MAP_FIXED 覆盖删除，memset.rs:195，
  chunked 遍历多轮修复史）、munmap 语义、brk/mmap 区域交互。
- **与 C14 的关系**：本线程是用户地址空间管理，不是存储完整性（C14
  保持 attribution-insufficient）；内核的 SIGSEGV 行为正确，不是内核
  内存损坏的直接症状。

## 工具记录

- nogate 变体 `run-c12-cagent-first-nogate.sh` 相对原 runner 的差异：
  负载前置门槛绕过（用户授权 LOAD-CONTENDED）、`/.loader_trace` 注入、
  LA watcher 首 [first-fault]/[SIGSEGV] 即停、RV watcher panic 模式
  改 `panic:|EXEC-SLOT-MISS`。
- kernel-la-capture-616f75432bfc3c35（当前树，含 first-fault 记录）已存
  `.local/builds/`；execslot diag 内核 v1 f56a262f（SysCall 臂耗尽 TRAP
  预算）与 v2 39f04662（去 SysCall 臂）已存。
- 证据 serial：`.local/logs/execslot-la-ojshape-20260814T1205Z/serial.log`
  （52682-52684 为决定性记录；51074-52678 为 mmap 序列）。

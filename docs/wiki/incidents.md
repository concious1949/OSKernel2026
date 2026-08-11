# 重要故障索引

本页只收录已有可靠证据、能帮助开发者选择排障入口的故障类别，不为每次测试运行
建页面。实时状态和唯一下一步见 [PLAN.md](../../PLAN.md)；下面的状态以
2026-08-11 的 [C11 packet](../../review_packets/2026-08-10-c11-libcore-integrity/README.md)
为证据截止点。

## Executor `current_task()` panic

**症状**

RISC-V 某后续测试组触发 executor 中 `current_task()` 对 `None` 的 unwrap panic。
C11 源码树中 packet 记录的位置为 `executor.rs:293`；行号可能随源码变化，应按
错误签名和函数重新定位。

**已确认范围**

该 panic 在 C11 storage-contract 目标组完成之后的下一个组出现，不会否定已完成的
目标组 marker，但会否定整轮正常关机。现有证据将其归类为 pre-existing、独立跟踪
问题；它不同于已关闭的 C10 executor 扫描/allocator liveness 工作。

**相关源码区域**

- [executor.rs](../../kernel/crates/executor/src/executor.rs)
- [tasks/mod.rs](../../kernel/kernel/src/tasks/mod.rs)
- [main.rs](../../kernel/kernel/src/main.rs)

**权威证据**

[C11 packet 的 Production candidate 与 Status](../../review_packets/2026-08-10-c11-libcore-integrity/README.md)。

**状态**

`unresolved`。已有可靠故障签名，但没有在当前证据中完成独立确定性修复闭环。

## Libcore archive corruption

**症状**

BuildStorm 编译 `libcore-*.rlib` 时，LLVM 报告 ELF symbol `st_name` 超出 string
table，例如 `0xffffffff` 或 `0xfffff000`。先前候选因此在 OJ 被拒绝；超时运行中
仅越过旧损坏点不能证明修复。

**已确认范围**

C11 diag1 在 RISC-V 官方形态短复现中重现功能 RED。该次边界记录没有发现 DMA
连续性误判、bounce buffer mutation 或已观测设备 readback mismatch，故 DMA/device
层在已插桩范围内被排除；FS 写侧到工具链之间仍未完成归因。diag2 确认 archive
offset 顺序写入，但发现重复 43,277-byte payload，来源仍未知。

**相关源码区域**

- [ext4fs/src/lib.rs](../../kernel/filesystem/ext4fs/src/lib.rs)
- [fs/src/file.rs](../../kernel/filesystem/fs/src/file.rs)
- [virtio_blk.rs](../../kernel/driver/kvirtio/src/virtio_blk.rs)
- [syscall/fd.rs](../../kernel/kernel/src/syscall/fd.rs) 与
  [syscall/mm.rs](../../kernel/kernel/src/syscall/mm.rs)
- [run-c11-repro-rv.sh](../../harness/final-2026/run-c11-repro-rv.sh)

**权威证据**

[C11 packet 的 Evidence correction、诊断 runs 与 Status](../../review_packets/2026-08-10-c11-libcore-integrity/README.md)。

**状态**

`unresolved`。旧候选的故障已确认，`EXT4_GLOBAL fixed corruption` 的说法已撤回；
C11 修复后的完整官方结果不应由局部进展推断。

## Storage contract 与 flush 缺口

**症状**

pre-C11 实现对 seek/pwrite 越 EOF、truncate 稀疏扩展、非页对齐 MAP_SHARED、
`msync` 校验与回写、`fsync`/`sync` 和块设备 flush 的契约不完整；专用 storage
contract 程序能在冻结旧内核上确定性得到 RED。

**已确认范围**

C11 修改覆盖 syscall 校验、VFS/映射尾界、lwext4 扩展与目标块分配，以及从
`fsync`/`sync` 到 virtio block flush 的链路。C11 production kernel 的目标组在
RISC-V64 与 LoongArch64 上各有一次 `ALL-GREEN`；这只关闭对应聚焦范围，不代表
BuildStorm、CAgent、稳定性或物理板总体验收。

**相关源码区域**

- [syscall/fd.rs](../../kernel/kernel/src/syscall/fd.rs) 与
  [syscall/mm.rs](../../kernel/kernel/src/syscall/mm.rs)
- [tasks/memset.rs](../../kernel/kernel/src/tasks/memset.rs)
- [fs/src/file.rs](../../kernel/filesystem/fs/src/file.rs)
- [ext4fs/src/lib.rs](../../kernel/filesystem/ext4fs/src/lib.rs)
- [virtio_blk.rs](../../kernel/driver/kvirtio/src/virtio_blk.rs)
- [run-storage-contract.sh](../../harness/final-2026/run-storage-contract.sh)

**权威证据**

[C11 packet 的 C11-3 contract fixes 与 Production candidate](../../review_packets/2026-08-10-c11-libcore-integrity/README.md)。

**状态**

`resolved (focused scope)`：聚焦双架构目标组已有证据；更大的验收 gate 仍必须按
[verification.md](verification.md) 独立判断。

## 使用约束

没有证据支持的解释必须明确标记为 `hypothesis`，并给出能证伪它的确定性测试。
不要把同一故障的每次 rerun 拆成新条目；当根因、范围或状态改变时，先更新原始
packet 和 PLAN，再更新本索引与 [log.md](log.md)。

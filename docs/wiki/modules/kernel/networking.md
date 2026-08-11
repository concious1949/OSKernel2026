# 网络（networking）

socket 系统调用、lose-net-stack 集成与 AF_UNIX socketpair：从
`sys_socket` 到 virtio-net 收发的调用链。核心源码
[kernel/kernel/src/syscall/socket.rs](../../../../kernel/kernel/src/syscall/socket.rs)、
[kernel/kernel/src/socket.rs](../../../../kernel/kernel/src/socket.rs) 与
[user/socket_pair.rs](../../../../kernel/kernel/src/user/socket_pair.rs)；驱动在
[kvirtio](../packages/kvirtio.md)。

## 职责与边界

socket 系统调用面与网络栈集成：AF_INET（lose-net-stack）与 AF_UNIX
（socketpair）的创建、连接、收发与流控。不包含协议栈实现本身
（lose-net-stack 是 git 依赖）与设备层（[kvirtio](../packages/kvirtio.md)）；
feature `net` 默认关闭，官方构建不启用。

## 源码布局与入口

- [syscall/socket.rs](../../../../kernel/kernel/src/syscall/socket.rs)：`NetMod`/
  `NET_SERVER` 与全部 socket syscall。
- [socket.rs](../../../../kernel/kernel/src/socket.rs)：`Socket` 包装
  `lose_net_stack::connection::SocketInterface`，`SOCKET_QUEUED_BYTES` 流控。
- [user/socket_pair.rs](../../../../kernel/kernel/src/user/socket_pair.rs)：
  `SocketPair`/`create_socket_pair()`。

## 依赖与调用关系

- 依赖包：lose-net-stack（git）、[kvirtio](../packages/kvirtio.md)
  （`get_net_device(0).send`）、vfscore（`INodeInterface` 通道）、
  libc-types（socket 类型）。
- 调用方：syscall 分派（socket 家族）、stallprobe（downcast 识别管道两端）、
  [fs](../packages/fs.md) 的 poll/read/write 薄包装。

## 关键数据结构与流程

核心结构即下方各节：`Socket`/`NetType`/`SocketOptions`、`NET_SERVER` 生命周期、
`SocketPair` 双队列与收发调用链（见"调用链"节）。

## 网络栈

- `lose-net-stack`（git byte-os，rev `bb99460`，feature `net`）：用户态网络栈
  语义（TCP/UDP/RAW socket 状态机），内核包为 `Socket`
  （[socket.rs](../../../../kernel/kernel/src/socket.rs)）。
- `syscall/socket.rs`：`NetMod` 实现 `NetInterface`（`send` →
  `get_net_device(0).send`，`local_mac_address` 52:54:00:12:34:56）；
  `NET_SERVER: Lazy<Arc<NetServer<NetMod>>>`（IP 10.0.2.15）。
- feature `net` 默认关闭：官方构建不启用网络（[kernel](../packages/kernel.md)
  的 feature 约定）。

## Socket syscall 面

- `sys_socket`/`socket_pair`/`bind`/`listen`/`accept`/`accept4`/`connect`/
  `recvfrom`/`sendto`/`getsockname`/`getpeername`/`setsockopt`/`getsockopt`/
  `shutdown`。
- `NetType{STEAM,DGRAME,RAW}` 与 `SocketOptions`；`Socket` 实现
  `INodeInterface` 的 readat/writeat/poll/stat（走 vfscore 通道）。
- 高水位流控：全局原子 `SOCKET_QUEUED_BYTES` 与 `socket_queue_full`
  （512 KiB 上限）、`note_socket_enqueue/dequeue`。

## AF_UNIX（socket_pair.rs）

- `SocketPair`：incoming/outgoing 两队列 + close 状态；`create_socket_pair()`
  返回两个 `Arc<dyn INodeInterface>`（stallprobe 用 downcast 识别管道两端）。
- 读写经 `INodeInterface`，poll 语义走 vfscore。

## 调用链

```
sys_socket/accept/...（syscall/socket.rs）
  → NET_SERVER（NetServer<NetMod>）
  → NetMod::send → devices::get_net_device(0).send
  → VirtIONet（kvirtio）→ virtio-drivers::VirtIONet<HalImpl, Transport>
```

## 不变量与并发

- `Socket` 有 `unsafe impl Sync/Send`（内部状态机自锁）；`Drop` 通知对端 EOF。
- 网络路径无中断驱动（virtio 轮询）；LA 上 `VirtIOInput` 分支被注释掉，
  Input 驱动未实现。
- `VirtIONet::get_id()` 误返回 `"virtio-blk"`（已知技术债，不影响按
  `NetDriver` trait 分发）。

## 架构和配置差异

- 设备层：RV 走 MMIO transport；LA/x86 走 PCI（[kvirtio](../packages/kvirtio.md)）。
- 协议层与 syscall 层无架构差异。

## 修改指南与影响面

- 网络改动影响面由 feature `net` 控制：修改关闭时的构建不影响官方候选，但
  修改 `socket.rs`/`socket_pair.rs`（总是编译）会影响所有构建。
- 协议语义改动（connect/accept 状态机）需网络用例（N1 socket contract、
  tcp-close、http-test）聚焦验证。

## 验证入口

- [tests/network/N1_SOCKET_CONTRACT.md](../../../../tests/network/N1_SOCKET_CONTRACT.md)
  与 [tests/network/](../../../../tests/network/)；
  [run-tcp-close-rv.sh](../../../../harness/final-2026/run-tcp-close-rv.sh)、
  [tcp-close-test.c](../../../../harness/final-2026/tcp-close-test.c)、
  [http-test.c](../../../../harness/final-2026/http-test.c)。

## 已知限制与证据

- feature `net` 未进入官方候选构建，网络路径无官方验收证据（
  [verification.md](../../verification.md) 的 gate 语义）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- feature 开关与 vendored lose-net-stack 版本变化时更新本页与
  [kernel](../packages/kernel.md) 的 feature 约定。

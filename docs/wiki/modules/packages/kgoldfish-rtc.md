# kgoldfish-rtc（goldfish 模拟 RTC 驱动）

goldfish 模拟器 RTC 驱动（FDT compatible `"google,goldfish-rtc"`），提供自
1970-01-01 起的秒数/纳秒时间。源码在
[kernel/driver/kgoldfish-rtc](../../../../kernel/driver/kgoldfish-rtc/)。

## 职责与边界

- 只读取模拟器 RTC 时间（纳秒计数），向上实现 `RtcDriver` trait。
- 不提供中断、闹钟或写时间能力；仅 QEMU 等 goldfish 平台生效。

## 源码布局与入口

单文件 [lib.rs](../../../../kernel/driver/kgoldfish-rtc/src/lib.rs)：
`RtcGoldfish { base }`，实现 `Driver`（`get_id()=="rtc_goldfish"`）与
`RtcDriver`（`read_timestamp()` = 纳秒/1e9；`read()` 读 base+0x00/0x04 低高
32 位拼 u64）。入口 `init_rtc(node)` 解析 reg → `VIRT_ADDR_START+addr`，用
`timestamp::DateTime::new` 打印北京时间；结尾 `driver_define!("google,goldfish-rtc",
init_rtc)`。

## 依赖与调用关系

- 仅 `devices`、`log`、`timestamp`（git 依赖 Byte-OS/timestamp，vendored
  `vendor/timestamp-0.1.0/`，提供 `DateTime { pub timestamp: usize }`）。
- 调用方：FDT 匹配注册进 `DeviceSet` 的 rtc 数组；内核当前无代码读 rtc
  （仅有初始化日志）。

## 关键数据结构与流程

FDT 匹配 → init 打印日志 → 存入 rtc 设备表。

## 不变量与并发

- 纯 MMIO 读，无锁无中断。

## 架构和配置差异

- 设备侧与架构无关（模拟器设备）；只在 FDT 平台（QEMU rv/la）生效。

## 修改指南与影响面

- 改动影响面小：仅影响初始化日志与未来读取路径（当前无人读）。
- 若后续接入 `clock_gettime` 的 RTC 来源，需先评审
  [syscall/time.rs](../../../../kernel/kernel/src/syscall/time.rs) 的
  `REALTIME_OFFSET_NS` 校准。

## 验证入口

- 无专门脚本；初始化日志出现在所有 QEMU harness 的 serial.log 中。

## 已知限制与证据

- 已知功能缺口：内核没有任何消费者（`RtcDriver::read` 无调用点）。
- 当前候选与 gate 状态始终以 [PLAN.md](../../../../PLAN.md) 为准。

## 维护检查

- 若 RTC 被接入时间路径，本页"调用方"与 [syscalls](../kernel/syscalls.md)
  的时间小节需同步更新。

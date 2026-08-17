# C14 — libcore rlib 归档损坏：inode 身份首边界诊断（第三轮，等待运行窗口）

Created 2026-08-13. 按用户批准的 C14 计划执行：只追查 libcore/*.rlib
内容损坏的首边界。Round-1：一次 RV QEMU 9.2.1 2400 s 有界诊断运行。
Round-2（2026-08-13）：探针加固 + 低负载 3000 s 补跑，结论 TIME-RED /
attribution-insufficient（见下）。Round-3（2026-08-14）：按用户批准的
R3 计划修正 round-2 的探针缺口（`.temp-archive/` 临时 inode），静态门
全绿，3000 s 补跑等待安静窗口。
main=4779362f… 冻结；工作分支 `dev/post-c11-20260811`。本轮不改 executor、
LoongArch syscall、dma_safe_slice、ramfs、teardown（保持 C13 已验证修复）。

## Round-2 探针加固（2026-08-13，feature `c11diag` 专用，生产行为不变）

按用户批准的 C14 Round-2 计划修复 round-1 的两个探针缺口：

1. **FS 侧：64K exact-range 比较环 → 单 inode 2 MiB 字节级 shadow**
   （`kernel/filesystem/ext4fs/src/lib.rs` c11diag 模块）。
   round-1 的环只能比较完全相同的 (inode, offset, length)，约 43 KiB 归档
   写入与 4 KiB 读回永远无法匹配。shadow 保留绑定 inode 全部写入的原始
   字节，读回时逐字节比对：
   - 绑定规则：**第一个 `libcore` 路径的写入 inode**（构建产物归档——临时名
     `libcore-<hash>.rlib.tmpXXXX` 写入→rename→最终名读回；工具链只读副本
     不会绑定）。
   - `SHADOW-BOUND`（绑定）、`SHADOW-OTHER-INODE`（第二写入 inode，显式
     上报不静默丢弃）、`SHADOW-OVERFLOW`（2 MiB 容量溢出，显式上报）、
     `SHADOW-CHECK`（每读比较字节数与错误字节数，限速打印）、
     `SHADOW-MISMATCH`（首个错误**文件偏移** + expected/actual 字节 +
     错误点前后各 16 字节的 32 字节窗口 `sw=`/`aw=`）。
   - 只比较 HWM 以内（实际写入过）的字节；未写区域不做判定。
2. **syscall 侧：C11K I/O 记录 → 新 `[C14K]` 记录**
   （`kernel/kernel/src/diag.rs` + `syscall/fd.rs`）。携带
   `pid/fd/path_hash/真实 offset/length/pre 哈希/post 哈希`：
   - write/pwrite/writev 记录**调用前与调用后**的用户缓冲区哈希（并发改写
     显示为 pre≠post）；O_APPEND 用真实落点（EOF）而非存储偏移。
   - writev 逐 iovec 记录**真实文件偏移**（起点 + 此前已写字节数），不再记
     iovec 下标。
   - read 按 chunk 记录 usercopy 后的用户缓冲区哈希（与 FS 层逐 chunk 记录
     精确配对）。
   - 全部受 `process_tag` 与 `relevant_path`（libcore/.rlib/target 目录）
     过滤，限速打印，不改 feature-off 行为。
3. **analyzer `harness/final-2026/analyze-c14-serial.py` 重写**：按
   `path_hash + offset + length + 时间顺序`配对（FS 记录先于 syscall 记录）；
   多个候选 → **AMBIGUOUS**（不下结论、不消费）；零候选 → UNPAIRED
   （限速丢弃或路径字符串分歧，如实报告）；FS 写↔读由 inode 跨 rename
   关联，shadow inode 上每个读范围用写入区间并集做覆盖校验（43 KiB 写入
   vs 多个 4 KiB 读取可正确比较）。旧版全局 (offset,length) 跨文件误配
   与 writev 记下标的问题均消失。

加固验证（全部通过）：
- `harness/final-2026/test-analyze-c14.py` 18 项合成日志断言全绿（不同文件
  相同 offset/length 不关联、43 KiB 写 vs 4 KiB 读覆盖、rename 跨 inode
  关联、单字节错误精确 first_bad、writev 真实偏移、AMBIGUOUS 无假
  mismatch）。
- pinned 容器内编译 diag RV 内核
  `kernel-rv-c14diag-r2-11d7394fdc75`（sha256 `11d7394fdc75…`，含全部
  SHADOW/C14K 标记；构建 log `build-c14-r2diag-rv.log`）。
- feature-off 双架构 `make -B all`：`kernel-rv`（sha256 `d8ebbc97…`）/
  `kernel-la`（sha256 `5115da67…`）**扫描 0 个诊断标记**（无 C14K/C11F/
  SHADOW/C11K 字符串）。
- `make wiki-check` 26 测试通过（ext4fs.md/kernel.md 已同步 round-2 探针
  形态）；analyzer 单测 18/18；`git diff --check` 干净。

## Round-2 结果（2026-08-13，已运行；TIME-RED / attribution-insufficient）

按用户批准的 C14 Round-2 计划执行**唯一一次** 3000 s RV 有界运行
（QEMU 9.2.1、8 GiB、8 vCPU、-snapshot、3000 s、disposable
`c11-repro-rv.img` sha256 `1243704a…`、官方参数不改）。等待器
`harness/final-2026/c14-wait-and-run.sh` 要求**连续 5 分钟**满足：
load1 < 8、CPU PSI some avg10 < 2、CPU idle ≥ 50%、MemAvailable ≥ 16
GiB、无其他 RV/LA QEMU；窗口上限 720 分钟。满足后只运行一次，
**不自动重跑**。

- RUN_ID `c14-diag-3000-20260813-r2`；证据目录
  `2026OSImage-Pub/.local/logs/c14-diag-3000-20260813-r2/`
  （run-metadata/host-load/window.log/serial.log+sha256/qemu-status/
  analyzer-verdict）。
- 运行内核 `kernel-rv-c14diag-r2-11d7394fdc75`（sha256 `11d7394fdc75…`，
  本包 round-2 加固探针；QEMU 9.2.1 已在 pinned 容器内验证可执行）。

### Round-2 结论（修正后的归因）

**TIME-RED / attribution-insufficient**：`st_name` 计数 0、无完成标记、
qemu-status 124，**但构建确实到达了归档写入阶段**：

- serial.log:8930（guest 约 2277 s）：`[C11F] RENAME
  old=…/deps/.tmpQagH6Q.temp-archive/tmp.a
  new=…/deps/libcore-ec6d73671a804765.rlib`——tagged core-rustc p=258
  把归档（inode 22836，约 41 MiB，`[C11F] WRITE i=22836
  p=0xc307b10b…`，p=0xc307b10b = fnv1a32(完整临时路径) 已核对）写入临时
  路径后 rename 为最终 rlib 名。写入路径不含 `libcore`——`relevant()` 经
  target 目录命中、`archive_path()` 未命中，**SHADOW 从未绑定**（旧的
  绑定谓词漏掉临时 inode），因此无任何字节比对，0 READBACK-MISMATCH
  不代表内容一致。
- "0 FS `.rlib` 写入"是 `.rlib` 后缀过滤的产物，不是没有归档写入。
- C14K write↔FS join 本轮同样不可用（paired=0、256 UNPAIRED）：前 256
  条 syscall write 记录全是写其他文件——ph=5564d183 = fnv(`core-…d`
  dep-info)，ph=fcecc3d7 = fnv(`full.rmeta`)（已与 serial 的 OPEN 记录
  逐一核对），归档写入阶段超出 FIRST_N=256 打印上限。join 机制本身
  一致（同路径串两层 fnv 相同）；R3 中归档路径事件改用独立配额后，
  tmp.a 阶段写入按每 1024 条打印、最终名读回在首 256 条相关读内。
- `[C11V] W … DISCONTIGUOUS` 检查器打印 1554 条集中在归档写入期——C13
  已关闭的 DMA 层按设计工作（bounce），不属 C14 范围，仅记录。
- 环境主导因素：窗口内 host load1 avg 10.46 / max 18.6（预检 psi 0.00
  通过），客户机 ~2.8× 变慢；3000 s 上限在归档读回刚开始（C14K read=1）
  时截断。

**Round-2 归因决策树（计划规定，预先记录，不预判结果）：**

- syscall pre-hash 与 FS write 不同 → usercopy/buffer lifetime，只设计一个
  最小修复。
- FS shadow 与同 inode read 不同 → lwext4 cache/mapping/rename 一致性。
- FS read 正确但 syscall read 不同 → 读取 usercopy。
- 所有边界一致但 LLVM 报 archive 错误 → 存储栈免责，转向 rustc 用户内存
  或工具链。
- archive 未复现但 BuildStorm 完成 → 记录单次 clean run，**不能**关闭间歇
  性问题。
- 3000 s 仍未到写入阶段 → 关闭 archive 补跑路线，另立 BuildStorm
  liveness/performance 任务。
- executor panic、buddy panic 或其他故障先出现 → 作为新的首失败单独立案。

## Round-3（2026-08-14，用户批准单次配额；静态门全绿，运行待窗口）

修正 round-2 探针缺口，全部仍为 feature `c11diag` 专用、生产行为不变：

1. **FS 侧（kernel/filesystem/ext4fs/src/lib.rs c11diag）**：
   - `archive_path()` 新增识别 Rust 归档临时目录 `.temp-archive/`（带斜杠，
     明确排除 `libc.a.temp-archive-*.a` 这类预构建改名文件）。
   - 归档路径事件使用**独立记录配额**（`ARCHIVE_EVENT_CAP=4096`，一般事件
     1024）：临时路径的 OPEN 与归档 WRITE 记录不再被一般配额挤掉——
     round-2 中 152 条 OPEN 记录里没有临时路径，analyzer 无法把
     p=0xc307b10b 的写入关联到归档（R3 analyzer 对 R2 serial 的 smoke
     test：archive-candidate writes=0，即此盲区）。
   - SHADOW 绑定谓词不变（首个归档候选写入），但 R2 构建形状下第一个
     `.temp-archive/` 写入者就是 libcore 归档本身（inode 22836）——
     R3 中该写入直接触发 SHADOW-BOUND，rename 后的最终名读回（同 inode）
     逐字节比对；2 MiB 容量溢出、第二写入 inode 仍显式上报。
2. **analyzer（harness/final-2026/analyze-c14-serial.py）**：
   `archive_candidate_path()` 识别 `.temp-archive/`；统计 archive-candidate
   FS WRITE；**PROBE-BIND-MISS**：存在归档写入但无 SHADOW-BOUND 时明确
   上报（test 7a/7b 新增；合成断言 18 → **20/20 PASS**）。
3. 静态门（2026-08-14，均无 QEMU）：cargo check（pinned 容器）
   ext4fs+c11diag 通过；make wiki-check 26/26；python 语法 + bash -n
   通过；git diff --check 干净；feature-off 双架构构建与诊断标记扫描
   为既有基线（R3 探针同款 cfg-gating，未触碰生产代码路径）。

**Round-3 运行**：唯一一次 3000 s RV 有界运行（QEMU 9.2.1、8 GiB、
8 vCPU、-snapshot、disposable `c11-repro-rv.img` sha256 `1243704a…`
——R2 同款、-snapshot 未改动、≠官方 `d74e4365…`、官方参数不改）。
等待器规则不变（连续 5 分钟：load1 < 8、PSI avg10 < 2、idle ≥ 50%、
Mem ≥ 16 GiB、无其他 RV/LA QEMU）；`NO_WINDOW` 不消耗配额；不自动
重跑；超时或未到归档阶段不重跑。结果按同一决策树处理；单次 clean run
不关闭间歇性问题；executor/buddy 等 panic 先出现则单独立案，不混入
C14 结论。

- R3 内核 `kernel-rv-c14diag-r3-b1dc2517ed9944b7`（sha256
  `b1dc2517ed…`，2026-08-14T06:42Z 在 pinned 容器内从当前工作树构建，
  `make PLATFORM=riscv64-qemu features="c11diag kvirtio/c11diag
  ext4fs/c11diag runtime/c11diag" kernel-rv`；log
  `.local/logs/build-c14-r3diag-rv.log`；含全部 SHADOW/C14K 标记，无
  PROBE-BIND-MISS 字符串——后者仅 analyzer 侧）。
- cargo check（pinned 容器，`-p ext4fs --features c11diag
  --target riscv64imac-unknown-none-elf`）rc=0，log
  `.local/logs/c14-r3-cargo-check-ext4fs.log`。
- **立即执行（用户 2026-08-14 指示）**：低负载窗口门槛对本次运行取消。
  等待器 06:44Z 启动后由用户指示停止；改为 `harness/final-2026/c14-run-now.sh`
  立即执行唯一一次运行（RUN_ID `c14-diag-3000-20260813-r3`，
  2026-08-14T09:15:38Z 启动；同形态：QEMU 9.2.1、8 GiB、8 vCPU、
  -snapshot、3000 s、disposable 镜像；不启动第二份实例、不自动重跑）。
  START_METRICS load=31.67 / psi=8.47 / idle=1.6% / mem=46.1G ——
  **结果类别 LOAD-CONTENDED diagnostic，不得作为性能或官方 acceptance
  证据**；运行中 load/PSI/idle 采样在 host-load.log（30 s 间隔）。
  证据目录 `.local/logs/c14-diag-3000-20260813-r3/`（serial.log、
  qemu-status、run-metadata、host-load、analyzer-verdict）。到达
  archive 边界 → 按 hash/shadow 决策树归因；3000 s 未到达 → TIME-RED /
  attribution-insufficient，关闭继续等待与重跑路线，转向确定性的
  BuildStorm/executor 问题。

### Round-3 结果（2026-08-14，LOAD-CONTENDED，决策树已应用）

qemu-status **124**（3000 s 上限，host load 32-46 / PSI 21-51 /
idle 3-7% 全程持续）；serial sha256 `8875fcde…`（12872 行）。与 R2
的关键差异——**构建到达了归档写入阶段且 R3 探针链完整验证**：

- `[C11F] SHADOW-BOUND i=22836 p=2037225442
  path=…/deps/.tmphjEGDw.temp-archive/tmp.a`（serial.log:12543）——
  绑定在首个临时归档写入上（R2 盲区修复生效；inode 22836 与 R2 相同
  = libcore 归档）。
- 归档写入：36 条分块写 + 一条 41 MiB 大写（o=0xdbc2 l=41060080，
  SHADOW-OVERFLOW ×8 显式上报，2 MiB 容量内 shadow 正常吸收）。
- `[C11F] RENAME old=…/.tmphjEGDw.temp-archive/tmp.a
  new=…/libcore-ec6d73671a804765.rlib`（L12813）。
- **首个读回比对干净**：`SHADOW-CHECK i=22836 o=0x0 l=8192 cmp=8192
  bad=0`（L12815）+ 同次 `[C14K] read ph=6c72ad1b o=0x0 l=8192`
  （L12816，最终名完整路径哈希一致）；SHADOW-MISMATCH 0、st_name 0、
  panic 0。
- **限制**：3000 s 上限在读回仅 1 个 8 KiB chunk 后截断（watchdog
  2844-2965 s 仍在 buildstorm-glibc 组）——约 41 MiB 归档的其余部分
  未比对，全文件损坏问题未作答。

**结论（用户指示 2026-08-14）：TIME-RED / attribution-insufficient**。
到达边界后按 hash/shadow 决策树归因：观测窗口内 syscall↔FS join 仍
被前 256 条写记录的限流消耗（0 对，同 R2 机制）；FS shadow vs 同
inode 读——已比对 8192 字节一致，无任何边界层不一致证据；但全量
读回未完成，不能判定修复、不称 GREEN、存储层不因此免责。**路线
关闭**：不再等待/重跑 C14；探针保留（feature `c11diag` 专用），
证据存 `evidence/round3-20260814/`。转向确定性的 BuildStorm/executor
阻塞类（RV executor.rs:293/328 slot panic、LA rustc 固定 PC SIGSEGV）。

以下为 Round-1 原始记录。

## 结论（先给结果）

**TIME-RED / 证据不足（未到达故障点）**：2400 s 窗口内未出现 archive 错误
（`st_name` 计数 0），构建未完成（无 `BUILDSTORM_COMPILE` 标记，
qemu-status=124）。按 C14 计划的归因规则：**不判定修复成功、不称 GREEN、
保持 main 与生产行为不变**。C14 inode 身份探针本轮全部验证可用（见下），
归因决策树因故障点未到达而无法应用。

## 本轮实现（feature `c11diag` 专用，生产行为不变）

`kernel/filesystem/ext4fs/src/lib.rs` c11diag 模块（+ readat/writeat/
truncate/atomic_rename 探针）：

- 文件身份改为 **真实 ext4 inode**（`file_inode_get()`，ext4_fopen 后取得），
  不再用路径 hash：`[C11F] WRITE/READ i=<inode> p=<pathhash> o= l= h=`。
  rename 保持 inode，因此临时名写入与最终名读取**跨 rename 可比对**
  （C11 时路径身份导致两侧永远对不上 —— 写入侧盲区的根因）。
- 新增 `[C11F] OPEN i=<inode> p=<path字符串>`（inode↔路径绑定，上限
  4096+每4096）与 `[C11F] RENAME old= new=`（临时名→最终名）。
- 写入环 16384 → 65536 条，每条带写入侧 32 字节样本；读回比较语义改为
  "该范围有写入记录但无一匹配读回哈希"才报 `READBACK-MISMATCH`，并打印
  写入侧(wb=)/读取侧(rb=) 32 字节样本（区分陈旧确定字节与垃圾）。
- syscall 层（diag.rs K_WRITE/K_READ，用户缓冲区哈希）保持原样；分析脚本
  `harness/final-2026/analyze-c14-serial.py` 离线 join 两层哈希
  （同 off/len 哈希不一致 = usercopy/lifetime 嫌疑）。
- exec tag 保持 split-argv windows(2) 匹配 `("--crate-name","core")`，未改。

## 运行（唯一一次，`c14-diag-2400-20260813T105345Z`）

- 内核 `kernel-rv-c14diag-113bd2a51927`（sha256 `113bd2a5…`，容器内
  `make PLATFORM=riscv64-qemu features="c11diag kvirtio/c11diag
  ext4fs/c11diag runtime/c11diag" build`，log `.local/logs/build-c14diag-rv.log`）。
- disposable 镜像 `c11-repro-rv.img` sha256 `1243704a…`（≠ 官方
  `d74e4365…`；仅替换 /glibc/buildstorm_testcode.sh，本次运行前重新验证：
  debugfs dump 的脚本与 `harness/final-2026/c11-repro-testcode.sh` 字节一致
  `b0114ffd…`，mode 0755）。
- 容器 manifest `8d501be5…`（AGENTS.md 钉住），QEMU 9.2.1（pinned
  `.local/qemu-9.2.1`），8 GiB / 8 vCPU / -snapshot，2400 s 上限。
- 启动预检通过（psi 0.00 / idle 63.5% / mem 52.9G / load1 8.11 < 10）；
  **窗口内主机负载升到 avg 10.46 / max 18.6**（host-load 证据），TCG 客户机
  明显变慢（tg-xtask 预构建 3m30s，C11 run1 同期 1m16s）。
- 结果：qemu-status **124**；无完成标记；serial sha256 见
  `evidence/run-metadata.txt`。

## 串口证据（关键记录，均未编辑）

- `[C11A] exec p=258 a=0x1` —— **split-argv exec tag 首次确认生效**
  （`--crate-name core` 的 rustc 被标记；C11 run1/run2 的 tag 历史失效判断
  修正：run2 实际也有 7 个 `a=0x1`）。
- p=258 的 C11K 记录：256 open + 256 read（首256上限），**0 write/pwrite/
  writev** —— 该 core-rustc 全程只读未写，未到达归档写入阶段。
- `[C11F] OPEN` 120 条（120 个 inode↔路径绑定，含 rustup 工具链
  libcore rlib/rmeta 与构建产物）、`WRITE` 116 条（构建脚本小文件，全部
  o=0x0，无 .rlib 归档写入）、`READ` 33 条、`RENAME` 2 条（tg-xtask 预构建
  的 `libc.a.temp-archive-*.a` → `libc.a`）。
- **READBACK-MISMATCH 0**；窗口内全部读回（含重复读取的工具链 libcore
  rmeta/rlib 固定偏移，hash 恒定）一致。
- `st_name` / `could not compile core`：0 条。

## 归因

按计划决策树：故障点在 2400 s 窗口外（构建未推进到 libcore 归档写入），
**无法判定首边界**。已排除项仅限窗口内观察：FS 层读回一致
（同 inode 跨 rename 匹配机制就绪且静默）、DMA/设备层 C11 时已免责且本轮
无新反证。tagged 进程从未写 → C11K↔C11F 哈希 join（usercopy 判定支腿）
本轮无法练习。

记录（不修改，留待下轮排优先级）：core-rustc 约 2000 s 仅 open/read
（fd=7，读 0x340/0x2f/0x18 字节，O_CLOEXEC-only flags）—— 与已知
cagent-sh/executor wedge 类的关联未调查；主机负载抬高导致客户机 ~2.8×
变慢是窗口内未达故障点的主导环境因素（对比 run1：同脚本 1240 s 到达
core 编译）。

## 下轮选项（历史：round-1 写作；已被 round-2/3 计划取代）

1. ~~在更低负载窗口重跑~~（round-2 已执行，见上）。
2. ~~若继续遇"core-rustc 只读不写"~~（round-2 实际到达了归档写入阶段；
   只读停顿模式仅记录，见 round-2 结果节）。
3. exec tag 匹配保持现状（未引入新标记逻辑）。

## 限制

- round-1：单次运行、未达故障点、主机负载超门限部分窗口 —— 不构成任何
  GREEN 或修复证据；生产内核与 main 未动。
- round-2：到达归档写入但 SHADOW 未绑定（旧谓词漏掉临时 inode），无字节
  比对 → attribution-insufficient；同样不构成 GREEN/修复证据；生产内核
  与 main 未动。
- 分析脚本初始正则与内核 `{:#x}` 打印格式不符（误报"tag 从未触发"），
  已修正并重跑（`evidence/analyzer-summary.txt` 为修正后输出）。

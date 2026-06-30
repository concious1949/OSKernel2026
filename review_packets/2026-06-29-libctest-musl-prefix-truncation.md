# libctest-musl prefix truncation (lever B re-diagnosis, 2026-06-29)

**TL;DR.** The old lever-B framing ("~25 LA dynamic-TLS cases each fail; likely an unfixable musl wall") is **WRONG / stale (pre-clone-fix).** Reality on clean `31db380`:
- The clone fix already lifted **libctest-musl-LA from ~29 → 163 passing** (95 static + 68–69 dynamic, *all Pass!*, including dynamic `pthread_cancel_points/cancel/cond/tsd`).
- The remaining gap is a **prefix-execution truncation**, not per-case failures, not a crash, not a watchdog kill, and **not a kernel read bug**.
- It affects **BOTH arches**: `run-dynamic.sh` has 110 test lines; **LA executes ~68–69/110, RV executes 94/110**. `run-static.sh` has 107 lines; **LA executes 95/107, RV executes 107/107**.
- **No confirmed clean kernel fix.** Root mechanism is in the shell/harness execution flow and is plausibly busybox-LA userspace (OJ image, unpatchable) or a subtle pipe/scheduling interaction. Not worth rabbit-holing near DDL.

## Method
Clean worktree `/home/yxzhang/la-clk-probe-20260629` off `31db380` + non-perturbing probes (`make -B` REQUIRED — the Makefile's `kernel-la` target only depends on `mount.img`, so plain `make kernel-la` silently skips recompiles after the first build; this bit us once and produced two invalid probe runs). Probes:
- `ZZFATAL` (user/mod.rs): logs unrecoverable SEGV/ILL with vaddr+sepc+tid.
- `ZZEXEC` (task.rs sys_execve): logs every execve file+tid + any exec failure.
- `ZZRD` (ext4fs readat): logs offset/req/rsize for `*.sh` reads.
Plus LA + RV libctest walks (leak-proof), and `debugfs -c` extraction of the run scripts from both sdcards.

## Evidence (all on properly-rebuilt kernels)
1. **Scripts are byte-identical LA vs RV.** `libctest_testcode.sh` → `run-static.sh` (107 lines) + `run-dynamic.sh` (110 lines), `diff` = IDENTICAL across sdcards. The list contains the full regression cluster (regex_*/printf_*/pthread_cond_smasher/tls_*) at lines ~16 and 68–110.
2. **Clean exit, not a kill.** `initproc watchdog: group libctest-musl finished in 40s (exited, code 0)` — contrast libcbench-glibc's `exceeded 60s; killed ... timed-out`. The last executed test (`inet_pton_empty_last_field`) prints START → Pass! → END, then GROUP END immediately.
3. **No crash.** `ZZFATAL` count = 0 (probe verified compiled-in).
4. **No exec failure.** `ZZEXEC`: `runtest.exe` execve count = 164 = 95 static + 69 dynamic, then the next execve is the *next group* (`./busybox`, `./libc-bench`). No `ZZEXEC-FAIL`. So the shell simply stops issuing test commands after ~line 69.
5. **Kernel read is CORRECT.** `ZZRD` shows `run-dynamic.sh off=0 req=5348 rsize=5348` (whole file returned in one read) and `run-static.sh` read all the way to EOF (`off=4096 req=1024 rsize=1018`, total 5114). **`run-static.sh` is read completely yet still only executes 95/107** ⇒ the truncation is in shell *execution*, not file reading.
6. **Timing/length sensitive.** LA truncates worse than RV (slower TCG); the LA dynamic cut point varied 68 vs 69 between two builds differing only in added log lines.

## Interpretation
busybox `sh` executes only a prefix of each run script then exits cleanly (code 0), even though the full script content is available (kernel read returns it). LA (slow) gets through fewer lines than RV (fast). This is a shell/harness execution-flow truncation:
- It is **not** the musl dynamic-TLS wall (those dynamic cases are simply never reached; the ones that ARE reached pass).
- It is **not** kernel-side crash / watchdog / read corruption (all ruled out with verified probes).
- Most likely busybox-LA userspace behavior (the busybox binary is arch-specific and ships in the OJ sdcard ⇒ unpatchable), or a subtle pipe/SIGPIPE/scheduling interaction in how `libctest_testcode.sh` drives the sub-scripts.

## Verdict
Potential upside if it were cleanly fixable is real and **both-arch** (RV ~+16 dynamic, LA ~+41 dynamic + ~12 static — note RV is NOT maxed on libctest). But there is **no confirmed clean kernel fix**, the mechanism is unpinned and likely image-side, and any attempt touches the shell/exec/pipe path with regression risk to the banked `1849.97`. **Recommend NOT pursuing near DDL.** If revisited: trace busybox `sh`'s syscalls in the last ~2 lines before it stops (what does it do right after the 69th test's `wait4` returns — does it read the next chunk, hit a failed syscall, or just exit?), and compare a `cat run-dynamic.sh | sh` vs `sh run-dynamic.sh` invocation. Probe worktree + logs retained at `la-clk-probe-20260629` (uncommitted ZZ* probes).

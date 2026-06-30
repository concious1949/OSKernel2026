# LA pthread-cancellation hang — root cause of the libctest-la deficit

**Investigated 2026-06-26 (lever ② "fix A"). Root cause found; fix is core trap-handling (risky). Not yet fixed.**

## Symptom → mechanism (proven by trace)
libctest-la scores **29** vs musl-rv **190** (~−160). Cause is NOT 100 individual failures — it's **one hang that tears down the whole group**:
- libctest runs as `busybox sh <runtest>` (`run_test_script` → `script_command`), a **userspace** harness (unlike LTP's resilient kernel per-case harness `run_ltp_cases`).
- The group runs the basic cases (argv…memstream, both suites, all `Pass!`), then hits **`pthread_cancel_points`**, which hangs. The watchdog kills the wait4-blocked **harness task** (not the hung leaf), and the **group ends** — every case after it (`pthread_*`, `qsort`, `regex_*`, `search_*`, `strtod*`, …) is scored 0. That tail ≈ the entire −160.

## Why pthread_cancel_points hangs (traced on QEMU 10.0.2, kernel-la + probes)
musl cancellation: `pthread_cancel` sets `t->cancel=1` + `tkill(tid, SIGCANCEL=33)`; the target's blocked cancellation-point syscall must return EINTR so musl's handler/`__syscall_cp` runs `__cancel` → thread exits → `pthread_join` wakes.

Probe sequence for the cancelled child (task 293, main 292):
- `ZZTK t=293 s=33 self=292` — cancel **sent**, target **found** (tkill thread-lookup works).
- `ZZDEL s=33 t=293` — SIGCANCEL **delivered** (blocked syscall returned EINTR, handler frame installed). PC snapshot: `pc=0x12003f2a8 handler=0x12003233c` (both sane userspace addrs).
- `ZZSR t=293` — the thread **returns from the handler** (sigreturn) **exactly once**.
- **`ZZEXIT-T t=293` NEVER fires** — the thread does **not** exit. (In the whole static window: 1 cancel sent, 1 delivered, **0 thread-exits**.)

So: delivery works; **the cancel never completes** — the handler runs, returns via `sigreturn` *without* redirecting to `__cancel`, and the thread **re-blocks** in the syscall → `pthread_join` (main 292) hangs → harness killed at +15s → group dies.

## Root cause: NOT pinned. Every kernel-side hypothesis refuted (2026-06-26, deep trace)
The kernel side of cancellation appears **correct** on LA — each candidate was checked and ruled out:
- **Missing syscall** — no; `tkill`(130) is dispatched, no ENOSYS warnings.
- **Signal-context layout** — no; LA `MContext { pc; gregs[32]; … }` matches musl's `mcontext_t`.
- **PC restart** (initial guess) — **refuted**; `syscall_ok()` does `era += 4` on LA (`polyhal-trap/.../loongarch64.rs:34`), same as RV's `sepc += 4`, *before* the dispatch — so the handler's saved PC is correctly *after* the syscall.
- **TLS/thread-pointer not set** — no; `sys_clone` sets `cx[TLS]=regs[2]=$tp` from the `CLONE_SETTLS` arg (`task.rs:192`).

**What the trace proved:** SIGCANCEL is sent (tkill finds 293), **delivered** at the worker's *startup* — snapshot `pc=0x12003f2a8 ret=0 sys=220(clone)`, i.e. the cancel lands at the clone-child entry **before** the thread reaches a cancellation point — the handler **runs and returns** (`ZZSR` once), and the thread then **never exits** (`ZZEXIT-T` never fires for 293) and the test hangs. So the kernel delivers everything correctly, yet **musl's cancellation state machine never completes the cancel** on LA.

The remaining suspect is a subtle kernel↔musl detail (e.g. an LA `TP_OFFSET`/`__pthread_self` mismatch so `self->cancel` reads the wrong flag, or a musl-cancel-state issue) that needs **userspace/musl-level debugging** (GDB into the test, or tracing 293's syscalls after the handler) to pin — a much larger, uncertain effort. **No clean kernel fix has emerged.**

## Fix options
- **(A) Fix the LA cancellation — UNPINNED.** After a deep trace the kernel side looks correct (delivery/PC/TLS all fine); the break is in the kernel↔musl cancel handshake, which needs userspace/musl-level debugging to locate. No clean fix in hand; uncertain effort, and any change would be in core trap/signal code (high blast radius). **Not recommended without a confirmed root cause.**
- **(B) Make libctest resilient (medium, LOWER risk).** Run libctest via the kernel per-case harness (like LTP) or kernel-side-quarantine the hanging cancellation cases, so one hang doesn't kill the group. Recovers the **non-pthread tail** (regex/search/strtod/qsort/… — pure-userspace libc that should pass on LA); the pthread cases still fail but the group survives. Doesn't touch trap code.

## Recommendation
A is a deeper hole than the initial read suggested — every kernel-side root cause was refuted, so it now needs musl-level debugging for uncertain, compressed-value gain. **Recommend: bank the burner-quar (done, on GitLab); if we still want libctest-la points, do (B)** (recovers most of the tail at low risk). Keep this packet as the record so A can be resumed later with userspace tracing if it ever becomes worth it.

Repro: kernel-la + probes on `ZZTK`/`ZZDEL`/`ZZSR`/`ZZEXIT-T`/`ZZPC`, bounded LA-10.0.2 run (`run_cancel.sh`), grep the `pthread_cancel_points` window. Probes reverted; la-fix clean on `7765378`.

---

## Update 2026-06-28 (lever-3 re-attack): kernel signal path PROVEN correct via live era probes; bug is past the kernel

Re-ran with 7 probes on clean main `540242d` (`la-fix`, option B stashed): `ZZCLONE` (clone tls), `ZZFWAIT` (futex-wait enqueue), `ZZFW` (futex_wake), `ZZTX` (thread_exit), `ZZSEND` (tkill), `ZZSIG` (signal delivery: saved era+handler), `ZZSR` (sigreturn: **restored era**). Decisive capture at `pthread_cancel_points`:
```
ZZCLONE parent=292 child=293 tls=0x1200a27c8   # worker thread, real TLS pointer (clone TLS OK)
ZZSEND  from=292 to=293 sig=33                  # main pthread_cancel(293): t->cancel=1 then tkill SIGCANCEL
ZZSIG   tid=293 sig=33 era=0x12003f2a8 hdlr=0x12003233c
ZZSR    tid=293 era=0x12003f2a8                 # restored era == saved era (NO redirect lost)
ZZFWAIT tid=293 uaddr=0x12009dbe0 val=0xFFFFFFFF80000000  # worker then blocks in futex forever
```
**What this PROVES (new, beyond the 06-26 pass):**
- **Kernel signal save/restore is byte-correct.** `ZZSIG`/`ZZSR` era are *identical* → musl's cancel_handler did **not** rewrite `uc_mcontext.__pc` (it took the else branch — correct, because the cancel landed at `0x12003f2a8` = thread startup, *before* any cancellation point). The kernel faithfully restored exactly what musl left. So "kernel drops the handler's pc redirect" is **refuted live** (not just by reading). UContext offset also confirmed byte-exact (regs@176 = musl uc_mcontext; SigSetExtended=128, UStack=24).
- **Address space is fully shared** (`thread_clone`: `page_table.clone()` Arc + `pcb.clone()` Arc), so main's `t->cancel=1` write is in the same physical memory the worker reads. "memory not shared" refuted.
- **The break:** the worker reaches its cancellation-point futex (`ZZFWAIT 293`) with cancel already pending, but musl's `__syscall_cp` `__cp_begin` check did **not** short-circuit (it made the syscall) → `self->cancel` was read as 0 at that point, OR `0x12009dbe0` is a startup-handshake/`__tl_lock` futex, not the cancellation point. main(292) is parked in `pthread_join` (futex `0x200022b30` val=2 = locked+waiters). **No `ZZFW` ever fires** → neither thread wakes the other → deadlock. The worker never reaches `thread_exit` (`ZZTX` absent).
- **pthread_cond also hangs** (no cancel involved) → there is *also* an inter-thread futex/lock wakeup deadlock, consistent with the `val=2` (locked+waiters) lock-word picture. Common thread: any inter-thread handshake (cancel-exit→join, cond signal→wait) deadlocks on LA.

**Strategic implication:** every *kernel* path on the cancel/signal side is now proven correct, so there is **no clean kernel signal-side fix in reach**. The remaining root cause is either (a) a subtle kernel↔musl ABI detail in *thread startup* (the era probes only cleared the signal path, not the new-thread initial-context / first-syscall path), or (b) a musl-LA lock/futex ordering that the kernel's polling-futex semantics expose differently than a real Linux futex. Pinning it needs **GDB into worker 293 at the `0x12009dbe0` futex**: read `self->cancel`, get the backtrace (is it in `__syscall_cp`? `__tl_lock`? `__pthread_exit`?), and decode what `0x12009dbe0`/`0x200022b30` are. Infra ready (`attach-gdb.sh`, `gdbcmds*.txt`). Probes live in `la-fix` clean-main working tree; option B stashed (`git stash list`).

**EV note:** even a full fix recovers only libctest-la (≈29→~140) + libcbench-la pthread + a few LTP — and per the 06-28 botharches OJ result the LA gains are largely masked by RV timing noise (±~126). Recommend this stays a research thread, not a DDL bet.

### Probe round 2 (2026-06-28, ZZPS struct-pthread dump) — narrowed to a self/TLS mismatch
Added `UserTask::zz_dump_pthread(tp, want_tid)` (task.rs, before `release()`) called from `handle_signal` when sig==CANCEL; reads the worker's user memory via `page_table.translate`. Plus probes: ZZCLONE/ZZFWAIT/ZZFW/ZZTX/ZZSEND/ZZSIG/ZZSR (all live in `la-fix` clean-main working tree, uncommitted; option B git-stashed). Capture at `pthread_cancel_points`:
```
ZZSEND from=292 to=293 sig=33                 # main pthread_cancel: tkill targets 293 ⇒ main's t->tid==293
ZZSIG  tid=293 era=0x12003f2a8 hdlr=0x12003233c
ZZPS self=0x1200a26f0 off=-0xd8  tid=0 detach=0 cancel=0 cd=0x0
ZZPS self=0x1200a2678 off=-0x150 tid=0 detach=0 cancel=0 cd=0x0   # two self-ptr structs near tp, BOTH tid=0/cancel=0
ZZSR   tid=293 era=0x12003f2a8                 # handler early-returned (cancel==0): no PC redirect, no self-tkill
# tidword scan of [tp-0x800, tp] for value 293 ⇒ NO HIT
```
**Deductions:** (1) the SIGCANCEL handler hit musl's first early-return `if(!self->cancel||canceldisable) return;` — proven by *no* PC redirect AND *no* self-tkill (only 2 ZZSEND total, none 293→293). So the worker reads `self->cancel==0`. (2) The worker's `$tp`-relative struct (what `__pthread_self()` returns) has tid=0/cancel=0, and 293 is NOT in [tp-0x800,tp] — but main's `t` has tid=293. **⇒ the worker's `__pthread_self()` and main's `t` are different structs.** Memory IS shared (proven), futex_wake works (31×), threads exit (82×) — so this is cancellation/TLS-specific, not general. (3) clone TLS arg order is the generic (flags,stack,ptid,tls,ctid) and the kernel maps TLS→regs[2]=$tp (verified); ZZCLONE shows tls=0x1200a27c8 passed, and ZZPS used that as tp. So either the kernel loads a $tp that doesn't match what musl thinks `t`'s TP_ADJ is, or the tid offset assumption (0x30) is wrong / the struct is the other side of tp.
**NEXT (probe round 3, ready to write):** widen `zz_dump_pthread` to (a) raw-hex dump [tp-0x100, tp+0x20] and (b) scan [tp-0x2000, tp+0x800] for the value `want_tid` (293) to locate main's `t` relative to the worker's tp. That pins whether it's a TP_ADJ/offset mismatch (kernel gives wrong $tp) or a struct-layout misread. If `t` is found at the musl-expected offset with cancel=1, the bug is the worker's $tp; if `t` is far/absent, it's a clone-TLS address bug. **Remote state: `la-fix` on clean main `540242d` + all ZZ probes (uncommitted); option B stashed (`git stash list`); apply scripts `apply_zzps*.py` in la-fix. Reach via Mac `ssh -J sirgroup yxzhang@10.102.35.44` (direct route to cslab is down; sirgroup=10.102.109.3 is the jump). Build `bash build.sh` (~40s, BUILD_RC=0), validate `bash run_cancel2.sh` (leak-proof, ~145s to reach pthread cluster), grep `la-cancel-ts.log` for ZZ lines.**

### ROOT CAUSE LOCALIZED (2026-06-28, probe rounds 3-4): worker $tp overlaps main $tp ⇒ broken per-thread TLS
Raw-hex dump near the worker's tp showed main's tid (`0x124`=292) and main's futex ptrs (`0x200022b08/b30`) sitting right in the worker's tp neighborhood, and the tid-293 scan over [tp-0x2000,tp+0x800] found **no 293 at all**. Added `sndtp` to the ZZSEND probe to log the canceller's (main's) $tp. Result:
```
ZZSEND from=292 to=293 sig=33 sndtp=0x1200a2740   # main(292) $tp = 0x1200a2740
ZZCLONE parent=292 child=293 tls=0x1200a27c8       # worker(293) $tp = 0x1200a27c8
# delta = 0x88 (136 bytes)
```
**main's $tp (0x1200a2740) and the worker's $tp (0x1200a27c8) are only 0x88 apart.** Two distinct threads' thread-pointers must be far apart (each gets its own mmap'd stack+TLS block); 0x88 < `sizeof(struct pthread)`, so **the worker's TLS block overlaps main's**. Therefore the worker's `__pthread_self()` resolves into *main's* struct-pthread region → it reads *main's* `cancel`=0 (main was never cancelled), never sees the `cancel=1` that pthread_cancel wrote into the worker's *real* struct. Same root explains pthread_cond / join / tsd: every secondary-thread TLS access is reading the wrong (overlapping) block.

The clone `tls` arg (0x1200a27c8) is exactly what the kernel loaded into `regs[2]=$tp` (mapping verified) and exactly what musl passed in a3 — so the *value* round-trips fine; the problem is that **musl computed an overlapping per-thread TLS**, which means musl's view of the static-TLS size / TLS template is wrong. That is set up from the **kernel's ELF loader + auxv** (PT_TLS handling, AT_PHDR/PHENT/PHNUM, and how the initial stack/auxv is built for LA). Main-thread TLS works because musl sets the main `$tp` itself via `move $tp` in userspace using static TLS; secondary-thread TLS placement depends on musl's tls-size bookkeeping seeded at startup.

**NEXT (round 5):** compare RV vs LA on (1) the ELF loader's PT_TLS handling and the auxv (AT_PHDR/AT_PHENT/AT_PHNUM/AT_BASE/AT_ENTRY) the kernel pushes onto the initial user stack — grep the kernel ELF/exec loader (`exec_with_process` / wherever auxv is built) for arch-specific TLS/phdr handling; (2) print, at the FIRST pthread_create, musl's requested mmap size + returned addr (probe `sys_mmap`) to see if the worker's stack/TLS mmap lands in the static region (0x1200axxx) instead of the mmap region (0x2000xxxx) — if it does, the bug is mmap placement; if the mmap is fine but musl still carves the TLS overlapping, the bug is the auxv/PT_TLS the kernel reported. Strong hypothesis: **LA initial-stack/auxv or PT_TLS setup makes musl mis-size static TLS**, so the first dynamic thread overlaps main. This IS a kernel-side, fixable bug (unlike the signal path, which is proven correct).

### Rounds 5-6 (2026-06-28): pinned to musl's per-thread tp landing OUTSIDE its own mmap
ZZMMAP probe (`sys_mmap`, len>=0x8000) + full clone-args probe (`ZZCLONE` now logs flags/stack/ptid/tls/ctid). At worker creation:
```
ZZMMAP tid=292 hint=0x0 len=0x23000 ret=0x200000000 anon=true   # worker stack+TLS mmap, correctly in the mmap region
ZZCLONE parent=292 child=293 flags=0x7d0f00 stack=0x200022ad0 ptid=0x200022b28 tls=0x1200a27c8 ctid=0x200022bd0
```
flags=0x7d0f00 = VM|FS|FILES|SIGHAND|THREAD|SYSVSEM|**SETTLS**|PARENT_SETTID|CHILD_CLEARTID|CHILD_SETTID (normal pthread). **stack, ptid, ctid all correctly point INTO the fresh mmap (0x200022xxx); only `tls=0x1200a27c8` points into the static/main-TLS region, OUTSIDE the worker's own 0x200000000–0x200023000 mmap.** The kernel maps tls→regs[2]=$tp verbatim (confirmed), and musl's loongarch64 clone.s puts tls in a3 (which the kernel reads correctly, since stack=a1/ptid=a2/ctid=a4 are all right) ⇒ **musl's `__copy_tls`/`TP_ADJ(new)` itself computed a thread pointer outside the thread's mmap.** auxv looks fine (Phdr/Phnum/Phent present) and the MAIN thread's TLS works (early libctest cases pass, errno works), so PT_TLS *is* found correctly.

**Where this leaves it:** the defect is in the per-thread TLS layout (`__copy_tls`, TLS_ABOVE_TP path) producing an out-of-mmap tp on LA. Two possibilities: (a) it's a **musl-LA userspace bug** in the image — then we **cannot fix it** (OJ ships the image; and musl works on real LA, so unlikely to be a pure musl bug); (b) more likely, the kernel hands musl one subtly-wrong datum that only `__copy_tls` (not main `__init_tls`) consumes — candidates: the **TLS template alignment/size** musl derives, or the value of `libc.tls_size`/`tls_align` seeded from PT_TLS `p_align`/`p_memsz`. **NEXT (round 7):** (1) run the SAME probes on RV to confirm RV's worker tls lands inside its mmap (proving LA-specific divergence); (2) GDB into `__copy_tls`/`__pthread_create` on LA (infra ready) and read `libc.tls_size`, `libc.tls_align`, `libc.tls_head->{offset,size,align}` — compare to the PT_TLS in the LA entry-static.exe (objdump -p) and to RV; (3) check the kernel's PT_TLS handling for `p_align` (LA may need 16-byte TLS align; a wrong/zero align would make `__copy_tls`'s `-(uintptr)&...&(align-1)` rounding wrap). **Verdict so far: real, kernel-observable, precisely localized — but the fix may be unreachable if it lives in the image's musl. Recommend confirming (a)-vs-(b) via GDB before investing a fix; if (a), abandon (can't change OJ musl). EV remains low vs DDL (botharches proved LA gains are RV-noise-masked on OJ).**

### Round 7 (2026-06-28): previous musl/TLS-size conclusion was wrong; root cause is LoongArch `clone` arg order
The decisive clue in rounds 5-6 was reinterpreted: for pthread creation,
```
ZZCLONE parent=292 child=293 flags=0x7d0f00 \
  stack=0x200022ad0 ptid=0x200022b28 tls=0x1200a27c8 ctid=0x200022bd0
```
`stack`, `ptid`, and the value logged as `ctid` were all in the worker mmap; the value logged as `tls` was in static/main TLS. That is exactly the signature of **kernel-side syscall-argument decoding swapped for LoongArch**: the real TLS pointer was in arg4, while arg3 was the static `__thread_list_lock`/ctid-side pointer.

The kernel had one generic non-x86 decode:
```
clone(args[0], args[1], args[2], args[3] /* tls */, args[4] /* ctid */)
```
This is right for RV here, but wrong for LA. Fix:
```
#[cfg(target_arch = "loongarch64")]
clone(args[0], args[1], args[2], args[4] /* tls */, args[3] /* ctid */)
```

After applying only that decode change, the same probe flips to:
```
ZZCLONE parent=292 child=294 flags=0x7d0f00 \
  stack=0x200022ad0 ptid=0x200022b28 tls=0x200022bd0 ctid=0x1200a27c8
```
Now the worker `$tp` is in its own mmap, and cancellation behaves like musl expects. The old "musl computed an out-of-mmap TP" conclusion is superseded: musl passed the right TP, but the kernel read the wrong argument register for LA.

Candidate:
- Branch: `wip/la-clone-abi-20260628`
- Commit: `08acf0e` (`syscall: decode LoongArch clone tls argument correctly`)
- Base: clean `540242d`
- GitLab: pushed 2026-06-28

Validation:
- Clean remote worktree `/home/yxzhang/la-clone-abi-20260628`: BUILD_RC=0, `kernel-rv` soft-float, `kernel-la` built.
- Basic gate on candidate: RV PASS (`RV_GATE_RC=0`), LA PASS (`LA_GATE_RC=0`).
- Probe run on `la-fix` with ZZ instrumentation and the same fix: `RUN_RC=0`; `libctest-musl` reaches group END; static and dynamic `pthread_cancel_points`, `pthread_cancel`, `pthread_cond`, and static `pthread_cond_smasher` all start+end instead of hanging.

Remaining risk: no full/OJ score yet. This is a core ABI fix but very targeted: it only changes LoongArch `clone` syscall argument decoding; RV and x86 paths are untouched.

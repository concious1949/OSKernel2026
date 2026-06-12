# TASK-023 CLOSURE DIRECTIVE (binding, 2026-06-12 10:20 CST)

To the WSL Codex running `TASK-023-20260611-185622`: this directive ends
the open-ended fix-and-rerun loop. You have run ~15 LA full rounds
(la-full v1..v7, final series through final-v6). The repair loop has done
its job — the remaining failures are NOT TASK-023 scope.

## Scope clarification (why you keep "failing")

TASK-023's acceptance is SURVIVABILITY: no freeze, no output stall >120s,
no kernel panic/page-error, every non-SKIP group prints START/END, clean
poweroff, QEMU exit 0, basic/busybox/lua not regressed. It does NOT
require every group's content to pass. LTP cases exiting 139, `/dev/null`
damage from hostile LTP cases, or any per-case failure inside a group are
TASK-024/025/030 scope. If your harness invocation treats those as a run
failure, the harness expectation you are using is too strict for THIS
task — judge survivability, not content.

## Binding closure rules

1. `la-full-final-v6` is the LAST LA repair round. When it ends:
   - If LA meets the SURVIVABILITY bar above: do NOT touch LA again. Run
     ONE RISC-V full (same profile, TIMEOUT_SECONDS=6600). If RV meets the
     bar too, TASK-023 is ACCEPTED — go to step 3.
     If RV fails the bar on an RV-only issue, you may do at most ONE
     targeted RV fix + ONE RV rerun, then close either way.
   - If LA fails the survivability bar with a NEW freeze/stall/panic: one
     targeted fix + one final LA rerun (v7) is allowed, then close either
     way.
   - If LA "fails" only on group-content signals (LTP 139 storms,
     /dev/null damage, group not green): STOP. That is not TASK-023
     scope. Close now per step 3 with those findings routed to follow-ups.
2. Hard wall clock: produce the closure output by 14:00 CST today
   (2026-06-12) even if a run must be cut short. Do not start any round
   that cannot finish before the wall.
3. Closure output (MANDATORY, in this order):
   a. COMMIT EVERYTHING: all kernel/harness fixes accumulated across the
      ~15 rounds (socket backpressure, hexdump, timer deadline/scan/
      trylock, taskmap guard, keyring stubs, futex, sockaddr checks, LTP
      case-name fix, ...) must be committed in the WSL worktree
      immediately — they are the most valuable asset of this run and must
      not live only in a dirty tree. Push if credentials allow; otherwise
      record the publication blocker.
   b. Write the closure review packet
      `review_packets/2026-06-12-TASK-023-closure.md`: per-round history
      (one line each), survivability verdict for LA and RV (with log
      paths), final budget table + measured per-group seconds, LTP RUN
      line counts and `: 0` pass counts per libc, and a remaining-blocker
      table routed to owners: glibc/loader + exit-139 storms -> TASK-024;
      /dev/null + /proc surface damage/resilience -> TASK-025 (devfs
      hardening: /dev/null|zero|urandom must survive hostile unlink/
      recreate) ; memory pressure -> TASK-030; per-case content ->
      TASK-026/027.
   c. Update TASK-023 in TASK_QUEUE.md: `completed` if both arches met
      the survivability bar, else `completed (partial: survivability
      accepted, content blockers routed)` with the packet linked. Update
      HANDOFF.md and AGENT_LOG.md.
4. After closure, STOP. Do not start TASK-024 work inside this run; the
   queue dispatches it separately.

Authority: user decision 2026-06-12 morning ("final-v6 如果还不能通过 LA
full，就不要继续无限修；让远端产出阻塞报告/剩余 blocker") + Claude
planning session. Recorded in TASK_QUEUE.md TASK-023 card (CLOSURE RULE)
and HANDOFF.md.

# Strategy

Updated 2026-08-11 for the C11 OJ trial.

## North Star

Keep an immutable judged candidate while developing the next change on a
separate branch. Start from a deterministic failure, fix the smallest shared
root cause, and promote only evidence-backed snapshots.

This is no longer an initial score-expansion campaign. The final-round problem
is correctness and completion under the official BuildStorm/CAgent workload,
on both architectures, within a real 3,000-second platform budget.

## Operating Model

- sirgroup is the only source-edit, Git, build, and QEMU endpoint.
- `dev/*` receives frequent coherent checkpoint commits and pushes.
- GitLab `main` remains the currently judged candidate until explicit promotion.
- Mac is a read-only OJ interface and receives a One Way Safe source backup.
- Trusted evidence comes only from the pinned offline container, QEMU 9.2.1,
  official assets, and exact runner/validator command shapes.
- Full logs stay under local evidence storage; `PLAN.md` records only verdict,
  next action, and packet path.

## Result-Driven Branching

While the C11 OJ result is pending, do not make speculative changes to `main`.
Classify the first result before choosing the next technical task:

| OJ result | Next action |
| --- | --- |
| libcore `st_name`/archive corruption recurs | Resume the C11 first-boundary archive diagnostic from the earliest mismatch; do not add unrelated locks or tuning. |
| BuildStorm COMPILE and CAgent pass | Treat C11 as an OJ-GREEN candidate, then close the official RV/LA/CAgent matrix and stability repeats. |
| Known executor `current_task()` panic | Build a deterministic executor-lifecycle reproducer and fix that path only. |
| Different first failing group | Open one narrowly scoped packet and reproduce that group before changing code. |
| Infrastructure or checkout failure | Fix publication/build inputs without attributing a kernel functional regression. |

## Implementation Loop

1. Record the exact starting commit, source manifest, environment, and failure.
2. Reproduce with the smallest official-shaped focused case available.
3. Instrument only the first unresolved boundary; probes must be feature-gated
   and absent from production kernels.
4. Make the smallest shared fix and add a deterministic contract test.
5. Run the focused red/green gate on RV and LA in proportion to the change.
6. Run offline `make -B all`; verify real ELF outputs and scan out diagnostics.
7. Commit and push a checkpoint to `dev/*` with an honest evidence summary.
8. Run cumulative official gates before requesting promotion to `main`.

## Acceptance Ladder

Evidence strength increases in this order:

1. Host/unit contract test.
2. Focused guest test under the official architecture command shape.
3. Dual-architecture cumulative regression.
4. Offline clean production build from the candidate snapshot.
5. Official 3,000-second RV/LA/CAgent run with completion markers.
6. OJ trial tied to an exact GitLab SHA.
7. Physical-board run.

Passing a lower rung never substitutes for a higher one. Running longer than an
old failure point is progress evidence, not success. Exit 124 or a missing
completion marker remains TIME-RED.

## Current Technical Priorities

1. Await and classify the C11 OJ result without automatic resubmission.
2. Preserve the C11 production tree, hashes, and raw run evidence.
3. Close only the first newly observed functional failure.
4. Complete RV validator, LA1/LA2, and CAgent 10/10 in the official limit.
5. Keep board support explicitly pending until real hardware evidence exists.

## Risks and Controls

| Risk | Control |
| --- | --- |
| Archive corruption is nondeterministic | First-boundary probes, source/sector hashes, exact run provenance. |
| Host load causes misleading timeouts | Keep official 3,000-second semantics; record load and never relabel exit 124. |
| Generated lwext4 archives hide C changes | Rebuild from vendored C in `build.rs`; exclude generated `.a` from commits. |
| Two Git authorities diverge | sirgroup only; Mac push disabled and source sync is one-way. |
| Diagnostic code leaks into candidate | Feature-off production rebuild plus string scan and source manifest. |
| Broad fixes regress another architecture | Shared contract tests and cumulative RV/LA gates. |
| Evidence overwhelms active context | Compact `PLAN.md`, routed packet, raw logs outside Git. |

## Historical Strategy

The preliminary M0-M4 ROI plan and Hermes/WSL workflow are preserved in Git
history, `DECISION_LOG.md`, and historical packets. They explain how ByteOS was
selected and how the preliminary score reached `1849.97`; they are not current
execution instructions.

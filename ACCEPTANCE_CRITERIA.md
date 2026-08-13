# Acceptance Criteria

Updated 2026-08-11. Machine-checkable evidence is the source of truth.

## Change Acceptance

A development change is accepted only when all applicable conditions hold:

1. It starts from a recorded deterministic failure or explicit contract gap.
2. The diff is limited to the intended source, test, and documentation scope.
3. A focused test proves red-before/green-after, or the packet explains why a
   red baseline cannot be obtained.
4. Relevant previously green RV and LA regressions remain green.
5. Official tests, markers, clocks, CPU counts, and timeouts are unchanged.
6. Diagnostic probes are feature-gated and absent from production outputs.
7. `PLAN.md` records the verdict and routes detailed evidence to one packet.
8. Commit and push happen only with the authorization required by `AGENTS.md`.

## Build Acceptance

- Repository-root `make all` runs offline in the pinned contest container.
- It emits real ELF files `kernel-rv` and `kernel-la`.
- Dependencies are source-vendored; no evaluation-time network is required.
- lwext4 is rebuilt from vendored C source rather than trusting tracked `.a`.
- The production configuration uses the intended 256 MiB heap and no resident
  diagnostic feature or probe string.
- The exact source manifest, output hashes, sizes, command, and log are recorded.

## Focused Guest Acceptance

- The test uses QEMU 9.2.1 and the final-round architecture command shape.
- Official images are never modified in place; writable tests use disposable
  copies or snapshot mode.
- The target group emits its required start/end markers and validator result.
- A group followed by a later panic is reported as target-group GREEN plus the
  later failure, not as a clean whole-run pass.
- Exit 124, host timeout, or a missing completion marker is TIME-RED regardless
  of progress beyond an earlier failure point.

## Official Final-Round Acceptance

An official run uses the unmodified `final-2026` suite at source
`b5ec6ef8497e1818cbdec3b54bb722f036e57972`, official images, 8 vCPUs, 8 GiB,
QEMU 9.2.1, snapshot mode, and the exact 3,000-second total limit.

Pre-board acceptance requires:

- RV validator PASS;
- LoongArch LA1 and LA2 PASS;
- `BUILDSTORM_TOOLCHAIN ok`;
- `BUILDSTORM_MINIBUILD ok`;
- `BUILDSTORM_COMPILE mode=multi ok=true` with the correct architecture and
  artifact-size validation;
- CAgent 10/10 glibc cases on RV and LA;
- required completion markers and clean shutdown or a precisely classified
  fatal result;
- a clean exported snapshot that reproduces the tested production kernels.

## OJ Acceptance

- Submit only a remotely verified GitLab `main` SHA.
- Record the exact SHA and submit once unless another attempt is explicitly
  authorized.
- Archive corruption, panic, missing group completion, checkout failure, and
  timeout are distinct failure classes.
- BuildStorm COMPILE plus CAgent success makes an OJ-GREEN candidate; it does
  not replace the remaining local official matrix or physical-board gates.

## Physical Acceptance

VisionFive 2 and LoongArch 2K1000LA support remains unaccepted until official
cases and hardware are available and real boot/test evidence is recorded.

## C11 Gate Snapshot

| Gate | Current verdict |
| --- | --- |
| Offline production `make -B all` | PASS, RV `5528790d…`, LA `e3004499…` |
| Kernel source manifest | PASS, 177/177 |
| Storage-contract target group | GREEN once per architecture; RV next group hit known executor panic |
| RV short-core | PROGRESS-GREEN/TIME-RED, no completion marker |
| Official BuildStorm COMPILE | 0/3 complete |
| Official CAgent RV/LA | Pending |
| OJ C11 trial | Submitted at `c3c8c4da`, result pending |
| Physical boards | Pending |

Current evidence and limitations are authoritative in `PLAN.md` and
`review_packets/2026-08-10-c11-libcore-integrity/README.md`.

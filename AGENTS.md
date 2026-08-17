# Repository Guidance

## Purpose

This repository is the 2026 OS kernel contest entry based on ByteOS.  The
  active goal is the `final-2026` final-round suite, not the archived preliminary
  score campaign.  Live GitLab `main` is the C11 OJ-trial commit `c3c8c4da`
  (kernel tree `767ad4ce`), submitted on 2026-08-11 and ACCEPTED (40 pts,
  user-reported 2026-08-12).  Development branches start from that immutable
  trial baseline.

## Current phase marker

- Phase: C11 OJ trial ACCEPTED at `c3c8c4da` (40 pts; C12 CAgent-first
  scoring order active on `dev/post-c11-20260811`).  Production kernels are
  RV `5528790d…` / LA `e3004499…`, feature-off at the 256 MiB heap.  OJ
  output classification (evidence in
  `review_packets/2026-08-12-c12-cagent-first/`): toolchain/minibuild OK on
  both arches, then BuildStorm compile RED — RV executor.rs:293 slot panic,
  LA rustc fixed-PC SIGSEGV — and CAgent NOT REACHED (0 testcase records;
  cagent sorted after the never-completing buildstorm group).  C12 moves
  cagent ahead of buildstorm in the initproc group order on top of the
  verified RV sepc fix1.  Do not automatically resubmit; classify and get
  authorization first.
- Official suite: `oscomp/testsuits-for-oskernel` branch `final-2026`, audited
  at `b5ec6ef8497e1818cbdec3b54bb722f036e57972` (tree
  `48bf203392eff13d85e7ad51674be4e615c4c2f1`). This revision keeps the
  static `ss` image inputs and changes the BuildStorm judge to the timed-build
  Linux baselines, excluding the untimed `tg-xtask` prebuild. The RV/LA
  reference images were replaced on 2026-07-29 with prebuilt `tg-xtask`
  content and are pinned separately by size and SHA256 in the verification
  harness. The official evaluation-platform total limit is 3,000 seconds,
  per the 2026-07-30 organizer notice. The guest script's older 14,400-second
  command guard is only an inner safety bound and does not override the
  platform limit.
- Detailed status, evidence gaps, and next action live in `PLAN.md`.  Update
  that file after each focused red/green result and whenever a gate changes
  state.  Keep durable diagnostic detail in `review_packets/`; do not create a
  second active progress file.

## Context budget and document routing

- A normal development turn reads `AGENTS.md`, the concise `PLAN.md`, and only
  the evidence packet explicitly named by the current PLAN task.
- Do not scan all review packets or load the full historical plan by default.
  `review_packets/README.md` is the compact evidence router.
- `review_packets/2026-07-30-plan-history-archive.md` is a preservation archive,
  not a startup document. Read it only to answer a specific historical
  question that the concise PLAN and routed packet cannot answer.
- Keep transient commands and full transcripts in the candidate evidence
  directory. Add only the result, next action, and evidence link to `PLAN.md`.
- Keep `PLAN.md` below 200 lines. Archive superseded detail before it reaches
  that limit; never discard experiment history.
- When working inside a specific module, read only the corresponding module
  page under `docs/wiki/modules/` (package, kernel subdomain, or tooling page)
  and the pages it links to, plus the sources those pages cite; do not
  re-derive module structure from a full source sweep.
- When an interface, boundary, invariant, architecture difference, or
  verification entry changes, update the corresponding wiki module page in the
  same change and run `make wiki-check` before reporting completion.

## Non-negotiable acceptance gates

1. Repository-root `make all` must build offline in the contest image and emit
   real ELF files `kernel-rv` and `kernel-la`.
2. RISC-V64 and LoongArch64 must both be verified with the final-round QEMU
   command shape.  QEMU 9.2.1 is the submission reference; results from other
   versions are diagnostic until repeated on 9.2.1.
3. CAgent must pass all ten glibc cases on both architectures.  Preserve real
   elapsed time so the official judge can award time bonuses honestly.
4. BuildStorm must report `BUILDSTORM_TOOLCHAIN ok`,
   `BUILDSTORM_MINIBUILD ok`, and
   `BUILDSTORM_COMPILE mode=multi ok=true ... arch=<a>`; the built artifact must
   satisfy the official size check on both architectures.
5. The later on-site final also covers VisionFive 2 (RISC-V FU740) and
   LoongArch 2K1000LA physical boards.  QEMU success is not physical-hardware
   acceptance; run the official physical cases when the organizers release
   them and hardware access is available.
6. Do not skip, forge, weaken, or rewrite official tests or result markers.  Do
   not falsify clocks, `/proc/uptime`, CPU counts, or benchmark output.
7. Test groups run serially, while the official CAgent group launches its ten
   cases concurrently. The kernel must shut QEMU down after the last group or
   a clearly recorded fatal condition.
8. Every accepted change keeps the last known-good kernel reproducible and
   records fresh before/after evidence.  Performance changes require measured
   profiles and must not trade away correctness.
9. An official full run uses the platform's 3,000-second total limit. A local
   run with any other outer timeout is diagnostic and must not be labeled as
   official acceptance evidence.

## Working rules

- Preserve unrelated local and remote changes.  CSLab is a read-only historical
  fallback after the 2026-08-09 migration; never build in or overwrite its
  dirty `/home/yxzhang/oskernel2025-x` worktree.
- Use the official contest container without network access for trusted builds.
  Dependencies required by `make all` must remain source-vendored.
- Identify the execution role from the actual environment, not from a hostname
  or an SSH alias.  Check `pwd`, the operating system, and the required paths at
  the start of a long run.  The canonical synchronized project directories are
  `mypc:/home/yxzhang/projects/oskernel-final-2026`,
  `sirgroup:/data/users/yxzhang/projects/oskernel-final-2026`, and
  `cslab:/home/yxzhang/projects/oskernel-final-2026`.
- As of 2026-08-11, the canonical sirgroup directory is the sole source-edit,
  Git, build, and push authority, backed by the external gitdir
  `/data/users/yxzhang/.local/share/gitdirs/oskernel-final-2026.git`.  The old
  Mutagen Two Way Safe sessions `oskernel-final-2026--{mypc,sirgroup,cslab}`
  are retired and must not be resumed.  A replacement One Way Safe session
  `oskernel-final-2026--mac-backup` may copy source from sirgroup (alpha) to
  macOS (beta); it must never propagate Mac changes back.  macOS is only an OJ
  interface/read-only source backup and must not edit, commit, or push.  Develop
  and push checkpoint commits on `dev/*` branches; keep `main` at judged
  candidates.  Never retarget a session to a preliminary `oskernel2025-x`
  path.
- Trusted build and QEMU evidence now comes only from the canonical sirgroup
  directory, using the pinned contest container.  Keep all nonsource resources
  under `2026OSImage-Pub/.local/`: QEMU 9.2.1, official images, candidate
  kernels, logs, monitors, and container archives.  The container's config
  digest is `60e9bfa0ecdc...`; Docker 29's containerd image store reports the
  manifest digest `8d501be54f4d...` as `.Id`.  Both digests are pinned.  Do not
  resume builds or QEMU on CSLab.  For host-side non-interactive Cargo on mypc,
  source `/home/yxzhang/.cargo/env`; authoritative Cargo is inside the pinned
  container on sirgroup.
- Start fixes from a deterministic failing case.  Make the smallest shared
  kernel change that fixes the root cause, then run focused and cumulative
  dual-architecture gates.
- Do not commit, push, submit to the OJ, force-update branches, or discard an
  experiment without explicit user authorization.
- If source, tests, commands, and this guidance disagree, stop relying on the
  stale statement, record the evidence in `PLAN.md`, and update the nearest
  canonical document.

## Key paths

- `kernel/kernel/`: process, syscall, loader, scheduler, watchdog, and init.
- `kernel/filesystem/`: VFS, EXT4, ramfs, devfs, and procfs.
- `kernel/driver/`: platform and virtio drivers.
- `harness/`: QEMU launch and transcript checks.
- `review_packets/`: durable diagnostic and verification evidence.
- `docs/PROJECT_BOOK.md`: architecture and preliminary-round history; update
  or supersede it with measured final-round optimization results before final
  acceptance.

# 2026-07-18 final portal and submission audit

## Sources inspected

- Logged-in contest introduction and all document tabs:
  <https://course.educg.net/pages/contest/contest.jsp?contestID=Z7zWWwTfti0>
- Logged-in online-final problem modal (`assignID=48535`, problem 1).
- Public suite branch:
  <https://github.com/oscomp/testsuits-for-oskernel/tree/final-2026>
- Public suite releases:
  <https://github.com/oscomp/testsuits-for-oskernel/releases>

The portal was read through the user's existing authenticated Edge session.
No source URL was submitted and no platform state was changed.

## Exact online-final contract

- Window: 2026-07-17 22:25 through 2026-08-12 23:59.
- Root `make all` must produce ELF `kernel-rv` and `kernel-la`.
- The online-final filesystem is raw EXT4 without a partition table.  Final
  test scripts and executables live under `/glibc` and scripts end in
  `_testcode.sh`.
- Tests must execute serially, emit the official group markers, and the guest
  must shut QEMU down after the last group.
- Reference QEMU is 9.2.1 on both architectures.  The problem statement gives
  the same RV virtio-mmio and LA virtio-pci command shapes recorded in
  `AGENTS.md`.
- Third-party tools and libraries must be submitted as source and built with
  the kernel; precompiled libraries must not be submitted.
- The clone step filters hidden files and directories.  Build-critical hidden
  metadata must be stored under visible names and reconstructed by `Makefile`.
- The linked environment is `zhouzhouyi/os-contest:20260510`.
- The problem links `final-2026` and says its downloadable test material will
  be available by the evening of 2026-07-19.

At 2026-07-18 11:00 CST the public branch was still
`00d462408e5693a6a842d2dd769ec62300871bb5`.  Its referenced CAgent and
BuildStorm scripts/judge and both disk images were absent; raw and expected
release URLs returned 404, and there was no 2026 release.  This is an upstream
publication gap before the stated deadline, not a local checkout failure.

## Wider final-round contract

- The 2026-08-12 checkpoint requires source, design document, progress slides,
  and a demo video.  The introduction says judges do not directly score that
  checkpoint and the team may continue improving afterward.
- On-site contest and defence are tentatively 2026-08-19--20; awards are
  scheduled for 2026-08-21.
- Final score: preliminary score 20%; final stage 80%.  Within the final stage,
  preliminary plus online-final QEMU cases are 15%, on-site cases are 40%, the
  on-site design document plus at least four final-stage commits are 5%, and
  defence materials are 20%.
- The on-site 40% is split equally across RISC-V QEMU, LoongArch QEMU,
  RISC-V physical hardware, and LoongArch physical hardware.
- The hardware page names VisionFive 2 and a LoongArch 2K1000LA board.  It also
  describes VisionFive 2 as FU740, which conflicts with the actual JH7110
  VisionFive 2 platform; the organizer must clarify the target before a board
  port can be accepted.
- Final-stage history must contain at least four detailed, real commits.  A
  3--7 day interval is recommended.  The repository must be public by the
  stage deadline and submitted via a bare HTTPS GitLab URL.
- Copied/based-on code needs in-source attribution plus a design/PPT summary.
  Source must use an allowed open-source license; documents, slides, and video
  use CC BY-SA 4.0.
- AI use is allowed, but the tool/model, use cases, results, and interaction
  records must be disclosed in commits, development/design documents, and the
  defence slides.

## Repository findings and completed fixes

The first hidden-filtered, network-disabled build failed because `.cargo`
configuration was removed.  After restoring the configs it failed again
because 93 vendored `.cargo-checksum.json` files were removed, and then because
four manifests still named 14 filtered hidden development files.

The repository now keeps visible Cargo configuration and normalized checksum
backups.  `make all` reconstructs the hidden metadata before Cargo runs.  A
fresh export containing no hidden path then built both ELF kernels offline in
the official image:

- export: `/home/yxzhang/oskernel-final-filtered-source.5keJyH`
- RISC-V ELF entry: `0x80200000`
- LoongArch ELF entry: `0x9000000080000000`

Three tracked `liblwext4-*.a` files and unused `ext_images.7z` were removed.
With no precompiled archive present, the same clean build generated the RV and
LA lwext4 archives from the vendored C source and then linked both kernels.

A root `Dockerfile` based on the pinned contest image was also added.  A fresh
hidden-filtered context built successfully with networking disabled as image
`oskernel-final-filtered-check:20260718` (local image id
`sha256:e56140872932b70174517b14677804ada1b28be44ed562bb5f350000668508fb`).

## Open non-code blockers

1. The exact final scripts, judge, and disk images have not been published yet;
   recheck at and after the stated 2026-07-19 evening deadline.
2. The later same-day source-verified QEMU 9.2.1 RV/LA runner closes the
   acquisition gap; official-suite parity is still blocked on the assets in
   item 1.  See the two QEMU 9.2.1 review packets.
3. Physical-board target details, hardware access, firmware, boot protocol,
   official cases, and shutdown protocol are missing.  The present kernel has
   no accepted physical-board evidence.
4. `NOTICE.md` records that the imported ByteOS commit has no upstream license.
   The repository therefore cannot prove permission to redistribute/modify the
   whole baseline.  The team must supply ownership/authorization evidence,
   obtain a license from the author, or replace the baseline.  The static GPLv2
   lwext4 combination also needs a deliberate whole-work licensing decision.
5. No final-stage commit exists yet because commit/push/publication require the
   user's authorization.  Slides/video and the final-round project-book update
   are also still pending.

## Later same-day official-branch intake

The public `final-2026` head advanced after the first audit:

```text
commit  5c4bf0fa4015e875c30150adc1bc9e21f8721f75
tree    4a933c4f52f980eddebb64f787546e792e648459
clone   /home/yxzhang/testsuits-final-2026-20260718-5c4bf0
```

The intervening commits are `e083e10` (`final kernel should pass the pre
tests`) and `5c4bf0f` (`adjust cagent script name`).  Relative to the prior
audited `00d4624`, only README text changed.  The tree contains top-level
`Makefile`, `Makefile.sub`, `README.md`, `busybox/`, and `config/`; it contains
no `scripts/`, `judge/`, CAgent/BuildStorm file, or disk image.  The public
releases page lists 2025 on-site/preliminary releases only, and no new final
tag exists.  Therefore this update makes preliminary compatibility an explicit
final requirement but does not close the final-asset publication blocker.

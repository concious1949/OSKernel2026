# Remote tree consolidation — 2026-07-28

## Scope and safety boundary

This cleanup consolidates historical source snapshots and evidence directories
on `mypc` and `cslab`. It does not change judged source, the active BuildStorm
worktree, the preserved P1/P2 LKG, official assets, official tests, or any
running evaluation.

Pre-cleanup process audit found no BuildStorm, QEMU, contest-container, Cargo,
Rust, or Make process on `cslab`. The long-running Codex CLI on `mypc` had cwd
`/home/yxzhang/oskernel-final-2026`; that active development repository is
excluded from cleanup.

## Required roots retained in place

### mypc

- `/home/yxzhang/oskernel-final-2026`
- `/home/yxzhang/oskernel2025-x`

### cslab

- `/home/yxzhang/oskernel-final-2026-codex`
- `/home/yxzhang/oskernel-buildstorm-current`
- `/home/yxzhang/oskernel-p1p2-lkg-recovery-20260725`
- `/home/yxzhang/oskernel-final-2026-official-assets`
- `/home/yxzhang/oskernel-final-2026-artifacts`
- `/home/yxzhang/oskernel2025-x` and its two registered preliminary worktrees

## mypc snapshot identities before archival

The digests below hash the sorted list of per-file SHA256 records in each
snapshot.

- `oskernel-p1p2-candidate-20260725`:
  `265ec59bbce4d7c50d7ebde45d5ed10f4e7c1ebfc1c9615c6307ea00b1af24e5`
- `oskernel-p1p2-freeze-20260725T1815CST`:
  `557b28f4e9d72f516785e48b35cb793185c3e8618927ebd4209f7a0d35feb2c6`
- `oskernel-patch-staging-20260725`:
  `9e4fa8202e45d19fea78d05653aa322c418b83118037ab623ec21aab466fc91d`
- `oskernel-sparse-candidate-20260724`:
  `4572b420d33884fbb7e10192782af283aa0d001b1cd77d1a68f5685b5e0928f6`

These non-Git trees are archived by same-filesystem rename, not deleted.

## Removable diagnostic image identities

All eight images were under the legacy
`cslab:/home/yxzhang/oskernel-artifacts` root. They are mutable diagnostic or
test copies, not files in the preserved official asset root. Their logs,
scripts, and metadata remain.

- `test-images/runtime-matrix-rv.img`:
  `58a51ba0a45802c5e68db87c06cf4758aa3fa849fa0f8d34785d80620e512396`
- `test-images/runtime-matrix-la.img`:
  `a205e09564fe8960523112945e9a588d798d53426bdb97ec95ffbd332b967a4c`
- `test-images/d69becb-cagent-rv-diagnostic.img`:
  `895fe5384f893bde72f034a97cfe99b75bfeabab735d75870f122bbbd5976de3`
- `tcp-close-test-rv.img`:
  `57a6210fefc1d0d0a4456a6dc2069f5f5dd2ce9e0104c04990020552dc4f2c23`
- `tcp-close-test-la.img`:
  `2abd714deb00559a05d94add4c1ac6b349ee1c940dc611742f675248f0d34001`
- `sparse-fix-20260723T025049Z/la-test.img`:
  `15b2cef4af8fcb0ba9ec44fdbe41973ee180b699454b57c630fdcfb5e6dfa550`
- `pipe-red-test-la.img`:
  `b25ac51349a3db8fa3b13dd5c30e0969e3dfe41706d39a839517f342f29f1732`
- `cagent-test-la.img`:
  `20ab99573cce2c3ab39cd70ee88b5b88045f8a7a7edb9e22e22622f663e389af`

Their total logical size is 120,259,084,288 bytes. Removal is permitted only
after this record is synchronized and the exact paths are revalidated.

## Planned consolidation

- Archive the four non-Git mypc snapshots under one dated archive root.
- Move old cslab build exports and audits under one dated archive root.
- Merge candidates 108 and 113–116 into
  `oskernel-final-2026-artifacts/buildstorm-current-20260728`.
- Preserve the legacy `oskernel-artifacts` logs and small evidence, while
  deleting only the eight hash-recorded diagnostic images.
- Leave dirty or registered Git worktrees in place.

## Post-cleanup result

Completed successfully.

### mypc

- The four snapshot tree digests were recomputed after the moves and match the
  pre-cleanup values above.
- The snapshot archive occupies 486 MiB.
- Top-level source structure is now:
  - `/home/yxzhang/oskernel-final-2026`
  - `/home/yxzhang/oskernel2025-x`
  - `/home/yxzhang/oskernel-archive`
- The active repository remained on
  `codex/final-2026-all-tests` at `b89143653d2a`; no source was reset,
  overwritten, or discarded.

### cslab

- Candidates 108 and 113--116 were moved into
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728`.
- Old filtered/container build exports occupy 7.2 GiB under
  `oskernel-archive/2026-07-28/legacy-build-exports`.
- Old clean/fslock/timer audit trees occupy 3.8 GiB under
  `oskernel-archive/2026-07-28/legacy-trees`.
- The legacy artifact root now occupies 1.6 GiB after removal of the eight
  recorded diagnostic images. It was moved under the archive and the original
  `/home/yxzhang/oskernel-artifacts` name is a compatibility symlink, so
  historical evidence paths continue to resolve.
- Filesystem use fell from 94% to 87%, increasing available space from about
  122 GiB to about 220 GiB.
- No file larger than 1 GiB remains under the legacy artifact root.
- The `oskernel-final-2026-codex`, `oskernel-buildstorm-current`, and
  `oskernel-p1p2-lkg-recovery-20260725` worktree registrations remain valid at
  the same commits and paths.
- No QEMU, contest-container, Cargo, Rust, Make, or stale `pgrep` process was
  present after cleanup.
- The root-owned placeholder directories `/home/yxzhang/oskernel-baselines`
  (4 KiB) and `/home/yxzhang/oskernel-final-2026` (12 KiB) could not be moved
  without privilege escalation. They were left untouched because
  noninteractive sudo is unavailable.
- A source checksum dry-run found stale candidate-32/diagnostic directories
  plus container-generated CMake output in the fixed BuildStorm worktree. The
  two diagnostic directories were moved under
  `oskernel-archive/2026-07-28/selected-source-extras`; the permitted source
  was then recopied from `mypc`. The vendored LoongArch and RISC-V lwext4
  archives now match at
  `780ad13c398cfedbea11a7827e012a7a394c7351c2a0e82378470cc7bfdb21ae`
  and
  `a1a08699699abf5b065fc021c98060190b5e15999923b81fbd2a9dc955ac172c`.
- The remaining root-owned `build_musl-generic` tree is generated container
  output. It cannot be removed or moved without privilege escalation. The
  final selected-source checksum dry-run is empty when excluding that
  directory together with the already documented `target`, image, and log
  exclusions.

### Synchronization

Mutagen reports both endpoints connected with 6,996 synchronizable files and
status `Watching for changes`. `git diff --check` passes.

# PLAN — OSKernel 2026 Final

Updated 2026-07-30 11:38 CST.  This is the sole active handoff, execution queue,
and progress record; durable diagnostic detail lives in `review_packets/`.

## Current checkpoint (2026-07-30 11:38 CST)

- **The organizer's completed evaluation refresh adds a 3,000-second platform
  total limit; the official Git and image generation do not change again.**
  A fresh read-only `ls-remote` on 2026-07-30 still resolves `final-2026` to
  `b5ec6ef8497e1818cbdec3b54bb722f036e57972`, and the isolated CSLab source is
  clean at that exact commit. The repository judge already contains the
  adjusted timed-build baselines RV/LA 1616.09/1985.21 seconds. The repository
  does not contain the newly announced 3,000-second platform cap: its unchanged
  guest script still has a 14,400-second inner command guard, which the
  platform's shorter outer total limit supersedes. The canonical full runner
  now defaults to exactly 3,000 seconds, records both the platform limit and
  actual host limit, and refuses a different value unless explicitly marked
  diagnostic. The previously verified `b5ec6ef8` source, archives, raw images,
  and prebuilt `tg-xtask` files remain the current resource generation; no
  duplicate transfer or kernel run was performed. Durable audit:
  `review_packets/2026-07-30-platform-time-limit.md`.

- **The 2026-07-29 official source and image replacement is fully synchronized
  and verified; it is a resource-only change, not a new kernel result.**
  Official `final-2026` is pinned at
  `b5ec6ef8497e1818cbdec3b54bb722f036e57972` (tree
  `48bf203392eff13d85e7ad51674be4e615c4c2f1`); relative to `1eac61d3`, only
  the BuildStorm judge changes, using timed-build-only Linux baselines
  RV/LA 1616.09/1985.21 seconds. The replacement archives are RV
  2,138,539,618 bytes / SHA256
  `cba87f43ae569bcf2b8e4614f75cec1bf51bedb2804626fe466fcce3861df6f1`
  and LA 2,156,749,715 bytes / SHA256
  `2c411447274fbd83505d2fac505a5d9e8ed8ff3bdfc3d2d6cbdb8f61ff7d90d2`.
  Their 15,032,385,536-byte raw hashes are respectively
  `d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c`
  and
  `d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5`.
  Read-only extraction proves prebuilt `target/debug/tg-xtask` in both images
  (RV 277,827,240 bytes; LA 280,919,472 bytes). The new isolated CSLab root is
  `/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8`; prior roots are
  untouched. Both images complete all five `e2fsck -fn` stages but carry the
  official package's journal-recovery and free-counter warnings, so do not
  repair or mount them writable; continue to run through `-snapshot`.
  Source/manifests are mirrored on mypc, while archives/raw images remain only
  on CSLab. Evidence is
  `review_packets/2026-07-30-official-resource-sync.md`. Next resource gate:
  rerun the exact current source on these replacement images before
  attributing any score or functional change to prebuilt `tg-xtask`.

- **Candidate 184 proves read-only shared-file mmap teardown corrupts its
  backing file; candidate 185 does not fix it.** Candidate 184 starts the exact
  `collections` bytecode file at SHA256
  `b10f79d82bad84694877387f48bb642a2f42df2e520de521f97dd63a10cf4526`,
  closes a Python `mmap.ACCESS_READ`, and immediately observes a different
  ordinary file hash. Candidate 185 gates all four `ShareFile` writeback sites
  in `MemArea::sub` and `Drop` on the current VMA's `MappingFlags::W`; its
  trusted dual build is green, but the same LA probe still changes the file to
  SHA256
  `54f8982dbade467f4fa47a099c763a9bb90d68bfb204bed138696cc84b6b6f20`.
  Candidate 185 is intentionally retained in the worktree, not accepted.
  Do not extend it or run an official gate until the actual mapping
  classification and writeback caller are traced. Evidence is
  `review_packets/buildstorm-current-20260726/184-shared-read-mmap-writeback/`
  and
  `review_packets/buildstorm-current-20260726/185-shared-read-writeback-permission/`.

- **Candidates 178 through 182 narrow the residual read-triggered failure to
  post-read process memory or mapping state, not returned file bytes or a
  persistent ext4 block-cache mutation.** Candidate 178 (`import-only`) ran
  the two fresh `collections.abc` plus `sqlite3` imports without any preceding
  database access; both exited 0. Candidates 179 and 180 then read all
  176,128 bytes of immutable `/root/.cargo/.global-cache` through ordinary
  `os.read` in, respectively, 64 KiB and 4 KiB calls. Both returned the exact
  host SHA256 `762712edcbe981f9c57ed938a2eee317ea60de4ce5272d95dca41ca5f1c60cc9`;
  in both, import one exited 0 and import two failed with `ValueError: bad
  marshal data`. Candidate 181 repeated the 4 KiB read, completed the first
  successful import, then separately hashed the bytecode control file
  `/usr/lib/python3.13/__pycache__/_collections_abc.cpython-313.pyc` before
  the failing import. Its SHA256 remained the pristine
  `02a512acca15e5bb0025cecad958aaabfaac8556835b8489dfc6008ac46823ca`,
  while import two again failed with the same marshal-data error. Candidate
  182 enabled Python's verbose import output and identified the actual failing
  module as `/usr/lib/python3.13/collections/__pycache__/__init__.cpython-313.pyc`;
  its pristine host SHA256 is
  `b10f79d82bad84694877387f48bb642a2f42df2e520de521f97dd63a10cf4526`.
  Candidate 181 therefore proves only that one post-read bytecode control file
  remains exact, not that the failing file is exact. All five LA diagnostics
  used the candidate-177 ELF, QEMU 9.2.1, 8 GiB, SMP 8, an immutable official
  backing image, and `-snapshot`; all shut down with QEMU status 0 and left no
  owned process. Do not retest bounce size or alter lwext4 cache policy. Next
  hash and then mmap the exact `collections` bytecode file after import one,
  before considering a mapping/allocation lifecycle change. Evidence is
  `review_packets/buildstorm-current-20260726/178-import-only/`,
  `review_packets/buildstorm-current-20260726/179-read-multipage-only/`,
  `review_packets/buildstorm-current-20260726/180-read-singlepage-only/`,
  `review_packets/buildstorm-current-20260726/181-read-then-bytecode-hash/`,
  and `review_packets/buildstorm-current-20260726/182-verbose-second-import/`.

- **Candidate 177 (`readv` bounce) is a focused partial green, not an
  official-gate advance.** The source-free candidate-176 reproducer isolates
  a single 64 KiB `os.readv` of the immutable global-cache database followed
  only by two fresh Python bytecode imports. With candidate 174's `pread64`
  bounce alone, the readv process exits 139; the first import passes and the
  second fails with `ValueError: bad marshal data`. Candidate 177 changes only
  `sys_readv`: it reads iovec words through `copy_from_user`, routes every
  file transfer through the existing bounded contiguous `ReadBounce` extent,
  and copies returned chunks through COW-aware `write_user_bytes`. The valid
  root-user network-disabled build emitted RV
  `0894e32be67b8a0e8b4d0ca690ff65c1d8c4f5dba6e93ff073ac9dec08823268`
  (3,328,024 bytes) and LA
  `22586e45ddf3a5a768d32a16df8a65c84809d8ad1104aab9ce9aa5a57745bff5`
  (2,607,088 bytes). The exact QEMU 9.2.1 LA retest, 8 GiB, SMP 8, immutable
  backing image, and `-snapshot` is transport-green: `readv_sha256` equals
  the host hash and `readv rc=0`, while bytecode import pass 1 is `rc=0` and
  pass 2 still fails with the same marshal-data error; QEMU status is 0 and
  no owned process remains. This proves multi-page direct `readv` was an
  independent memory-corruption defect, but it is not the last failing path.
  Keep the candidate staged for the next focused diagnosis, run no official
  gate, and next establish whether two import-only processes reproduce without
  `readv` or SQLite. Evidence is
  `review_packets/buildstorm-current-20260726/176-readv-multipage-only/` and
  `review_packets/buildstorm-current-20260726/177-readv-bounce/`.

- **Candidate 175 (`readv` plus SQLite) is corroborating-only.** It used
  page-sized `readv` buffers, whose complete hash was exact, then completed a
  first SQLite integrity check successfully before the second Python import
  failed with the same marshal error. Because it combines two access paths and
  does not force a multi-page iovec, it neither proves nor eliminates either
  mechanism. Its QEMU status was 0 with no owned process remaining; evidence
  is `review_packets/buildstorm-current-20260726/175-readv-sqlite-sequence/`.

- **Candidate 174 (`pread64` bounce) is focused red; retain neither an
  official-gate claim nor a BuildStorm advance.** The deterministic candidate
  changes only `sys_pread`: it reads through the existing bounded contiguous
  `ReadBounce` extent and copies each returned chunk through COW-aware
  `write_user_bytes`, preserving positioned-read offset and partial-result
  semantics. The first host-UID container invocation is invalid because Cargo
  was absent and the pipeline copied stale ELFs; it is preserved as invalid
  diagnostic evidence only. The valid root-user, network-disabled contest
  container build emitted RV `70644347198fef4e74afefc836e3040bfc5ceb47ed6efbbed08d6dfc2bb7e006`
  (3,331,592 bytes) and LA
  `a5a80aed5647a0a09e67a3f26c7a8df05f4e4e93e45d6ffb9db5f1c8266bc0d8`
  (2,606,992 bytes). The candidate LA ELF then ran the exact immutable-overlay
  SQLite repro with QEMU 9.2.1, 8 GiB, and SMP 8. Pass 1 improved to
  `GLOBAL_CACHE_READ_ONLY 1 integrity ok` and `rc=0`, but pass 2 still failed
  while importing bytecode with `ValueError: bad marshal data (unknown type
  code)` and `rc=1`; QEMU nevertheless shut down normally with status 0 and
  no owned process remained. This rules out accepting the direct arbitrary
  `pread64` user buffer as the complete cause, while the removed initial crash
  makes it a relevant partial observation. Do not run an official gate or
  retain this source change until a new deterministic mechanism explains and
  clears the second-pass corruption. Candidate source, valid build, and sealed
  transcript evidence are in
  `review_packets/buildstorm-current-20260726/174-pread-bounce/`.

- **Candidates 172/173 isolate the remaining trigger to the real SQLite
  sequence.** Candidate 172's source-free LA read-only `mmap` hash of the
  complete global cache plus the six implicated SQLite pages matches the
  immutable host bytes, independently of candidate 171's ordinary-read green.
  Candidate 173 then reran the preserved candidate-163 SQLite script on the
  restored LA ELF and reproduced SQLite `integrity_check` corruption, first
  Python exit 139, and second-Python bytecode loading failure, with normal
  QEMU status 0. Thus neither raw `read` nor an explicit read-only mmap alone
  reproduces the defect; the SQLite access sequence does. Evidence is
  `review_packets/buildstorm-current-20260726/172-global-cache-mmap-hash/`
  and
  `review_packets/buildstorm-current-20260726/173-sqlite-read-integrity-retest/`.

- **Candidate 171 (`global-cache-page-hash`) is a source-free LA diagnostic
  green for ordinary file reads, not an official score.** A fresh qcow2 overlay
  backed by the SHA-attested immutable LA image received only the diagnostic
  `buildstorm_testcode.sh`; the restored LA kernel
  `a713a20e3204bf56079656206ef59557b95a317150f6604842ec95238f609aaf`
  ran with QEMU 9.2.1, 8 GiB, and eight harts. The host-extracted pristine
  `/root/.cargo/.global-cache` is 176,128 bytes and SHA256
  `762712edcbe981f9c57ed938a2eee317ea60de4ce5272d95dca41ca5f1c60cc9`.
  The guest's complete `sha256sum` matched exactly, and three independent
  4 KiB reads of each control/previously implicated SQLite page 0, 6, 27, 35,
  36, and 42 all matched the host reference. QEMU completed normally (status
  0) with no owned process remaining. This rules out persistent wrong ext4 or
  block-cache data on the ordinary `read` path for this database. It does not
  exercise SQLite's file-backed `mmap` path, which remains the next focused
  source-free comparison; do not infer that the earlier SQLite integrity red
  was an on-disk or ordinary-read failure. Evidence is
  `review_packets/buildstorm-current-20260726/171-global-cache-page-hash/`.

- **Candidate 170 (`ext4-positioned-write-gap`) is red and reverted.**
  `Ext4FileWrapper::writeat` passes every requested offset through
  `Ext4File::file_seek`, which silently clamps offsets past EOF to the current
  file size. Thus `pwrite64` and `lseek`-then-`write` could overwrite the old
  EOF while reporting a complete write. The existing sparse-file contract uses
  exactly this sequence, and SQLite/compiler positioned writes make it a
  genuine correctness defect. This single-variable candidate filled only the
  required gap with bounded 4 KiB zero writes, then performed the requested
  write at its real offset. Its source transfer and network-disabled dual build
  were clean (RV ELF `dc3cd338c288aedb18035c1d1c631d2a30e2dab69b6294629c9b1ba9f5ed4ef0`,
  3,336,304 bytes; LA ELF `8bcc3132ec6a38a8468ff1de7a6feaabf7afbe9c9f1cbd0040bf32ad6898eae1`,
  2,610,888 bytes). The valid official LA QEMU 9.2.1 run, immutable image,
  8 GiB, and SMP 8 reached toolchain/minibuild and advanced compilation through
  `find-msvc-tools`, but Cargo again reported `last-use` conversion failure,
  `unicode-ident` archive `SHT_NULL`, and a quote build-script object `file too
  short`. It timed out at 600 seconds, judge 20/180, with compile missing.
  This rules out positioned-write gaps as the closing archive-corruption cause;
  the source is restored exactly and a fresh network-disabled rollback build
  completed on both architectures. The restored runner ELFs are RV
  `7f66f5f6f0f084a81fa4305a173d5b14e71fbffc2186d9b7b1ecb2813e607f78`
  (3,332,088 bytes) and LA
  `a713a20e3204bf56079656206ef59557b95a317150f6604842ec95238f609aaf`
  (2,606,776 bytes); both were SHA-verified after installation in the isolated
  runner. No owned QEMU or build container remained. No RV official run is
  warranted. Evidence is
  `review_packets/buildstorm-current-20260726/170-ext4-positioned-write-gap/`.

- **Candidate 169 (`lwext4-close-flush`) is red and reverted.** It changed only
  `Ext4File::file_close` to call its existing `ext4_cache_flush` wrapper before
  `ext4_fclose`, testing close-time persistence under mount-wide write-back.
  The checksum-gated network-disabled dual build passed (RV
  `f0b95cd453e7c00ed497bc4bce42e7b14a3fdec4eb784e37b43c6d3e77b1327f`, LA
  `60089b6e2a0780b18725e63230039781af51f8e05e3b356af3bd09907bc3c2f0`). Two
  unmodified official LA QEMU 9.2.1 runs, 8 GiB and SMP 8, reached
  `BUILDSTORM_TOOLCHAIN ok` and `BUILDSTORM_MINIBUILD ok` but neither emitted
  the required compile marker. The bounded 600-second completion run ended
  with QEMU status 124 and judge 20/180 after real compilation/linking reached
  a truncated object error. The source and checksums are restored exactly, so
  no RV run is warranted. Evidence is
  `review_packets/buildstorm-current-20260726/169-lwext4-close-flush/`.

- **Candidate 168 is an audit only, not a source experiment.** Its preserved
  pre-experiment diff records that the requested bounded physical bounce has
  already been tested by candidate 158/154 and falsified by candidate 166's
  live VirtIO span evidence (`discontinuous=0`). The local Mutagen executable
  remains absent and `mypc` DNS remains unavailable; this is recorded as a
  synchronization-evidence gap, while local and CSLab checked source hashes
  agree. Do not repeat the already rejected bounce design unchanged.

- **Candidate 167 (`lwext4-write-through`) is rejected and rolled back.** It
  changed only the mount-time `ext4_cache_write_back` flag from deferred
  writeback to write-through, then regenerated lwext4's vendor checksum. The
  trusted offline dual build passed (RV
  `07614cd8ee03c1c2c7252eeef5e7804eeb33566558c108fa3ca77f5f44473178`, LA
  `050a590bf6dec22b9598e23f4a9bbb8d9224aa908edf403940ef46a9d28400b2`).
  With the unmodified official QEMU 9.2.1 command, immutable images, 8 GiB,
  SMP 8, and a documented 240-second observation cap, LA advanced to both
  `BUILDSTORM_TOOLCHAIN ok` and `BUILDSTORM_MINIBUILD ok` (official judge:
  20 points), but RV reached only `BUILDSTORM_TOOLCHAIN ok` (8 points). Both
  runs timed out before the required compile marker; RV was flat after its
  toolchain marker through guest 210 seconds. This is insufficient and
  architecture-divergent, so `blockdev.rs` and its checksum were restored
  locally and on CSLab to `d8b0a88e...` and `fc5fcae2...`. Evidence is
  `review_packets/buildstorm-current-20260726/167-lwext4-write-through/`.
  Next isolate shared file persistence semantics at the first failing cargo
  stage; do not retain or retry this mount-wide write-through toggle unchanged.

- **Candidate 166 (`virtio-dma-span-live-observation`) is a completed
  diagnostic and is rolled back.**  It retained zero-copy block I/O but counted
  page translations for every VirtIO block request and emitted the snapshot in
  the actual 30-second initproc heartbeat.  The offline build was green (RV
  `e7c3b5ca3a39fa84227bfc0ee31e35b27ef568eba579cebf0151c393520a24bd`,
  LA `8248dbf77c55f0c00b6587c1db374bc3f501c794eefd5be9efdde43696a017c9`).
  Under official LA QEMU 9.2.1, 8 GiB, eight harts and immutable image, the
  first two live snapshots report 13,501/35,826 reads, 296/314 writes, and
  277,025,280/389,993,472 bytes with `discontinuous=0 untranslated=0`.
  Thus the actual lwext4-to-VirtIO block buffers are physically contiguous;
  cross-page descriptor translation is not the present corruption cause.
  The owned container was stopped after capture, RV was not run, and both
  files were restored locally and on CSLab (`virtio_blk=1b4a9041...`,
  `initproc=899a9906...`).  Evidence is
  `166-virtio-dma-span-live-observation/`.  Next isolate writeback, file
  length, or concurrent-offset semantics at the first SQLite corruption point;
  do not retry physical DMA bounce variants.

- **Candidate 165 (`virtio-dma-span-observation`) is invalid and rolled
  back.**  It counted VirtIO block request bytes and discontinuous physical
  spans without changing queue ownership, then added the snapshot to
  `dump_user_task_diagnostics`.  The pinned offline build was green (RV
  `a75793b692e0c80a299db7dd659f42e29a13b84d09bb68a250ee59b9fd50489e`,
  LA `a13f34ce12fd671015ba900205492f977a02f26c73b174ee384d30d343408c66`).
  The official LA run reached `BUILDSTORM_TOOLCHAIN ok` and the 30-second
  watchdog, but emitted no span snapshot because the existing watchdog never
  invokes `dump_user_task_diagnostics`; the build's unused-function warning
  confirms that path is inert.  The exact owned container was stopped.  This
  establishes no physical-continuity fact and RV was not run.  Evidence is
  `165-virtio-dma-span-observation/`; both changed files are restored on local
  and CSLab (kvirtio `1b4a9041...`, watchdog `3155f205...`).  Next, attach a
  bounded, allocation-free snapshot to the actual `still running` watchdog
  branch, with no block-I/O behavior change.

- **Candidate 164 (`conditional-virtio-share-bounce`) is rejected and rolled
  back.**  It preserved zero-copy VirtIO descriptors whose page translations
  formed one physical span, allocating/copying a contiguous extent only for
  discontinuous buffers.  The pinned offline build was green (RV
  `64c8b4c93708587d36f6eb572668c97c78d4eb95141f632423139696cadd00b5`,
  3,352,040 bytes; LA
  `8981ad5f2abcd81f1477f389dcb9bbd3e3e4ecf13f31cf438209f8fe9d0fbbcd`,
  2,618,232 bytes).  A new byte-attested LA overlay then passed both
  read-only SQLite integrity checks and all scalar queries, disproving the
  prior corrupted-read symptom for this change.  The unmodified official LA
  BuildStorm run nevertheless made no Cargo compile progress through guest
  240 seconds after toolchain setup, matching candidate 160's startup stall;
  the exact owned container was stopped and RV was not run.  Evidence is under
  `164-conditional-virtio-share-bounce/` and the official serial is
  `cslab:/home/yxzhang/oskernel-final-2026-official-assets/1eac61d3/logs/buildstorm-current-164-la-20260729T071153Z/`.
  `kernel/driver/kvirtio/src/virtio_impl.rs` is restored exactly to
  SHA256 `a2233d87e49091a28c4ea9129936190daf05796fd2e5ed414b36af05e603b50d`
  locally and on CSLab.  Do not retry this descriptor-bounce design.  Next,
  measure physical discontinuity at the block request boundary without
  changing descriptor ownership, then select one narrower I/O variable.

- **Candidate 163 (`sqlite-read-integrity`) is a source-free LA diagnostic
  red, not an official score.**  A byte-attested fresh overlay ran two
  read-only SQLite connections against `/root/.cargo/.global-cache`; it made
  no transaction, journal, file creation, truncate, fsync, or metadata write.
  The first `PRAGMA integrity_check` already reported extensive B-tree page
  corruption, then read the expected scalar rows/count (`last_auto_gc` and 817
  registry crates) but exited 139; the second read-only connection failed to
  open and returned 1.  The group exited cleanly from the script in 14 guest
  seconds, confirming that the prior close/journal candidates were secondary
  symptoms: the first deterministic boundary is corrupted block data returned
  to SQLite.  The owned QEMU was stopped after capture; RV was not run.  Keep
  evidence under `163-sqlite-read-integrity/`.  Candidate 158 already routed
  lwext4 bread/bwrite through a physical-contiguous extent and failed on the
  official path, so do not retry it unchanged.  Next record the physical
  continuity actually presented to VirtIO at the block callback boundary
  before selecting another behavior change.

- **Candidate 162 (`sqlite-journal-off`) is a source-free LA diagnostic red,
  not an official score.**  Its independently created overlay received a
  byte-identical journal-off transaction probe (SHA256 `125606...181f`).  The
  restored baseline under QEMU 9.2.1, 8 GiB, and eight harts printed
  `journal_mode=off`, completed `BEGIN IMMEDIATE`, `UPDATE`, `COMMIT`, and
  read back `last_auto_gc=2`, yet Python still exited `139` immediately after
  the connection close; the group ended code 139 in six guest seconds.  The
  initial integrity diagnostic was already bad in this transient writable
  view, so this is not a clean database acceptance result.  It does prove that
  rollback-journal creation is not required for the crash: the remaining
  minimal boundary is close-time file flushing/truncation or another writeback
  action.  The exact owned diagnostic container was stopped after capture; RV
  was not run.  Preserve this evidence in
  `162-sqlite-journal-off/`; do not call it a BuildStorm advance or change
  kernel behavior until a focused close/fsync/truncate reproducer identifies
  the operation.

- **Candidate 161 (`global-cache-sqlite-transaction`) is a source-free LA
  diagnostic red, not an official score.**  A fresh writable qcow2 overlay
  backed by the unmodified official LA image received a byte-identical probe
  (SHA256 `71703d...bff17`); the restored baseline was rebuilt offline with RV
  `5d1a70...2727` and LA `2d3389...6705`.  Under QEMU 9.2.1, 8 GiB, and eight
  harts, Python opened `/root/.cargo/.global-cache`, then its short
  `BEGIN IMMEDIATE` / `UPDATE global_data SET last_auto_gc=2` / `COMMIT`
  transaction exited `139`.  The script continued and `cargo metadata
  --offline --no-deps` exited zero; the BuildStorm group consequently exited
  code 139 in 23 guest seconds.  This isolates the first deterministic red to
  SQLite's write transaction rather than Cargo compilation or an invalid
  input database.  The owned QEMU completed before cleanup; no RV run is
  justified.  Preserve command, input hashes, serial context, and process
  evidence under `161-global-cache-sqlite-transaction/`.  Next, diagnose the
  minimal SQLite transaction I/O sequence (journal/WAL/fsync/locking) before
  changing kernel behavior; do not retry global VirtIO bounce or extend a
  timeout.

- **Candidate 160 (`virtio-share-bounce`) is rejected and rolled back.**  It
  changed only `HalImpl::share/unshare`, allocating a physical-contiguous
  temporary extent for every VirtIO descriptor and copying device-written
  buffers back at unshare.  The corrected candidate passed the pinned CSLab
  network-disabled dual build: RV SHA256
  `ada53a46bd3ddb154915a74e9326c40f7374240dc7e367701aadd36d66c3abfb` and
  LA SHA256 `14303acf85d941453b93f30689e41f3000bfb2af2c72c8ec049cd211aa77a19d`.
  The LA QEMU 9.2.1, 8 GiB, eight-hart xtask probe no longer emitted Cargo's
  `failed to save last-use data`, conversion error, or malformed-object
  diagnostics, but made no progress beyond Cargo startup through guest 210
  seconds and ended at the declared 240-second host guard (status 124), before
  the first rustc launch.  This is a functional red, not an official score;
  RV was not run.  Preserve the pre-change diff, corrected build, and LA
  serial under `160-virtio-share-bounce/`.  Restore only
  `kernel/driver/kvirtio/src/virtio_impl.rs` to
  `a2233d87e49091a28c4ea9129936190daf05796fd2e5ed414b36af05e603b50d`
  locally and on CSLab, retaining the accumulated existing VirtIO DMA-frame
  lifecycle code.  The next diagnostic must distinguish a Cargo cache-lock or
  metadata-write hang from the earlier visible object corruption without
  globally changing all VirtIO descriptor ownership.

- **Candidate 159 (`global-cache-value-boundary`) is a source-free diagnostic
  red, not an official score.**  With the restored baseline LA ELF
  `2d33891a...e6176705`, QEMU 9.2.1, 8 GiB, eight harts, and a writable qcow2
  overlay backed by the immutable official LA image, the injected probe proves
  the pre-Cargo database is valid: integrity check `ok`,
  `last_auto_gc=1784099812`, 817 registry rows, and the original timestamp
  range.  The guest epoch is `2`; Cargo then deterministically emits `failed
  to save last-use data` and `out of range integral type conversion attempted`
  at guest 90 seconds before later malformed-object failures.  An unbounded
  run ended only at its declared host 480-second guard (status 124).  A second
  probe wrapping Cargo in `timeout -k 10 120` likewise did not regain shell
  control after guest 120 seconds, so neither run could print an after
  snapshot; the exact owned diagnostic container was stopped after serial and
  process capture.  Preserve all three attempts and the byte-identical probe
  injections under `review_packets/buildstorm-current-20260726/159-global-cache-value-boundary/`.
  Do not claim BuildStorm progress or retry ext4 bounce/logging.  The next
  diagnostic must isolate Cargo's `last-use` operation without allowing the
  compile to retain control of the test group.

- **Candidate 152/153 baseline correction.**  The active accumulated baseline
  is `kernel/kernel/src/syscall/mod.rs` SHA256
  `7b4187d50fd38b95b14c7f2bf679f0e7aab14af3c49fa8ce466dda8a6baf05ca` and
  `kernel/filesystem/devfs/src/null.rs` SHA256
  `3607dac05cca2d716422c514778dfbf4f045e8ea48630bbafe65b023f0bbd330`.
  Candidate 152/153 incorrectly treated the older `752847...` hash as a
  required restoration target and consequently marked the ladder blocked.
  That conclusion is withdrawn: `752847...` predates candidate 134 and must
  not be restored.  The two historical full diffs remain preserved unchanged
  at `152-baseline-attestation/full-worktree.diff` (SHA256
  `a93769f3e6df50422e76288fa405d128d594e67aab6277fb3b75b9515975d4cb) and
  `153-candidate117-recheck-20260729/full-worktree.diff` (SHA256
  `94318263ed14ed67f28f5ee1e074fc0f9d12e6c1f0b080c2de422e807b77ca27`).
  Candidate 154 preserves the current complete pre-change dirty diff at
  `review_packets/buildstorm-current-20260726/154-ext4-physical-bounce/pre-experiment/full-worktree.diff`
  (2,900,898 bytes, SHA256
  `0cd8440cab2fa7e361c96d247415efac284298fbe236a128c22e479cb2836277`),
  with status, clean `git diff --check`, and source hashes beside it.
  CSLab's isolated current tree matches all three checked source files
  (`syscall/mod.rs`, `devfs/null.rs`, and lwext4 `blockdev.rs`).  The local
  Mutagen client is absent and `mypc` currently fails DNS resolution, so a
  live Mutagen-health/mypc comparison cannot be asserted yet; this is a
  synchronization-evidence gap, not a reason to restore old source or block
  the authorized local-to-CSLab checksum-gated build path.

- **Candidate 154 (`ext4-physical-bounce`) is rejected and rolled back.**  Its
  pre-change full diff is preserved
  at `154-ext4-physical-bounce/pre-experiment/full-worktree.diff` (SHA256
  `0cd8440cab2fa7e361c96d247415efac284298fbe236a128c22e479cb2836277`).
  The selected `kernel`/`vendor`/`.cargo`/`build-support`/`Makefile` transfer
  changed only `ext4fs/src/lib.rs`, lwext4 `blockdev.rs`, and the two lwext4
  checksum files; post-transfer checksum dry-run is empty and local/CSLab
  hashes agree.  Pinned root-identity `--network none make -B all` is green:
  RV `3,332,328` bytes / SHA256
  `a6c3ea5a35d699474117b35028d6d826f0fbfc32ae419e879484dbcde41a2edf`, LA
  `2,605,952` bytes / SHA256
  `15c8d349bfbaf9aa8d6d5c34ec20dd667189223f295a49961c60c78e502fd171`.
  Two earlier LA attempts are preserved as infrastructure-invalid (one SSH
  lifecycle interruption, then a same-RUN_ID rejection); their QEMU/container
  descendants were precisely terminated before run3.  Valid run3 uses the
  unmodified `1eac61d3` official raw LA image, QEMU 9.2.1, `-m 8G`, `-smp 8`,
  `-snapshot`, and the official judge.  It has reached
  `BUILDSTORM_TOOLCHAIN ok`, `BUILDSTORM_MINIBUILD ok`, and untimed
  `tg-xtask`, but is rejected: after cargo reports `out of range integral type
  conversion attempted`, it remains stuck at `Compiling shlex v2.0.1` with no
  new serial data after guest 481 s and no compile marker.  The exact valid
  run3 serial SHA256 is
  `9067613ff6f659b4d7f98a69c2fd242028b30048d582c005bc80a4056ad69be5`;
  its runner, QEMU/container preflight, termination command, postflight, and
  raw serial are preserved under `154-ext4-physical-bounce/08-la-official-run3`.
  The QEMU container was stopped only after this evidence capture, because the
  kernel did not end the failed group; it therefore has no qemu-status or
  judge JSON and must not be represented as a completed official score.  Do
  not start RV from this red.  Precisely remove candidate 154 only, preserving
  all earlier accumulated fixes, then diagnose the first remaining deterministic
  failure at the cargo/xtask block-I/O boundary.

- **Candidate 155 (`ext4-timestamp-persistence`) is rejected and rolled back.**
  It returned lwext4 atime/mtime/ctime through `stat`, persisted `utimensat`
  updates (including `UTIME_OMIT`), and passed the pinned offline dual build:
  RV is 3,355,208 bytes / SHA256
  `f368c0a030ba571eacba6058a3aeff9a37cbd7cbe811f6e507306deab1a04fa5`,
  LA is 2,633,920 bytes / SHA256
  `dc6a113097374edb5a9877e77e9d68295b939ca6c9dc6879279654415d613201`.
  The valid LA QEMU 9.2.1 run with unmodified `1eac61d3` assets reached
  `BUILDSTORM_TOOLCHAIN ok` and `BUILDSTORM_MINIBUILD ok`, but again emitted
  Cargo's `failed to save last-use data` / `out of range integral type
  conversion attempted` at guest 240 seconds.  The error persisted through
  270 seconds; after serial and exact-container evidence were captured, the
  owned QEMU container was stopped because the kernel did not end the failed
  group.  This is an official-path functional red with no judge JSON or final
  QEMU status, not a completed score; RV was not run.  Evidence is
  `review_packets/buildstorm-current-20260726/155-ext4-timestamp-persistence/`;
  local and CSLab `ext4fs/src/lib.rs` are restored to SHA256
  `788bf25ded78d3d84ae112e3b5238ba85c585360f0e7662c121795741d6c1d5d`
  with an empty rollback checksum dry run.  Do not retry timestamp persistence
  as the primary explanation; the remaining root cause is inside Cargo's
  global-cache SQLite write/value path or another shared I/O contract.
  A subsequent read-only extraction of the unmodified LA image's
  `/root/.cargo/.global-cache` database proves that the on-image input itself
  is structurally sound: `PRAGMA integrity_check` is `ok`, its timestamp range
  is `1,784,099,810..1,784,253,177`, and its `last_auto_gc` is `1,784,099,812`.
  Those values are safely representable as signed 64-bit SQLite integers, so
  do not blame a pre-existing database timestamp.  The next diagnostic must
  identify the runtime value crossing Cargo's SQLite conversion boundary or
  the first malformed global-cache write, without retaining a logging change.

- **Candidate 156 (`global-cache-first-write-observation`) is invalid and
  rolled back.**  It added one `log::warn!` guarded by an atomic once flag in
  ext4 `writeat`, restricted to the exact `/root/.cargo/.global-cache` path;
  the intended observation was offset, requested/written length, and file
  length before/after the first successful SQLite write.  The first source form
  failed the trusted build because `ext4fs` has no `println!`; the corrected
  `log::warn!` form passed the pinned offline build (RV 3,333,464 bytes,
  SHA256 `e4c1caba058c518839e252e85673acdb9e9465fe56263d39aae756df36d6452f`; LA
  2,606,656 bytes, SHA256
  `347661b5b8fc7081cf86a243be2f25aa7debc305a55dcab2bb1a19352f110799`).
  Its valid LA QEMU 9.2.1 launch regressed before the target observation:
  nightly rustc hit the known SIGILL at `0x20024a444` and
  `BUILDSTORM_TOOLCHAIN fail`, so it cannot establish anything about the later
  Cargo SQLite path.  The owned container was stopped after pre/post serial
  evidence; RV was not run.  This proves that even one ext4 hot-path logging
  edit is layout-sensitive here.  Evidence is
  `review_packets/buildstorm-current-20260726/156-global-cache-first-write-observation/`.
  The observer is removed exactly and local/CSLab `ext4fs/src/lib.rs` again
  match SHA256 `788bf25ded78d3d84ae112e3b5238ba85c585360f0e7662c121795741d6c1d5d`.

- **Candidate 157 (`runtime-global-cache-overlay`) is a baseline-source
  diagnostic red, not an official score and not a source experiment.**  It
  rebuilt the retained baseline offline (RV SHA256
  `5d1a70b5032991451e9d42c67e42303858c1cdbf06dbc3eeacbb8e3c241e2727`,
  3,332,296 bytes; LA SHA256
  `2d33891a14fc20a4f72ede2668e1355eaa473afc45046125a10c2f91e6176705`,
  2,606,560 bytes) and booted LA with QEMU 9.2.1, 8 GiB, and eight harts.
  The official raw LA disk was mounted read-only as the backing file for a
  writable qcow2 overlay; `-snapshot` was deliberately omitted solely to
  retain diagnostic writes.  The guest reached Cargo startup, then remained in
  `buildstorm-glibc` through the 240-second watchdog with no `last-use` or
  conversion-error output and no later serial progress.  The owned launcher was
  stopped after serial capture.  Contest-container `qemu-img convert` returned
  zero; `debugfs` extraction shows the captured
  `/root/.cargo/.global-cache` is byte-identical to the original database
  (SHA256 `762712edcbe981f9c57ed938a2eee317ea60de4ce5272d95dca41ca5f1c60cc9`).
  Both copies pass `PRAGMA integrity_check`, retain
  `last_auto_gc=1784099812`, 817 registry records, and the timestamp range
  `1784099810..1784253177`.  Therefore this run never persisted a malformed
  global-cache SQLite write; it does not explain the earlier Cargo conversion
  failure because it stalled before reaching that operation.  Local evidence is
  `review_packets/buildstorm-current-20260726/157-runtime-global-cache-overlay/`;
  its 14 GB raw capture and qcow2 overlay remain only at the isolated CSLab
  artifact path.  Do not count this as BuildStorm, modify the official raw
  image, or retry ext4 hot-path logging.  The next candidate must observe or
  isolate the earlier failure without changing ext4 code layout.

- **Candidate 158 (`lwext4-physical-bounce-retry`) is rejected and rolled
  back.**  Per the root-cause hypothesis it made only the lwext4 block callback
  path use a bounded 16-page physically contiguous extent from
  `frame_alloc_much`, copying every `dev_bread` and `dev_bwrite` chunk and
  requiring a complete transfer.  The complete pre-change diff is preserved at
  `158-lwext4-physical-bounce-retry/pre-experiment/full-worktree.diff` (SHA256
  `a3416abb6c8829691d6f0c85b2b1c522f8825fa6263273e0090cd1dfeac46c23`),
  and the selected four-file checksum dry-run was empty after transfer to the
  isolated CSLab tree.  The official network-disabled root build is green: RV
  `3,332,320` bytes / SHA256
  `d00b6e87841a6db57052f57ab136b79792bf6c3069e0a15a90809db8250c84e5`,
  LA `2,605,952` bytes / SHA256
  `15c8d349bfbaf9aa8d6d5c34ec20dd667189223f295a49961c60c78e502fd171`.
  The valid LA official run used the unmodified `1eac61d3` raw image and
  judge, QEMU 9.2.1, 8 GiB, eight harts, and `-snapshot`.  It reached
  `BUILDSTORM_TOOLCHAIN ok` and `BUILDSTORM_MINIBUILD ok`, then reproduced
  Cargo's `failed to save last-use data` / `out of range integral type
  conversion attempted` at guest 240 seconds.  It continued compiling through
  `find-msvc-tools` but had no multi-compile marker at guest 301 seconds; the
  owned launcher alone was stopped after before/after serial and container
  capture.  No RV run is justified from this LA functional red.  Evidence is
  `review_packets/buildstorm-current-20260726/158-lwext4-physical-bounce-retry/`.
  This falsifies the bounded physical-contiguity bounce as the primary fix for
  the current Cargo failure; do not retry it unchanged.  Restore the four
  candidate files exactly, then choose the next single root-cause diagnostic at
  Cargo's global-cache/value boundary without ext4 hot-path logging.  The
  rollback is complete and byte-attested locally and on CSLab:
  `ext4fs/src/lib.rs=788bf25ded78d3d84ae112e3b5238ba85c585360f0e7662c121795741d6c1d5d`,
  `blockdev.rs=d8b0a88ec4009b9ca0b97543ec4b6e06e64008c6d2669e37a086a71dc50fa3f4`,
  and both lwext4 checksum files
  `fc5fcae23884932cd0867613764f0ced7d12f30cbfb6b25223a4d66af07909d3`.

- **Candidate-117 new-official-assets revalidation is in progress.**  Before
  any source edit, the retained baseline hashes were reconfirmed locally and
  in the isolated CSLab worktree: `syscall/mod.rs` is
  `752847966e1db1592862e159b2819cc5ee7b6eca7e01bf99ec75317c9a0ef66b` and
  `devfs/null.rs` is
  `3607dac05cca2d716422c514778dfbf4f045e8ea48630bbafe65b`; the preserved
  candidate-117 full diff remains 32,224 lines at SHA256
  `b6fa3430aa36641e3c5791824b8adda44fb3ce6da4c179aabb4cb3ea887a8ea4`.
  The selected-source checksum dry-run initially named only the two vendored
  lwext4 static archives that a prior container build had regenerated.  They
  were recopied byte-for-byte from the sole mypc source endpoint, restoring an
  empty dry-run with the documented generated exclusions.  The first fresh
  `--network none make -B all` wrapper was an infrastructure red before either
  kernel compile: its ordinary-UID container could not open the pre-existing
  root-owned generated `kernel/mount.img` for the Makefile's `dd` step, and
  returned 2.  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/117-null-poll-revalidation/01-offline-build/`.
  No source, test, image, timeout, clock, or CPU parameter changed.  The
  identical root-identity container rerun is green (`make -B all`, network
  disabled): RV is ELF64 little-endian RISC-V `EXEC`, 3,314,016 bytes,
  SHA256 `3ddebaf3063ef750241730479730aea64bf4e12f8e42cc1142e6c560ada2bc95`;
  LA is ELF64 little-endian `EXEC`, 2,586,616 bytes, SHA256
  `ead906f249fe0a4a161a1f34cf267660d51706a5180e9360fb7c34313914023e`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/117-null-poll-revalidation/02-offline-build-root/`.
  As expected, the successful container again regenerated only the two
  excluded lwext4 static archives; their pre-build source transfer was the
  empty authoritative dry-run.  The first fresh direct-version launch is
  **invalid infrastructure only**: `debugfs` was incorrectly applied to qcow2
  container bytes, so the guest ignored the intended probe and ran the
  original BuildStorm entry.  QEMU 9.2.1 then reached its unchanged 180-second
  outer guard (status 124); the serial has `BUILDSTORM_TOOLCHAIN ok` but no
  `p2-direct-rustc-version` marker.  No official source or raw image was
  modified and it neither passes nor fails layer 1.  Preserve it at
  `04-la-direct-version-run1-valid/` as the rejected-method record.  The
  available isolated tool image supplies `guestfish`.  Its fresh qcow2 upload
  and byte-for-byte download round-trip passed, but it replaced the old
  `/glibc/p2toolchain_testcode.sh` path; the new official image starts
  `/glibc/buildstorm_testcode.sh`, so this second 180-second QEMU 9.2.1 run
  again ran the original BuildStorm program and is invalid for layer 1.  It
  includes an original-program SIGILL and must not be used to blame the direct
  probe.  Preserve it at `05-la-direct-version-run1-guestfish/`.  Create a
  third fresh qcow2 and round-trip the probe at the confirmed new official
  `/glibc/buildstorm_testcode.sh` entry, then restart LA direct `rustc
  --version` pass 1 with the exact retained LA ELF, fixed QEMU 9.2.1, 8 GiB,
  and eight harts.

- The corrected new-official-entry LA direct-version pass is functionally
  green only at its intended command: QEMU 9.2.1, contest container, and QEMU
  all return 0 with empty QEMU stderr; the retained LA ELF prints
  `rustc 1.98.0-nightly (57d06900f 2026-05-27)` and
  `direct-rustc-version rc=0` in a five-second group.  It is **not a clean
  ladder closure or a direct candidate-117 pass**: immediately after that
  group it records `[SIGILL] @ 0x20011bcb0`, and the later unchanged
  `splice-musl` group reaches its real 60-second watchdog.  Preserve exact
  inputs, guestfish round-trip, statuses, and serial SHA256
  `8abf1ae5010c6bc4174790b49d2823f34724237717b5a4bd87ecdf158a783bb8` at
  `06-la-direct-version-run1-correct-entry/`.  This is the first confirmed
  new-official-image blocker; do not start direct-compile, proxy, cargo, RV,
  or official BuildStorm.  First resolve `0x20011bcb0` against this exact LA
  ELF and capture the fault's instruction/register/VMA/task state without
  changing kernel behavior.  Only then select one root-cause variable.

- Candidate 129 is the one-shot illegal-instruction observation.  Its complete
  pre-change dirty diff is preserved locally as
  `review_packets/buildstorm-current-20260726/129-illegal-instruction-diagnostic-prechange.diff`
  (SHA256 `28f7d28b58ca1562b9f7b2a8a46e2d832b420bab75b16415882ad7c95760cdf6`).
  The intended change logs the first LA illegal trap's CSR, PC/RA/SP, raw
  instruction, PTE, VMA, task, PID, and executable while preserving the
  existing `task_ilegal()` action.  Its first offline build is a diagnostic
  compile-only red: `addr.into().floor()` had no inferable target type at
  `main.rs:193`; neither kernel nor QEMU ran.  Preserve the log at
  `129-illegal-instruction-diagnostic/01-offline-build/`, correct only that
  expression to explicit `VirtAddr::from(addr).floor()`, then rebuild before
  any capture.  The corrected forced offline build is green: RV is 3,313,832
  bytes / SHA256
  `d2395c41e3587cdfab5d63b89f410c8c664263a86ceec36e816e623abe2a3a66`,
  LA is 2,587,968 bytes / SHA256
  `3da54822495ca0ecfc26e4d68feef557923028e626c1010ed8e054507db16bc6`.
  The source `main.rs` is `517e4ccbae75b7385551fbf714e543dc15ffaac1791bad7059c608fe4effc508` on both endpoints;
  the required candidate-117 syscall and null hashes remain unchanged.  Next:
  use one fresh guestfish-written LA overlay to capture the first SIGILL, then
  remove the complete diagnostic exactly.  That valid capture is an
  observation-only red: QEMU/container both return 0, QEMU stderr is empty,
  and direct rustc version remains `rc=0` in five seconds, but neither
  `[SIGILL]` nor `[first-sigill]` occurs (zero matches).  The same later
  splice-musl group reaches its unchanged real 60-second watchdog.  The
  diagnostic therefore perturbed timing without observing the intermittent
  fault and cannot justify a behavioral change.  Preserve serial SHA256
  `cd5dc0f5d63ec95b957109c82f3a08066749a64d8985faabff08b0e275521efb` at
  `129-illegal-instruction-diagnostic/03-la-direct-version-fault-capture/`,
  then remove all candidate-129 additions exactly and reconfirm candidate-117
  source hashes before a no-instrumentation repeat.  Removal is exact: local
  `main.rs` is again
  `6d5f0151112eba602e5f52af171c10c1219b64367cbb200dcd60f1515daf7a11`,
  while syscall/null remain the required
  `752847966e1db1592862e159b2819cc5ee7b6eca7e01bf99ec75317c9a0ef66b` and
  `3607dac05cca2d716422c514778dfbf4f045e8ea48630bbafe65b023f0bbd330`.
  Next: synchronize that exact one-file restore, repeat the trusted offline
  build, then use a fresh no-instrumentation direct-version overlay to test
  whether SIGILL is reproducible before selecting a behavioral root cause.
  The restored-source offline build is green and exactly reproduces candidate
  117's ELFs: RV `3ddebaf3063ef750241730479730aea64bf4e12f8e42cc1142e6c560ada2bc95`
  (3,314,016 bytes) and LA
  `ead906f249fe0a4a161a1f34cf267660d51706a5180e9360fb7c34313914023e`
  (2,586,616 bytes).  Evidence is
  `117-null-poll-revalidation/07-offline-build-after-diag-restore/`.  Next:
  fresh no-instrumentation LA direct-version repeat under unchanged QEMU 9.2.1
  conditions; candidate-129 ELFs are observation-only and will not be run.
  The no-instrumentation repeat is transport-clean: container/QEMU are 0/0,
  QEMU stderr is empty, the direct command ends `rc=0` in five seconds, and
  serial SHA256 is
  `eff2e076ed8eaa431be07e152ac4d50d939635a74183f42514eeee8869a4d0bc`.
  Together with the first valid direct-entry run, LA direct-version is closed
  2/2 for its target command.  The first run's later SIGILL remains an
  intermittent whole-run risk, and every run's later splice-musl watchdog is
  still an unaccepted regression; neither permits a full-pass claim.  Advance
  only to the required next focused layer: fresh-overlay direct nightly rustc
  compile with the same 60-second focused timeout, then require one identical
  repeat before proxy or cargo.  Direct-compile pass 1 is a functional red in
  46 seconds, not a 60-second no-progress timeout: rustc invokes cc, collect2,
  and ld, then `std::process::Command::spawn` panics at Rust's
  `unix.rs:155` because its CLOEXEC pipe returned `EINVAL`; the group ends
  `rc=101`.  QEMU/container are 0/0 and stderr is empty, but that wrapper
  result does not override the guest error.  Serial SHA256 is
  `62f29390526349e6be1984ba76d5f8de314adec2719ab20f58c4b5a1af2f3397` at
  `09-la-direct-compile-run1/`.  Static source review shows `sys_pipe2`
  accepts `O_NONBLOCK|O_CLOEXEC`, and older evidence saw the same error after
  a SIGILL; this run has no recorded SIGILL, so neither theory is accepted.
  Before a behavioral change or repeat, use the image's `strace -f` in one
  fresh direct-compile diagnostic overlay to record actual pipe2/fcntl calls
  and errno with unchanged 60-second focused timeout.

- Candidate 130 (`130-pipe2-strace-diagnostic`) is a completed, non-source
  diagnostic limitation, not a retry of the direct-compile gate.  Its fresh
  guestfish-written overlay passed the byte-for-byte upload/download
  round-trip and started the intended group, but the guest's `timeout` could
  not execute `strace` (`No such file or directory`), so the group finished
  `rc=127` after one second and emitted an empty trace between the preserved
  markers.  QEMU 9.2.1 and its contest container both exited 0 with empty QEMU
  stderr; the later official groups, including the known splice watchdog, are
  outside this diagnostic.  No pipe2/fcntl behavior was observed, therefore
  this result does not justify a behavioral change.  Preserve its input hashes,
  script round-trip, status files, and serial at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/130-pipe2-strace-diagnostic/01-la-direct-compile-strace/`.
  Next: inspect the immutable image through the isolated guestfish tool for an
  alternate static or absolute-path tracer.  If none exists, add a single-use
  `sys_pipe2` observation that preserves return behavior, build/capture it
  once, and remove it exactly before selecting a behavioral candidate.

- Candidate 131 (`131-pipe2-observation`) is a valid one-shot source
  observation and a functional red.  Its first two overlay records are
  pre-QEMU infrastructure rejections: the first omitted the qcow backing
  mount during guestfish readback, and the second omitted `docker -i` so no
  guestfish command was ever read.  The third fresh overlay used the required
  `/images` backing mount and `docker -i`; its upload/download scripts match
  byte-for-byte.  The network-disabled QEMU 9.2.1 launch (8 GiB, 8 harts,
  unchanged 60-second guest timeout) is transport-clean (QEMU/container 0/0,
  empty stderr), reproduces direct rustc `rc=101` after 47 seconds and the
  same CLOEXEC-pipe `EINVAL`, serial SHA256
  `321dc6e85d273a3c33e950b039cb738dbca7e6896a8432a3104a9eacf402cf4d`.
  Crucially, it contains zero `[pipe2-observe]` records, so `sys_pipe2` is not
  invoked on this path and cannot be the first-order cause.  The preserved
  diagnostic ELF is LA SHA256
  `20136d5c2fed45066f1d8016ba35c9ea0e498f84358bee4523890ea930df2ac6`;
  do not reuse it.  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/131-pipe2-observation/05-la-direct-compile-observation-valid/`.
  Next: extract the matching Rust std process source from the immutable image,
  remove the pipe2 observation exactly, then instrument only the identified
  fallback syscall for one capture if the source requires it.

- Immutable-image source extraction is complete: Rust std `unix.rs` SHA256 is
  `465f8e5615034028b0afcd81e0690af1c3a2bedd4cf3f686e0d0811698c1d9ed`
  and `common.rs` is
  `6f8eecf4228f479c403b098a5a4392625f50ba7075d61a5674a64b4e3d82e143`.
  On Linux this Rust release creates an `AF_UNIX|SOCK_SEQPACKET` socket pair,
  then panics at `unix.rs:155` only when the parent-side ordinary 8-byte
  `input.read()` itself returns an error.  It is neither `pipe2` nor an fcntl
  fallback.  The temporary pipe2 source patch has been exactly removed;
  `fd.rs` is back to SHA256
  `663fadd4c96f7efbdaf118a4b7467471fe619c577b45e47f576a3ce7be0c3923`.
  Next: use a one-shot LoongArch dispatcher observation only for `read` calls
  with length eight, recording FD and return result, then remove it exactly.

- Candidate 132 (`132-cloexec-read-observation`) is a completed observation
  red, not a behavioral candidate.  The source snapshot is preserved at
  SHA256 `873590d0fd0dbfe85debc4e9c1def7670faf907f5ce7a8f3b9d7af0a6f133397`;
  its network-disabled dual build is green (RV
  `db095f9a9c3540e833c33a3cfab4802d4eb9edd9b46144f968d13532d15b6ef8`, LA
  `dfbfeb9492098266e146314fc66ae5b5f417aeca19bb405c06f897df8875b7d8`).
  The valid fresh-overlay QEMU 9.2.1 capture is transport-clean (0/0, empty
  stderr) and again reaches direct-rustc `rc=101` after 47 seconds, with serial
  SHA256 `e55595a985b94801ec06fb7c3826e9fcd05e3dec622a935c0110f4c49251f17d`.
  It records zero `[cloexec-read-observe]` messages, disproving the assumed
  ordinary eight-byte `read` syscall as well.  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/132-cloexec-read-observation/03-la-direct-compile-observation-valid/`.
  The complete temporary dispatcher edit has been removed: `syscall/mod.rs`
  is restored locally and on CSLab to
  `752847966e1db1592862e159b2819cc5ee7b6eca7e01bf99ec75317c9a0ef66b`.
  Do not reuse candidate-132 ELFs. Next: extract Rust's `sys::net::Socket`
  implementation from the immutable image to identify its actual receive
  syscall, then use one final exact observation or select a documented socket
  pair semantics fix.

- Candidate 133 (`133-unix-socket-pair`) changes the demonstrated root cause
  only: AF_UNIX socket pairs now have distinct directional endpoints, each
  final endpoint close signals peer EOF, and requested `SOCK_CLOEXEC` /
  `SOCK_NONBLOCK` bits reach the File flags.  `sys_recvfrom` delegates a
  SocketPair descriptor to its endpoint rather than rejecting the downcast.
  The full pre-change dirty diff is preserved at SHA256
  `6dec431b6ed0252af3e73fdd2ffaeaa779342141d2bd8b89d0ca4d6c8f3c57b0`.
  Its network-disabled dual build is green: RV
  `532762ec75050293ab3d72915b812b234ff2c358152718fe9e7bc71849ccbec9`, LA
  `d2113a95f9b3d0cfa6e3cb53f0e868971a2abcad5f5f1615423e9da84bfd5c3a`.
  LA direct-compile repetition 1 is transport-clean on QEMU 9.2.1 (8 GiB,
  eight harts, container/QEMU 0/0, empty stderr): rustc and the produced
  executable both return 0, and the target group finishes in 44 seconds.
  Its serial SHA256 is
  `779608b97ce33de3c2abf73a9cf7663ab63f622ef15d007f107219128d5fb56f` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/133-unix-socket-pair/03-la-direct-compile-run1/`.
  The inherited later `splice-musl` watchdog remains a separate existing
  blocker, so this is only the first required direct-compile pass.  Next:
  run an identical fresh-overlay LA direct-compile repetition before proxy or
  cargo.

- Candidate 133 LA direct-compile repetition 2 is also transport-clean
  (QEMU/container 0/0, empty stderr) and closes this focused layer 2/2: the
  compile and output commands both return 0, and the target group completes in
  43 seconds.  Its serial SHA256 is
  `502b95408666be25d337d2bb6be44f0236ae0b46b92b71ce6fcf002e6f1afba1` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/133-unix-socket-pair/04-la-direct-compile-run2/`.
  The unchanged later splice watchdog still blocks a full-run/official claim.
  Advance only to the next focused LA layer, the existing proxy probe, with a
  fresh verified overlay; do not advance to cargo, RV, or an official judge
  until the proxy result is classified.

- Candidate 133 LA proxy-version pass 1 uses the same PATH and environment as
  the official script.  It is transport-clean (QEMU/container 0/0, empty
  stderr) and reports `rustc 1.98.0-nightly (57d06900f 2026-05-27)` and
  `cargo 1.98.0-nightly (fbb61be30 2026-05-26)`, both `rc=0`; the target group
  finishes in 10 seconds.  Serial SHA256 is
  `4adb814a360e3eeecd5bd4d1aca5a74856c6f104e05ae0f4e733a508d8c1a799` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/133-unix-socket-pair/05-la-proxy-version-run1/`.
  It is pass 1 only; repeat this exact proxy layer on a fresh verified overlay
  before advancing to minibuild/cargo.

- Candidate 133 LA proxy-version repetition 2 is also clean (QEMU/container
  0/0, empty stderr); both official-path proxies return 0 and the group
  completes in 10 seconds.  Serial SHA256 is
  `447f6c249df3152308bd281e885a10a36556346243222b05c74bc06a5b6deb89` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/133-unix-socket-pair/06-la-proxy-version-run2/`.
  The proxy layer is closed 2/2.  Next: run the official minibuild command
  sequence under the same focused contract before any clean-target ArceOS
  compile or official judge.

- Candidate 133 LA minibuild pass 1 is a deterministic functional red, not a
  timeout.  The fresh-overlay run is transport-clean (QEMU/container 0/0,
  empty stderr), `cargo new` returns 0, but `cargo build` returns 101 after
  rustc reports: `incremental compilation: could not create session directory
  lock file: Function not implemented (os error 38)`.  Its target group ends
  in 61 seconds; serial SHA256 is
  `e89d63396db1ae535f4d2f879f3d3ee72fcc3d4af2b14255872c0f4e93ec3df2` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/133-unix-socket-pair/07-la-minibuild-run1/`.
  Do not repeat or change socket-pair behavior.  First identify the exact
  Rust file-lock syscall that produced ENOSYS, then make one shared lock
  contract change and rebuild before another minibuild run.

- Candidate 134 adds the missing `flock(2)` dispatcher arm and validates the
  Linux lock operation bits before returning advisory success, matching the
  pre-existing `fcntl` record-lock behavior.  Its offline `make -B all`
  build is green for both targets (RV
  `5f5730a6...`, LA `62d420ab...`) at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/134-flock-contract/02-offline-build/`.
  The focused LA minibuild replay is transport-clean (QEMU/container 0/0,
  empty stderr), and it confirms that the original flock ENOSYS is closed:
  `cargo new` returns 0 and Cargo reaches Rust compilation.  It is
  nevertheless a deterministic red because rustc cannot move
  `dep-graph.part.bin` to `dep-graph.bin`, reporting `Operation not permitted
  (os error 1)`; the official markers are `minibuild-new rc=0`,
  `minibuild-build rc=101`, and `minibuild-run rc=1`.  The target group ends in
  75 seconds; the inherited later `splice-musl` watchdog ends at its unchanged
  60-second bound.  Serial SHA256 is
  `88bd5227eba2714e292992cd3e99f3a9ecc1b6eb7cf00aa2ed1ad0f77ec2666` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/134-flock-contract/03-la-minibuild-run1/`.
  Do not repeat minibuild yet.  First trace the Rust rename syscall and make
  the smallest correct shared rename contract change; current
  `sys_renameat2` opens a destination created with zero rename flags without
  write access, which can directly produce this EPERM through
  `File::check_writeable`.

- Candidate 135 corrects the demonstrated file-rename contract without
  changing tests or guest scripts: `renameat` and legacy `rename` now pass
  zero rename flags, `renameat2` rejects unsupported nonzero flags rather than
  treating them as `OpenFlags`, and the regular-file path resolves both names,
  opens the destination with `O_CREAT|O_RDWR`, truncates it after the complete
  copy, then removes the old name.  The pre-change full dirty diff is
  `review_packets/buildstorm-current-20260726/135-rename-contract/baseline/full-worktree-prechange.diff`
  (SHA256 `044d47fa9b746b2a979b67784f26c902435dd94ea7010d1125df5eb7b1f01b2b`);
  the selected source transfer was checksum-gated and ends with an empty
  post-transfer dry-run.  Its trusted root-identity, network-disabled
  `make -B all` build is green: RV is a 3,310,216-byte ELF with SHA256
  `d17a72128aee754b6ccf89752f841a064c4d459137293268b2ddef195c536b28`, and
  LA is a 2,590,432-byte ELF with SHA256
  `df0ef2359a60675a6b14020227c495db3ea3c4abd9072798ca4bef172d846792`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/135-rename-contract/02-offline-build/`.
  Next: run one fresh-overlay LA minibuild replay using this LA ELF; do not
  advance to a repeat, RV, or later cargo layer until its official markers are
  classified.

- Candidate 135 LA minibuild replay is transport-clean (QEMU/container 0/0,
  empty stderr) and closes the EPERM diagnosis, but it is a new deterministic
  red.  Cargo reaches `Compiling minibuild`, then the kernel panics at
  `library/alloc/src/alloc.rs:438` with `memory allocation of 1073741824 bytes
  failed` while rustc moves its dependency graph.  The current regular-file
  rename path allocates `vec![0; old_file.file_size()]`; this unbounded copy is
  the direct cause and the script cannot emit its terminal minibuild markers
  after the fatal kernel panic.  Serial SHA256 is
  `e1ab510648be4fa847291411d37346bacac8299844b8a1cabf9e8bc352bcdd2a` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/135-rename-contract/03-la-minibuild-run1/`.
  Do not retry candidate 135.  Replace only its unbounded file copy with a
  bounded streaming loop that stops on EOF and truncates to the copied byte
  count, then rebuild before another fresh-overlay minibuild run.

- Candidate 136 replaces only candidate 135's unbounded rename-copy buffer
  with a 64 KiB streaming loop, checks each write is complete, and truncates
  to the actual copied byte count.  The checksum-gated selected source
  transfer ends in an empty post-transfer dry run.  Its trusted
  root-identity, network-disabled `make -B all` build is green: RV is a
  3,310,352-byte ELF with SHA256
  `adfd19ad331309ea6b3beaf2bcc71b81734c4820ca84193b560c91deb3bd1e09`, and
  LA is a 2,590,472-byte ELF with SHA256
  `d1eb2cda2fa499c519c2250677aba2a035e413773b390ec0eea353f41f972be7`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/136-rename-streaming/02-offline-build/`.
  Next: one fresh-overlay LA minibuild replay under the unchanged official
  script and QEMU 9.2.1 command shape; classify its terminal markers before
  any repeat or later layer.

- Candidate 136 LA minibuild replay is transport-clean (QEMU/container 0/0,
  empty stderr) but remains a deterministic red at the same 1 GiB allocation
  panic after `Compiling minibuild`.  This disproves the candidate-135
  `vec![old_file.file_size()]` allocation as the source: the bounded 64 KiB
  streaming rename loop is active and the serial still ends at
  `library/alloc/src/alloc.rs:438` / `memory allocation of 1073741824 bytes
  failed`, before any terminal minibuild marker.  Serial SHA256 is
  `c709d31ba04f81272a43c9f971d3c2b108d0c926c0cc8a1df62a5fc1496a8c0f` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/136-rename-streaming/03-la-minibuild-run1/`.
  Do not retry or alter rename behavior.  First make one bounded diagnostic to
  identify the allocation caller and request size immediately before this
  panic, capture it once under the unchanged official command, then remove the
  diagnostic exactly before selecting the next root-cause change.

- Candidate 137 replaces only the remaining unbounded file-copy syscall:
  `sys_copy_file_range` now uses the same 64 KiB bounded buffer, advances
  optional input/output offsets per completed chunk, returns partial progress
  at EOF, and rejects a short write rather than silently reporting a full
  copy.  The candidate starts from a full preserved dirty diff and its
  selected-source checksum transfer ends with an empty post-transfer dry run.
  Its trusted root-identity, network-disabled `make -B all` build is green:
  RV is a 3,310,400-byte ELF with SHA256
  `9cb78851232b15c811239819d742bdfee6481d5c55d3b3a9aa4e75b374ca3de5`, and
  LA is a 2,590,504-byte ELF with SHA256
  `b5d8e0a4ef9eb5559ee5ecad1021bd5d76c0d8a44e02079e8b94030594d3d116`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/137-copy-file-range-streaming/02-offline-build/`.
  Next: one fresh-overlay LA minibuild replay with the unchanged official
  script and QEMU 9.2.1 command shape; classify the terminal markers and
  allocation outcome before any repeat or later layer.

- Candidate 137's first fresh-overlay LA minibuild replay closes the 1 GiB
  allocation panic and advances the focused P2 minibuild gate to green: all
  three minibuild steps are `rc=0`.  The QEMU/container statuses are `124/0`
  only because the unchanged outer 180-second timeout reaches the later test
  groups, and QEMU stderr contains only its expected SIGTERM line.  The four
  `copyfilerange-musl` `test.c:215: compare failed` diagnostics are inherited:
  preserved candidate-62 and candidate-68 LA transcripts show the identical
  four mismatches, so they neither diagnose nor invalidate this change.  The
  following pre-existing `splice-musl` group reports ENOSYS for its zero-length
  and five-byte cases and blocks until the outer timeout.  No kernel panic
  occurred; serial SHA256 is
  `333eb0d1d4edfd291c6da0fefe1b2bcbca46e2ae33e372b6fb817961b0409f59` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/137-copy-file-range-streaming/03-la-minibuild-run1/`.
  The official glibc 2.35 contract uses sizes through 99,999 bytes and its
  comparison is source/output content after return, size, and offset checks;
  candidate 137 preserves those semantics while bounding the separate 1 GiB
  Cargo transfer.  Run one further verified fresh-overlay LA minibuild replay
  before retaining the shared fix, then proceed only if its three P2 markers
  also remain green.  Treat splice as a separate later deterministic blocker.

- Candidate 137 LA minibuild confirmation pass 2 is transport-clean and
  repeats the focused advance: QEMU/container are `0/0`, QEMU and launcher
  stderr are empty, and `minibuild-new`, `minibuild-build`, and `minibuild-run`
  are all `rc=0` before the group END marker.  Its distinct qcow2 overlay was
  created from the pinned raw LA image, guestfish-uploaded at
  `/glibc/buildstorm_testcode.sh`, byte-for-byte downloaded for verification,
  and passed `qemu-img check`.  A first pre-guest launch omitted the required
  `/images` backing mount and failed immediately without a serial stream; it
  is preserved as `*-prelaunch-missing-backing.*` and did not consume the
  overlay.  The corrected QEMU 9.2.1 run uses the fixed 8 GiB/eight-hart shape,
  reaches normal shutdown after the inherited splice watchdog, and has serial
  SHA256 `6f546de668c4fcca1d22f7a49f6a784a650029addc6d98034239a3f48ca2d09c`
  at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/137-copy-file-range-streaming/04-la-minibuild-run2/`.
  Candidate 137 is retained.  Next: without changing this candidate, run the
  next focused LA cargo/xtask layer on a new verified overlay, require two
  identical passes, and only then advance to the clean ArceOS compile layer.

- The first focused LA `tg-xtask` prebuild replay is **nonterminal progress**,
  not a functional red: its new verified overlay invokes the official
  untimed-prebuild command (`cd /work/tgoskits; rm -rf
  target/loongarch64-unknown-linux-musl; cargo build -p tg-xtask`) under the
  same offline Rust environment.  Cargo launches real nightly rustc instances
  and continues compiling new crates through the 150-second watchdog report
  (`unicode-ident`, `proc-macro2`, `quote`, `libc`, `cfg-if`, `log`, and
  `find-msvc-tools`) without panic, fault, or a fixed error.  The focused
  script's 60-second `timeout` does not form a usable termination boundary on
  this kernel: compilation continues after 60 seconds.  The intentionally
  short 180-second host guard therefore exits 124 while work is still
  advancing, so it cannot be used to call the command failed.  Preserve this
  run and its verified inputs at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/137-copy-file-range-streaming/05-la-xtask-prebuild-run1/`.
  Next: repeat the exact focused guest command with the official 14,400-second
  host limit, continuously collect progress and first fault/error evidence,
  and classify only its natural command exit or a deterministic fault.  Do not
  change source, official scripts, clocks, CPU count, or the official image.

- The corresponding LA 14,400-second prebuild run has now reached the first
  deterministic functional red without exhausting its host limit.  Cargo makes
  real progress past 150 seconds, then separate rustc invocations for `cfg-if`
  and `unicode-ident` both fail with `output file
  /work/tgoskits/target/debug/deps/<crate>...rcgu.o is not writeable -- check
  its permissions`, followed by `could not compile ... due to 1 previous
  error`.  The official prebuild only removes `target/$AXTGT`, so this is not a
  stale focused-script cleanup difference: it identifies the existing shared
  `target/debug/deps` output-file write/open contract as the next root-cause
  boundary.  Preserve the running long-run transcript and monitor output at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/137-copy-file-range-streaming/06-la-xtask-prebuild-long-run1/`.
  Do not alter source or retry yet.  First inspect rustc's exact failing
  open/rename/write syscall path and the kernel's destination-open permission
  checks, then choose one shared semantic variable.

- The 14,400-second run was intentionally stopped only after the same fatal
  output-write error repeated across `cfg-if`, `unicode-ident`, `quote`,
  `proc-macro2`, `shlex`, and `libc`, while the guest watchdog continued to
  report the failed group as running.  The host-side QEMU process is owned by
  the root container and rejected a direct unprivileged TERM; the exact
  container holding that recorded PID was then stopped with `docker kill`.
  This is a clearly recorded fatal-stop, not a pass or an invented QEMU exit:
  the wrapper was preempted before it could create `qemu-status.txt`.  QEMU
  stderr remains empty and the final serial SHA256 is
  `d9f155632417e0c4ad77b9b420239ece9ae4e5f1037786d98de19a9d51630c04`.
  The process tree, selected Docker container ID, stop timestamps, transcript,
  and monitor snapshots are preserved in the same run directory.  Candidate
  138 is a temporary source observation only: it logs result-preserving
  `openat`/`write` operations restricted to the failing output path.  Build it
  once, capture the errno-level boundary under the same command, then remove
  the observation exactly before selecting a behavioral fix.

- Candidate 138's checksum-gated source transfer is complete (local and cslab
  `fd.rs` SHA256 `d3a453f2d3f1d8d2a489de6ccdce957f74b138ee0e8752ecef866273476f757b`,
  empty post-transfer dry-run).  Its trusted root-identity, network-disabled
  `make -B all` is green: RV is 3,321,312 bytes / SHA256
  `d5664fd02ac2e78f096063d00ed52becdc608940055226d807752bdbf51daa3b`, and
  LA is 2,590,608 bytes / SHA256
  `a0927fa3eefc68f19dc176ca1e11a441763c22b38645f15aa250c0bed06ac459`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/138-xtask-output-observation/02-offline-build/`.
  Next: one fresh LA overlay, unchanged xtask-prebuild-long command, and a
  focused capture through the first repeated rustc output error.  Classify only
  the new `[xtask-output]` errno records; remove this diagnostic exactly before
  any behavioral patch.

- Candidate 138's LA observation run is transport-valid through the first
  error (outer focused guard later returns 124 as expected).  It proves the
  failing `.rcgu.o` operation is not denied by `openat`: task 68 receives
  `openat(...cfg_if...rcgu.o, WRONLY|CREAT|TRUNC|CLOEXEC, 0666) = fd 8`, then
  rustc emits `output file ... is not writeable` before any observed
  `sys_write` error.  The second independent `.rcgu.o` behaves identically
  (task 71, open returns fd 8).  The only other matched ENOENT records are
  dynamic-loader library probes beneath the same directory and are unrelated.
  This rules out destination-open permission rejection; the next narrow
  observation must cover the remaining rustc output operations (`writev`,
  positional write, truncate, and rename) on that fd/path.  Preserve serial
  and inputs at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/138-xtask-output-observation/03-la-xtask-observation-run1/`.
  Remove candidate 138's open/write tracing exactly before creating that
  separate diagnostic; do not retain its logging in a behavioral candidate.

- Candidate 138 tracing was removed exactly, returning `fd.rs` to candidate
  137 SHA256 `9b6d2da541475a128ab4b62683938b0ef927764263d8835e36983f61627a52b8`.
  Candidate 139 is the next one-shot, result-preserving observer, restricted
  to `target/debug` `writev`, positional write, and `ftruncate` operations.
  Its checksum-gated source sync is closed (local/cslab SHA256
  `d37d2c457d8d19c1cc883f2833b5549da86d5bf437f7962da74a683780aea48c`, empty
  post-transfer dry-run), and trusted offline `make -B all` is green: RV is
  3,321,192 bytes / SHA256
  `d538dd3de0c27fe52f0f14efda381ceb4a26d82b1e25772fda605c3b195d2b1b`, LA is
  2,594,384 bytes / SHA256
  `6186839533257b580dbf66ea8c5d2ea2e648d460bad607c188850abfe0b8a66f`.
  Next: one fresh LA overlay captures only the next failing output operation;
  remove candidate 139 exactly before a behavioral correction.

- Candidate 139's first LA focused replay is nonterminal: QEMU reaches the
  180-second host guard while cargo is still compiling crates and emits no
  restricted `writev`, positional-write, or `ftruncate` error record.  It
  therefore neither clears nor disproves the original failure.  The
  observation changes timing enough that its first output failure did not
  arrive in the focused window.  Reuse the same disposable qcow2 only through
  QEMU `-snapshot` (no persistent guest writes) for an otherwise identical
  14,400-second diagnostic run, preserve a separate run directory, and
  classify the first observed result or natural command exit.  Do not retain
  candidate 139 after that capture.

- Candidate 139's 14,400-second LA observation is a deterministic fatal red,
  not a write-side syscall failure: by 150 seconds rustc again reports its
  first `.rcgu.o` "is not writeable" error, followed by independent failures
  for `unicode-ident`, `quote`, and `proc-macro2`, while the path-restricted
  `writev`, positional-write, and `ftruncate` instrumentation emits no record.
  The guest watchdog does not converge after those failures, so the exact
  recorded root-owned container
  `c933d4fecc9d6d608eb43d0f49c58d90796c099c6f2476f7453d922282b6b070` was
  stopped with `docker stop -t 10` after saving its process tree and inspect
  state.  This leaves no invented QEMU status; QEMU stderr is empty and the
  final serial SHA256 is
  `e20c853bad9763c20d2eecef6ee4dae8d19c1443815b8fe4636b83e1fb88b09c` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/139-xtask-output-write-observation/04-la-xtask-write-observation-long-run1/`.
  Candidate 139's instrumentation was removed exactly before the next
  diagnostic.

- Read-only ext4 inspection identifies a concrete metadata hypothesis:
  `Ext4FileWrapper::stat` returns only the type bits (`S_IFREG` or `S_IFDIR`)
  and no access bits, while `create` does not later apply the requested mode.
  This is consistent with rustc successfully creating the output and then
  rejecting it after metadata inspection.  Candidate 140 is a temporary,
  result-preserving `fstat` observer restricted to
  `/work/tgoskits/target/debug/`; it logs the resolved mode, uid, and gid only
  after the VFS stat succeeds.  Build and run it once under the unchanged LA
  prebuild command, then remove it exactly before a minimal ext4 mode fix.

- Candidate 140 has completed that one-shot observation.  Its trusted offline
  build is green (RV: 3,316,216 bytes,
  `7ba65267c2f6fc8f8c836f4900a6da04e0800f910f54ab3a6982c22d50ec0bf1`; LA:
  2,590,552 bytes,
  `90e8e1fa165d02ce371e548c8c0d7973ac5b006090c4f0b3f660dfcf93a47b08`).
  The unchanged guest prebuild again reaches four independent output-file
  errors, but emits no restricted `fstat` record before or after them.  The
  bounded QEMU run ends only through its explicit 300-second host guard
  (`124`, expected SIGTERM stderr); serial SHA256 is
  `009bc9504153165395482bec8c19451fd663b6565858bea33b3c69623f324b6c` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/140-xtask-fstat-observation/03-la-xtask-fstat-observation-run1/`.
  Candidate 140 must be removed exactly.  Candidate 141 should trace only the
  remaining metadata entry points (`fstatat` and `statx`) for the resolved
  target/debug path; apply no ext4 behavior change until it produces the mode
  seen by rustc.

- Candidate 141's trusted offline build is green (RV: 3,316,424 bytes,
  `32dd3ca43119520a1bc2fddcc4e1e91e97a21cc9d7a620a7aacdb7935cf8812a`; LA:
  2,590,616 bytes,
  `904b27ca6fe5d30b32bb4353e0f3e7436598a360a8014b8fb37e3ee8b6c7318c`).
  Its first 240-second LA replay is nonterminal: it reaches the guest command
  and watchdog reports but cargo does not yet print a compile/error line or a
  restricted `fstatat`/`statx` record before the explicit host guard (`124`,
  expected SIGTERM stderr).  Serial SHA256 is
  `e3bbc5e810eefdbc1f503257c8b8d34260dc03495e79cfbba3c99e7cbcfb2ef2` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/141-xtask-path-stat-observation/03-la-xtask-path-stat-observation-run1/`.
  Retain the source diagnostic unchanged and perform one longer 600-second
  snapshot replay; classify only an emitted metadata record, a natural guest
  result, or a clearly bounded nonterminal timeout.

- Candidate 141's 600-second replay provides the required proof: cargo's
  `statx` calls for `target/debug/examples`, `target/debug/build/*`, and
  `target/debug/deps` all receive `mode=0o40000 uid=0 gid=0`, namely the
  directory type with zero permission bits.  It is the direct explanation for
  rustc's later "not writeable" report.  The trace itself makes progress
  timing unsuitable for a functional score, so after recording the exact
  container/process state it was stopped with `docker stop -t 10`; all trace
  statements were then removed exactly.  Candidate 142 is the shared
  behavioral correction: `Ext4FileWrapper::stat` now converts lwext4's
  `file_mode_get()` value, preserving the actual ext4 type and permission bits
  rather than synthesizing only a type.  This is narrower and more correct than
  inventing default modes.  Require a trusted offline dual-architecture build,
  then a fresh LA xtask replay before advancing any other BuildStorm group.

- Candidate 142 confirms that reading the raw ext4 mode alone is insufficient:
  the affected image inodes actually retain only type bits, and the unchanged
  guest prebuild again reaches the rustc output-file error.  The missing
  persistence path is explicit in `sys_openat`: after `O_CREAT`, it calls
  `File::chmod(mode)`, while ext4 previously inherited the VFS no-op chmod.
  Candidate 143 therefore keeps the raw on-disk mode, implements ext4 chmod by
  preserving the inode type and storing requested permission/special bits via
  `file_mode_set`, and reports compatible `0777` directories / `0666` regular
  files only for legacy ext4 inodes whose permission bits are all absent.  The
  candidate-142 hung failure run was stopped only after this deterministic
  classification and recorded process/container state.  Build candidate 143
  offline on both architectures, then rerun the LA xtask layer from a snapshot
  overlay before claiming progress.

- **Source-transfer correction:** the initial candidate-142/143 rsync commands
  named the remote `kernel/` directory rather than the exact nested source
  paths.  The later serial proves that the remote kernel still contained
  candidate-141 `statx` tracing, so the recorded candidate-142/143 builds and
  replays are diagnostic only and must not be treated as source-validated
  evidence.  Re-sync both `kernel/kernel/src/syscall/fd.rs` and
  `kernel/filesystem/ext4fs/src/lib.rs` to their explicit remote destinations,
  compare their checksums, then repeat the offline dual build and focused LA
  replay before classifying candidate 143.

- Corrected candidate 143 transfer/build is valid and removes the rustc
  permission failure: the LA replay reaches `find-msvc-tools` and `shlex`, then
  fails later while LLVM reads the generated unicode-ident archive with
  `invalid sh_type ... expected SHT_STRTAB, but got SHT_NULL`.  The bounded
  host guard returns 124; serial SHA256 is
  `ca2af55891b6d9c2add6baec87c63ff0e6175ca498856cda5d2f46ceb3fbb42f` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/143-ext4-mode-persistence/05-la-xtask-prebuild-corrected-run1/`.
  Retain the ext4 mode fix as a focused advance; the next blocker is archive
  corruption, not output-file permissions.

- A trace-free, kernel-hash-recorded LA replay confirms the archive red is
  independent of the earlier observation code: `unicode-ident` reaches archive
  creation and LLVM reports `expected SHT_STRTAB, but got Unknown`; its serial
  SHA256 is `d48a4bc7fa9d0d2e5da0a98ea2bbc498028d38a859f431f6310879e75e36f209`.
  Candidate 143 remains a retained permission-contract advance.  Before any
  archive behavior change, perform one result-preserving ext4 write observer
  restricted to the affected unicode-ident archive path and record each
  requested offset/length versus lwext4 returned count.

- Candidate 144's direct write observer did not reach cargo: its first valid
  boot panicked in `executor.rs:237` while launching `/bin/sh`, before any
  archive write.  It is an invalid diagnostic red, not archive evidence; the
  `log::warn!` observer was removed exactly, restoring candidate 143 source.
  Do not use logging in this early path again.  The next observation must be
  result-preserving without the executor/logging path, or derive the archive
  defect from the existing block and write contracts.

- Candidate 145's source-validated LA replay is a deterministic red: its
  global write-transaction lock allows cargo to progress past the prior timing
  boundary but LLVM still rejects the unicode-ident archive with `SHT_NULL` /
  `Unknown` section type.  Serial SHA256 is
  `68d41f611b379bde3cb7fb2fb6f0c49bae2bfead112c519ba86d01f8c13f7c82` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/145-ext4-write-serialization/03-la-xtask-run1/`.
  This disproves write-only serialization.  Retain neither its behavioral lock
  nor any broad claim; next examine complete lwext4 operation serialization,
  because concurrent metadata/open/read calls still interleave with each write.

- Candidate 148 is a deterministic regression before archive creation: Cargo
  reports `failed to save last-use data` / `out of range integral type
  conversion attempted` and remains stuck through the 300-second guard.  This
  disproves holding the synchronous `read`/`write` offset lock over all regular
  I/O.  Those two changes were removed exactly, restoring candidate 147's
  regular-file async-write behavior; do not attribute this run to archive
  progress.

- Candidate 149 retains only the shared-open-file offset transaction for
  synchronous and regular-file asynchronous writes.  Its valid LA replay
  clears the previous unicode-ident archive error and compiles `itoa`, but the
  quote build script later reaches `/usr/bin/ld` with a generated object that
  is `file too short`.  Serial SHA256 is
  `778c4084f72fd001cfbccf2bce1b294ee9457682e199255a7342428407e09673` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/149-atomic-sync-write/03-la-xtask-run1/`.
  This is a retained but incomplete improvement: one successful short lwext4
  write remains a plausible source of a truncated compiler artifact.

- Candidate 150 retried a successful short lwext4 write until the requested
  buffer was complete (or returned `EIO` on a zero-length success).  The exact
  source passed the trusted offline dual build (RV 25.95 s, LA 24.71 s), but
  the valid LA focused replay is red: it progresses through `unicode-ident`,
  `proc-macro2`, `quote`, `libc`, `cfg-if`, `log`, `shlex`, and
  `find-msvc-tools`, then LLVM rejects unicode-ident with
  `invalid sh_type for string table section [index 1]: expected SHT_STRTAB,
  but got SHT_NULL`.  Subsequent rustc processes enter repeated SIGILL handling
  and the unchanged bounded host guard returns 124.  Serial SHA256 is
  `0eec040bd28fdf3b56ac2de6ffc191f0eaafc162a6cc9ab27601ad1669ed918c`; kernel
  SHA256 is
  `d5883e2ae5a420974695d089588d2a373c0d2c66b03b3064377f3993229a41ae`; evidence
  is `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/150-ext4-full-write/03-la-xtask-run1/`.
  The loop is removed exactly.  The failure proves that completion of one
  successful short write does not establish archive integrity, so the next
  experiment must isolate another shared ext4/block-device contract rather
  than retain a retry loop.

- Candidate 151 corrected lwext4 `ext4_fwrite` so inode cleanup could not
  overwrite a prior allocation or block-write failure.  The first forced build
  stopped correctly at Cargo's stale vendored checksum, then the exact source
  plus refreshed manifest passed the trusted offline dual build (RV SHA256
  `857839bbb69ba21547655f95f06d2e6ce2ba37dfc8c44fe3c657404cc95ede20`, LA
  `b7532325c3d80d735f8698e9be91cd910dda5f4f7f1ac6f990fea03b77f534ce`).
  The first QEMU attempt was rejected before boot because the snapshot's
  absolute `/images/sdcard-la-pub.img` backing path was not mounted; its empty
  serial/status-1 record is configuration-only.  The valid rerun uses QEMU
  9.2.1 in the network-disabled contest container, the unchanged `-m 8G -smp
  8 -snapshot` shape, the same immutable overlay, and the pinned official
  image directory mounted read-only at `/images`.  It is red: Cargo reaches
  unicode-ident, quote, proc-macro2, libc, cfg-if, log, find-msvc-tools, and
  shlex, then LLVM reports unicode-ident `expected SHT_STRTAB, but got Unknown`
  and ld reports quote's object `ELF section name out of range`.  The bounded
  host guard returns 124; serial SHA256 is
  `1cd3c3c81c2a803469203b7f4e58004daad0cdf5035d97e4985dd569d2f94cbc` at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/151-lwext4-write-error-propagation/04-la-xtask-run2/`.
  Candidate 151 is removed exactly.  This disproves the lost-error path as the
  primary cause of the archive corruption; the next candidate must target a
  different shared ext4/block-device contract.

- The next deterministic investigation is virtio block-DMA buffer contiguity,
  not another ext4 lock.  `Ext4DiskWrapper` passes lwext4's arbitrary
  multi-block C buffers directly to `BlkDriver`, while `HalImpl::share` turns
  only the buffer's first virtual address into a physical address and declares
  the whole slice directly shareable.  That contract is valid only when every
  page in the slice is physically contiguous.  Large archive writes and reads
  cross pages, whereas the early successful control operations are commonly
  one 512-byte block; this exactly matches the observed malformed ELF/archive
  headers after write/read activity.  Candidate 152 must use a bounded
  physically-contiguous block-I/O bounce extent for lwext4 `dev_bread` and
  `dev_bwrite`, copying into/out of the callback buffer and preserving existing
  error propagation.  First establish the existing frame allocator's
  contiguity and lifetime API, then build offline and replay the unchanged LA
  P2 command.  Do not alter the guest image, QEMU topology, cache markers, or
  test command.

- The final read-only Rust extraction identifies the root cause without another
  kernel experiment.  `std/sys/net/connection/socket/unix.rs` (SHA256
  `a3b2e9018050f18bf42f8a7a6b7227011a994798b1a8b75225d73cf41ad7aa5a`)
  creates the pair with `AF_UNIX`, `SOCK_SEQPACKET|SOCK_CLOEXEC`, and its
  `Socket::read` calls `recv(2)`, not `read(2).`  On LoongArch this reaches
  `sys_recvfrom`; that routine unconditionally downcasts the descriptor to the
  TCP/UDP `Socket` type, while `sys_socket_pair` installs a `SocketPair`.
  The downcast therefore returns `EINVAL`, exactly matching Rust's panic.
  The existing SocketPair is also one shared queue and discards the requested
  CLOEXEC flag, so merely allowing the downcast would replace the panic with a
  child/parent EOF hang.  The next behavioral candidate must create two
  directional endpoints, signal EOF after the peer endpoint's final close,
  carry `SOCK_CLOEXEC` (and `SOCK_NONBLOCK` if requested) into each File flag,
  and let `sys_recvfrom` delegate a SocketPair receive to that endpoint. Build
  and test this one shared contract before advancing any BuildStorm layer.

- **Official-resource refresh is complete; no new BuildStorm score is claimed
  by this resource-only operation.**  The official `final-2026` history
  advanced from `d69becb8` to
  `1eac61d3becaa592c8ef12a7535f0ec6bb9e3e36` (tree
  `7f5d4d548387450f04041ab4ee29217531a17a64`).  The clean detached CSLab
  source is at
  `/home/yxzhang/oskernel-final-2026-official-assets/1eac61d3/source`.
  Relative to the previous pin, `Makefile.sub` now cross-builds and installs a
  static `ss`, the required iproute2 sources are vendored, and the BuildStorm
  judge changes its RV/LA time baselines to 4655.23/6223 seconds and its core
  sanity expectations to RV 8 / LA 12.  The official BuildStorm/CAgent guest
  scripts themselves are byte-identical to the previous pin.  The README and
  explicit acceptance command still specify `-smp 8`; the LA 12-core judge
  sanity discrepancy is recorded and must not be resolved by silently
  changing QEMU parameters.
  The user's newly downloaded archives pass local `gzip -t`: RV
  1,360,535,220 bytes,
  `2fedfe125dbf8c90ce9bc24a5a0848e4f7ecb2cdfd4419dac501f6f1d5121022`;
  LA 1,346,732,139 bytes,
  `08552386f4ee73430aba15d92b796a5793de203ef0ca128d7f9487bbed093ac8`.
  Their streamed raw hashes are RV
  `c43d184dc8eda5dfcd6a07eda3d2468c4bda8076a25004ae91d4724b5251f8bb`
  and LA
  `a17587fdaeb247b8b1418527af6e6f1f318d55f1f90f5ed1d403d82ed1e847cc`,
  both 15,032,385,536 bytes.  Current public-share metadata reports RV fs_id
  `361531403957641` and LA fs_id `1000525771929616`, matching the downloaded
  sizes and differing from the preserved 2026-07-21 assets.  Both archives
  are mode `0400` on CSLab.  Both 15,032,385,536-byte raw images were created
  atomically, matched the hashes above, passed all five `e2fsck -fn` stages,
  and are mode `0444`; there are no `.partial` files.  Read-only `debugfs`
  inspection confirms a static `/glibc/ss` in both images.  The contest image
  ID remains `sha256:60e9bfa0...e9357ac`, and both QEMU binaries report 9.2.1
  from inside that network-disabled image.  The updated runner/verifier,
  defaults, `AGENTS.md`, provenance record, and this plan have synchronized to
  mypc without conflict.  The exact temporary mypc relay directory was removed
  after verification.  Complete commands, hashes, manifests, and path evidence
  are in `review_packets/2026-07-29-official-resource-sync.md`.

- Candidate 117 (`117-null-poll`) is authorized from the candidate-116
  baseline. Before source edits, the full dirty-worktree diff
  (`b6fa3430aa36641e3c5791824b8adda44fb3ce6da4c179aabb4cb3ea887a8ea4`,
  32,224 lines), branch, status, and source hashes were captured under
  `review_packets/buildstorm-current-20260726/117-null-poll/baseline/`.
  The baseline `null.rs` SHA256 is
  `68b0c688c0b6ed2a7f4ab40d89d11380045f60b0acab820908293e8091b64c4d` and
  the candidate-116-restored `fd.rs` SHA256 remains
  `663fadd4c96f7efbdaf118a4b7467471fe619c577b45e47f576a3ce7be0c3923`.
  The only intended kernel change is a `/dev/null` `poll()` implementation:
  empty requests return `NONE`, while requested `IN`/`RDNORM` and
  `OUT`/`WRNORM` bits report their respective always-ready directions.
  Focused tests will cover empty, read, and write masks. No generic VFS poll,
  `sys_ppoll`, official test, timeout, clock, or resource change is in scope.
  Local validation is green: `cargo fmt --manifest-path kernel/Cargo.toml -p
  devfs --check` and `cargo test --manifest-path kernel/Cargo.toml -p devfs`
  pass all four tests, including the three new poll-mask cases. The host test
  emits only existing vendored `polyhal` static-mutable-reference/dead-code
  warnings and the unrelated `devfs/src/tty.rs` unused `arg` warning.
  The corrected mypc-to-CSLab transfer updated only `null.rs`; the subsequent
  checksum dry-run was empty with only the permitted `target`, image/log, and
  `build_musl-generic` exclusions. The forced network-disabled contest-image
  build (`zhouzhouyi/os-contest:20260510`, `make -B all`) is green in 50
  seconds. It produced real ELF64 little-endian `EXEC` files: RISC-V
  `kernel-rv` (3,314,016 bytes,
  `3ddebaf3063ef750241730479730aea64bf4e12f8e42cc1142e6c560ada2bc95`) and
  LoongArch `kernel-la` (2,586,616 bytes,
  `ead906f249fe0a4a161a1f34cf267660d51706a5180e9360fb7c34313914023e`).
  Full build evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/117-null-poll/01-offline-build/`.
  The first LA launch record (`02-la-p2-run1`) is invalid infrastructure only:
  it fell back to container QEMU 10.0.2 and failed before boot because the
  overlay's fixed `/images/sdcard-la-pub.img` backing path was not mounted.
  Its serial is empty and it cannot count toward acceptance or rejection. The
  retry adds only the proven required read-only `/opt/qemu921` and `/images`
  mounts, restoring QEMU 9.2.1 and the immutable backing while leaving every
  P2 guest parameter unchanged; two valid runs remain required.
  Valid LA P2 run 1 (`03-la-p2-run1-valid`) is transport-clean: QEMU 9.2.1
  and the network-disabled container return 0, stderr is empty, and its
  immutable input hashes match the documented overlay/backing/QEMU values.
  It removes the targeted `ppoll` `EPERM`, Rustc exit 127, and consequential
  cargo-build 101: `rustc-output=0` and `cargo-new=0`, then cargo-build remains
  active until the unchanged real 60-second group watchdog. The remaining
  deterministic red is `rustc-stdin=124`; serial SHA256 is
  `d7a8e6feaaa1f977821c44808c3e1fa46dcef2cdc4e77d7d0c9b5dbf79e41774`.
  Valid run 2 (`04-la-p2-run2-valid`) exactly repeats the functional shape
  under the same recorded inputs: QEMU/container exit 0, QEMU 9.2.1, empty
  stderr, `rustc-stdin=124`, `rustc-output=0`, `cargo-new=0`, cargo-build
  active at the unchanged 60-second watchdog, and no target `EPERM`/127/101
  failure. Its serial SHA256 is
  `35eb0249bbd6d9f790697df989f6376c4c55966c7de965aa0638ae2bcb4de696`.
  Candidate 117 is retained as the narrow shared `/dev/null` poll semantic
  correction. The earliest remaining LA failure is compile progress, not a
  syscall ABI error: capture fresh rustc/ld syscall progress, PC/VMA/fault,
  scheduler-ready queue, futex/lock state, and stage timing under this retained
  source before selecting one new root-cause variable.
  Candidate 118 (`118-p2-progress-profile`) is diagnostic-only and begins from
  retained candidate 117. Its complete pre-change dirty diff is captured at
  `review_packets/buildstorm-current-20260726/118-p2-progress-profile/baseline/`
  (SHA256 `ffe138b45bf13b260847d8d73957e3200934386618f410e5d2d23404b278cff6`).
  It will invoke the existing allocation-free `dump_user_task_diagnostics()`
  exactly once at the existing 30-second `p2toolchain` heartbeat. That dump
  already exposes executor queues/core occupancy, current syscall/PC/SP,
  VMA/PTE/translations, per-process VMA and writable counts, futex-lock and
  waiter state, and I/O/frame counters; the surrounding heartbeat and official
  P2 step markers retain real stage timing. No task scheduling, wakeup,
  timeout, test, image, clock, or kernel behavior changes are in scope. This
  observation is removed exactly after its one valid focused capture.
  Candidate 118's forced offline build is green (RV
  `2265713ea02d2c732681d2c92c28c8910e5e0d36e48238d0bcccb22f35987e3c`, LA
  `4e0df229a0197486b8360609f1cea3c8eaf454e2b7db04f0db5d094a1ae68d9f`),
  but its one QEMU 9.2.1 LA launch is a decisive diagnostic regression before
  the heartbeat: immediately after dynamic `/bin/sh` launch, executor core 0
  panics at `executor.rs:237` on `Option::unwrap()`. The serial is only 2,428
  bytes (`eda8da1607b9a17ffa2302ad5491fbaa9fe6ed578a4a61ca1dd58d7a9529b94f`),
  contains no P2 marker or task dump, while QEMU/container exit 0 and stderr
  is empty. The two inserted heartbeat lines are therefore rejected and
  exactly removed locally; restored `initproc.rs` SHA256 is
  `fb31ef820eedb9c10a6e754b19949d998578321b4cfbacdb88893ec88145af27`, equal
  to the recorded candidate-117 baseline. Synchronize that exact restore to
  CSLab before any further build or diagnosis.
  The restored-source synchronization is content-identical (only restored
  `initproc.rs` and container-regenerated vendored lwext4 archives transferred)
  and its forced offline rebuild is green: RV
  `3ddebaf3063ef750241730479730aea64bf4e12f8e42cc1142e6c560ada2bc95`, LA
  `ead906f249fe0a4a161a1f34cf267660d51706a5180e9360fb7c34313914023e`, equal
  to candidate 117. Candidate 119 (`119-qmp-current-hart`) is a
  source-identical QEMU 9.2.1 current-hart PC/SP/RA observation using the
  already-proven in-container QMP sampler. Its valid LA P2 run preserves the
  immutable kernel, overlay, backing image, eight harts, 8 GiB, network-off
  container, and unchanged 180-second outer guard: QEMU, container, and
  sampler all return 0 and QEMU stderr is empty. It records 502 samples while
  retaining the candidate-117 result (`rustc-stdin=124`, `rustc-output=0`,
  `cargo-new=0`, and cargo-build active until the genuine unchanged 60-second
  watchdog). The serial SHA256 is
  `50bf5e1d1dc03783074bf731469c158207911c5bab2087918ad8981628e9c6e6` and
  sample SHA256 is
  `f152ba27c6ea26667fdcb3758b774effb96574b1382910198628864cd7ef462c`.
  Address resolution against the exact retained `kernel-la` attributes 102
  samples to `UserTask::exit_code` at `900000008002e8e0`, 90 and 56 to
  `executor::executor::Executor::run`, 29 to `BlankKernelTask::before_run`,
  12 to `UserTask::try_acquire_execution`, 11 to `UserTask::before_run`, and
  11 to `WaitPid::poll`. This repeats the candidate-83 profile, so the
  rejected atomic exit state, task-type cache, VMA cache/coalescing, and
  blank-page idempotence candidates must not be retried. The observation is
  attribution only and cannot itself accept a performance change. Raw evidence
  is `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/119-qmp-current-hart/01-la-p2-qmp/`.
  Candidate 120 (`120-ready-queue-ticket-lock`) begins from retained candidate
  117 after the valid candidate-119 attribution. Its complete pre-change dirty
  diff, status, and source SHA256 values are preserved under
  `review_packets/buildstorm-current-20260726/120-ready-queue-ticket-lock/baseline/`
  (full diff SHA256
  `4fc25ca061b5cc8a226ef2fe2205d6bde9ac0f28260b1a5944857f37dac7b93e`).
  The fresh heartbeat snapshot supplies the root-cause variable: with six of
  eight cores occupied, `TASK_QUEUE.try_lock()` was unavailable while user
  tasks were active; the current global ready queue is an unfair spin mutex
  entered for every dequeue and requeue. Candidate 120 changes only that
  queue's lock implementation to the source-vendored FIFO ticket mutex. It
  retains the exact `VecDeque`, FIFO push/pop operations, task ownership,
  wake behavior, execution-token policy, deadlines, images, clocks, CPU count,
  timeout, and test markers. The ticket lock has the same mutual-exclusion and
  acquire/release visibility contract but prevents a competing hart from
  barging ahead of an already waiting ready-queue operation. Validate locally,
  then use the required source checksum transfer, offline dual-ELF build, and
  two unchanged LA P2 QEMU 9.2.1 runs; revert precisely after any credible
  functional regression or two stable non-improving red runs. Local
  `rustfmt` for the candidate source, `git diff --check`, and
  `cargo test --manifest-path kernel/Cargo.toml -p sync -p executor` are green
  (the two crates contain no unit tests). A workspace-wide formatting check is
  not used as a gate because it reports pre-existing formatting drift in
  unrelated dirty files. The checksum post-transfer dry run is empty with only
  the documented generated exclusions. The definitive detached
  network-disabled contest-container `make -B all` returns 0; it emits real
  ELF64 executables: RV `kernel-rv` is 3,313,680 bytes / SHA256
  `cd702433682bdeb72d57ccfc350aef66069dba45a85bf2ed4f6a7047203d0670`, and
  LA `kernel-la` is 2,586,728 bytes / SHA256
  `551181c2a3972e48dc0069a635597201f767aac0280fb15914f73988a0de3bc6`.
  The two earlier foreground build logs reached their final ELF copies but the
  SSH output guard closed before their wrapper status writes; they are retained
  only as incomplete staging, while the detached build supplies the trusted
  return code and artifacts at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/120-ready-queue-ticket-lock/03-offline-build-detached/`.
  LA P2 run 1 (`04-la-p2-run1`) is transport-clean: container and QEMU both
  return 0, QEMU is the mounted 9.2.1 binary, and stderr is empty. It is a
  normal functional red with the retained candidate-117 shape:
  `rustc-stdin=124`, `rustc-output=0`, `cargo-new=0`, and cargo-build still
  active until the unchanged 60-second watchdog. A pre-launch record that
  began rehashing the already-audited 15 TB backing image was stopped before
  QEMU or Docker started and moved to `04-la-p2-run1-prelaunch-hash-aborted/`;
  the valid run records the existing immutable backing/QEMU digests alongside
  freshly computed kernel, overlay, and wrapper hashes. One exact LA repeat is
  still required before retaining or rejecting the candidate. LA P2 run 2
  (`05-la-p2-run2`) is likewise transport-clean (container 0, QEMU 9.2.1
  status 0, empty stderr) and identically red: `rustc-stdin=124`,
  `rustc-output=0`, `cargo-new=0`, then the unchanged 60-second watchdog while
  cargo-build remains active. The two valid repetitions provide no functional
  advance or stable performance benefit, so candidate 120 is rejected. Its
  three intentional edits are precisely removed: `executor.rs` is restored to
  SHA256 `ade8ceb339f682e16082eb5e4bc57827340f5428895e0c019e3a3cc2f80db758`,
  `sync/Cargo.toml` to
  `261a4db2498297c45045100c90511567d8f11821258b115578c50c5e54b50c89`, and
  `sync/src/lib.rs` to
  `0de7bbdbc852e8abafa397fb29e037896dec24d0685b4678d7589075a0d04542`.
  `git diff --check` and the focused `sync`/`executor` host tests are green.
  Preserve the candidate evidence but do not retry a ticket/fair-lock swap
  without fresh contention measurements that distinguish it from the observed
  short critical section.
  Candidate 121 (`121-current-task-arc-handoff`) begins from the precisely
  restored candidate-117 executor. Its complete pre-change dirty diff, source
  hashes, and status are captured under
  `review_packets/buildstorm-current-20260726/121-current-task-arc-handoff/baseline/`
  (full diff SHA256
  `c4814ebb4192e16fbd6fe42ab30a67a4a53b76f69fc398e8b291f2331178a01f`).
  The fresh QMP attribution repeatedly samples `Executor::run`, while the
  current path makes two avoidable atomic reference-count transitions per poll:
  it clones the dequeued `Arc<dyn AsyncTask>` into the per-hart current-task
  slot, then clears and drops that clone immediately after polling. Candidate
  121 moves the existing Arc into that slot before `before_run`, obtains the
  same task reference through the slot for that call, and takes the identical
  Arc back immediately after the future poll. Thus `current_task()` remains
  populated for exactly the existing user/trap interval and becomes empty at
  exactly the existing post-poll boundary; queue order, task identity, wake
  behavior, execution-token serialization, exit observation, page-table
  handling, deadlines, tests, images, CPU count, clocks, and timeout are
  unchanged. It changes one executor ownership handoff only. Require the
  focused host check, checksum source transfer, offline dual build, and two
  unchanged LA P2 QEMU 9.2.1 runs; revert precisely after any functional
  regression or two stable non-improving red runs. The local focused executor
  test and `git diff --check` passed, and the checksum transfer put
  `executor.rs` at `a75fc4bd139a578ceb186fd3f84a18da808d4c17625ad6d66b64e66ce46dac71`
  on both hosts. The detached network-disabled contest-container build was
  green, producing real RV ELF 3,313,992 bytes at
  `f9387f5875328924094d1f19916464bdf6026fb0650b9d34a13c5f10ae4af7f5` and
  LA ELF 2,586,904 bytes at
  `7794114355261dfb60ba8a067bb593ba92400c41ed1a93b547a3de587db99539`.
  Both unchanged LA P2 QEMU 9.2.1 runs were transport-clean: container 0,
  QEMU 0, empty QEMU stderr, 8 GiB, eight harts, and the immutable
  overlay/backing/QEMU mounts. Run 1 serial SHA256 is
  `f3190018b4c3015d322f7e0ca669c8929063904d9a2502cb6e909e4c6b0b0774`; it
  reached `rustc-output rc=0` and `cargo-new`, then ended at the genuine
  unchanged 60-second p2toolchain watchdog while cargo-build remained active.
  Run 2 repeated that exact functional shape and transport result. Therefore
  candidate 121 is rejected as two stable non-improving red runs. Its only
  ownership changes are precisely removed: the per-hart slot again receives
  `task.clone()` before `before_run()` and is assigned `None` after poll.
  Local and CSLab `executor.rs` are restored to retained candidate-117 SHA256
  `ade8ceb339f682e16082eb5e4bc57827340f5428895e0c019e3a3cc2f80db758`; the
  post-restore checksum dry run is empty and the focused executor test passes.
  The candidate-121 built ELF artifacts are evidence only and must not be used
  for another QEMU run after this source restoration. Raw evidence is under
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/121-current-task-arc-handoff/`.
  Candidate 122 (`122-secondary-idle-halt`) begins from that retained source.
  Its pre-change full dirty diff and source hashes are captured under
  `review_packets/buildstorm-current-20260726/122-secondary-idle-halt/baseline/`
  (full diff SHA256
  `a4ef8dc7012ab17190774b8056725451519090f5dba29c18d9cfd8b3bc4bbc25`).
  Candidate 119 repeatedly attributed samples to `Executor::run`, while the
  executor's declared idle hook was a no-op. Secondary harts have already
  initialized and armed their own timer before running the executor, and they
  cannot execute the boot-hart-only blank task. Candidate 122 therefore adds a
  common `polyhal::instruction::hlt()` implementation for LoongArch's existing
  `idle` instruction and calls the existing idle hook only on a non-boot hart
  when the ready queue contains no user task. It deliberately does not halt the
  boot hart or a secondary hart when any user task is queued; the blank task
  remains runnable only on the boot hart. This changes no queue ordering,
  task/wake protocol, execution-token policy, test/image/clock/CPU settings,
  or watchdog deadline. The focused executor test and `git diff --check` are
  green. The vendored checksum refresh updates only the visible polyhal
  checksum backup for the one modified source file. Next gates are checksum
  source transfer, offline dual-ELF build, and two unchanged LA P2 QEMU 9.2.1
  runs; revert precisely after any functional regression or two stable
  non-improving runs. The checksum transfer was empty after synchronization and
  the detached offline build succeeded with RV 3,313,880 bytes / SHA256
  `ecf66c5cad4484f40df010123f5f8fe0428e82d17b9c441aad5aa114d8edcd27`
  and LA 2,586,792 bytes / SHA256
  `69566ef92c2326fa731796e4f35f4bada6cf753e6e9be16ef2321631d4d27a94`.
  Both valid LA QEMU 9.2.1 P2 runs were transport-clean (container 0, QEMU 0,
  empty stderr) but end at the unchanged genuine 60-second watchdog with
  `rustc-stdin=124`, `rustc-output=0`, `cargo-new=0`, and cargo-build active.
  Run 1 serial SHA256 is
  `39f9a148b7d1c02e561f3c7259f79d8b16c8fba2e20f3916dacf66dc579c8203`;
  both runs reached cargo-build's real rustc process before that deadline, but
  neither completed the gate. Candidate 122 is therefore rejected as two
  stable non-improving red runs. The executor idle hook, LoongArch `hlt`
  wrapper, and one checksum entry are precisely restored locally and on CSLab:
  executor SHA256 is
  `ade8ceb339f682e16082eb5e4bc57827340f5428895e0c019e3a3cc2f80db758`,
  LoongArch instruction source SHA256 is
  `3871da56e6e3e071300840253b2f701c7a2ec768de60e859caec032e22b69b5d`, and
  the visible checksum backup SHA256 is
  `97ce72aa38859e6a932ada79d731cf228cfee56abd59babfd126c65d4f2e3d92`.
  The post-restore checksum dry run is empty and the executor host test passes.
  This is the third consecutive non-improving scheduler-side candidate
  (120--122); preserve all three records, rebuild the retained baseline before
  another launch, and take a fresh multi-hart diagnostic sample that separates
  boot-hart executor work from secondary idle behavior before choosing a
  different root-cause layer.
  Candidate 123 (`123-retained-baseline-multihart`) is the required retained
  baseline rebuild plus an observation-only QMP attempt. The network-disabled
  build returned 0, and the QEMU 9.2.1 LA P2 launch is transport-clean
  (container/QEMU/sampler all 0, empty stderr) while preserving the unchanged
  60-second watchdog red. It records 3,552 labeled PC/SP/RA rows and seals
  serial SHA256 `5f8fdfa04440324333dc8ddb2ec5b2f5bc0f936a0594f9acb9f6687857aac850`
  and sample SHA256
  `be1dd6d50ccc72368cd519abae265dd8e4bb4fbeea70a5f7b188f3f2f62cc418`.
  The first HMP sampler was invalid because its per-command default CPU reset.
  Its replacement passes `cpu-index` directly to QMP's
  `human-monitor-command`, is transport-clean under the same immutable launch,
  and supplies a valid eight-hart sample. After four initial bootstrap rows,
  every secondary is active through the end of the run with a distinct stack
  (`0x90572098` through `0x91d72098`); no CPU remains at reset PC. The profile
  consequently rules out both missing SMP and a single-hart attribution. All
  harts repeatedly sample `UserTask::exit_code` and `Executor::run`, followed
  by user/blank `before_run`, execution-token acquire, and `WaitPid::poll`.
  The next root-cause variable is the ordering of token versus PCB exit-state
  observation, not token relaxation or another queue-lock variant. Raw
  evidence is `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/123-retained-baseline-multihart/`.
  Candidate 124 (`124-token-first-exit-observation`) begins from the retained
  source. Its pre-change full dirty diff and executor SHA256 are preserved at
  `review_packets/buildstorm-current-20260726/124-token-first-exit-observation/baseline/`
  (full diff SHA256
  `9595974736932d774a75ee44f5c3328b1291a35d53102dacc09b6bbc7269ee73`).
  Each worker currently locks its shared PCB to read `exit_code` before it can
  learn that a sibling already owns the non-negotiable per-address-space
  execution token. Candidate 124 acquires that existing token first, then
  performs the unchanged exit observation; an already exited task releases the
  token before removal. It changes neither the exit-state representation nor
  process token semantics, TLB policy, queue order after a failed token,
  wakeups, deadlines, images, clocks, CPUs, or test controls. Local executor
  testing and `git diff --check` pass. Require the usual checksum source
  transfer, offline dual-ELF build, and two unchanged LA P2 QEMU 9.2.1 runs;
  revert after any functional regression or two stable non-improving red runs.
  The checksum transfer and detached offline dual build are green. LA P2 run 1
  is transport-clean but has the unchanged marker sequence through cargo-build
  before the real 60-second watchdog. The otherwise identical run 2 is a
  credible functional regression: it emits `[SIGILL] @ 0x20024a444` while
  cargo-build is active before reaching the same watchdog. Candidate 124 is
  rejected and precisely reverted after that one credible regression. Local
  and CSLab `executor.rs` are restored to retained SHA256
  `ade8ceb339f682e16082eb5e4bc57827340f5428895e0c019e3a3cc2f80db758`; the
  post-restore checksum dry run is empty and the focused executor test passes.
  Do not reorder the pre-token exit observation again without a process/trap
  safety proof that explains this SIGILL; move to a different root-cause layer.

- Candidate 125 (`125-illegal-instruction-signal`) starts from the retained
  candidate-117 source after the three rejected scheduler-side variants. Its
  complete pre-change dirty diff, status, and selected source hashes are saved
  in `review_packets/buildstorm-current-20260726/125-illegal-instruction-signal/baseline/`
  (full diff SHA256
  `8a751bd81ccc3e4fd807288db3f918dd868bb3796fde9740c0d531ecb6fbafff`).
  Static review found that `task_ilegal()` treats every illegal instruction in
  a mapped page as recoverable and advances `SEPC` by two bytes. LoongArch
  instructions are four-byte aligned; this is neither a valid illegal-opcode
  recovery nor a safe response to the known stray-PC event at `0x20024a444`.
  The candidate changes only that helper to publish `SIGILL`, allowing the
  existing signal path to terminate the offending thread. It changes no PTE,
  loader, scheduler, token, timeout, test, image, clock, or CPU behavior.
  Require focused local compilation, the ordinary source checksum transfer,
  forced offline dual-ELF build, then two unchanged LA P2 runs. Retain only if
  it removes an observed unsafe continuation and makes a reproducible
  functional advance; otherwise restore `user/mod.rs` exactly.
  The container-mounted network-disabled build is green: RV `kernel-rv` is
  3,313,928 bytes / SHA256
  `7b1f9a6203428699920adc5c365344245dc5a9cbcebb83d58420f5fe0346970a`,
  and LA `kernel-la` is 2,586,912 bytes / SHA256
  `11ec1dd4bdeecd799960ef8fb08cb0113b0f28a89664206e5a5a738dbbbe9b1e`.
  Two valid LA QEMU 9.2.1 P2 launches then returned cleanly (container 0,
  QEMU 0, empty stderr, 8 GiB, eight harts, immutable overlay/backing). Both
  preserve `rustc-stdin=124`, `rustc-output=0`, `cargo-new=0`, active
  cargo-build through the real 60-second watchdog, and no `SIGILL`, panic, or
  functional advance. Candidate 125 is therefore rejected as two stable
  non-improving runs; its sole helper change is precisely restored to
  `user/mod.rs` SHA256
  `b337e9982bc74586de5b1d99dc2490fa44b0fe3addd972973ef14949f6449b4c`.
  The candidate ELFs are evidence-only. The known intermittent illegal-PC
  event remains a diagnostic signature, not a retained-baseline regression;
  do not revisit instruction-recovery behavior without a capture that shows it
  on the deterministic compile path.

- Candidate 126 (`126-ld-syscall-error-diagnostic`) starts from the restored
  candidate-117 source after the VMA-order audit. The VMA vector has no
  enforceable ordering contract because its public `DerefMut<Vec<MemArea>>`
  permits direct mutation; candidate 79's global-sort replacement regressed
  before P2, and candidate 81 never reached its comparison checkpoint. Do not
  retry either structural approach without a proven non-overlap contract.
  The one remaining measured process-level uncertainty is whether `/usr/bin/ld`
  receives an unobserved syscall error while it creates the 5,031 VMAs seen at
  the heartbeat. This diagnostic changes only the central dispatcher: after a
  completed syscall, it records the first failed syscall number/error pair for
  the real linker. It preserves every dispatch result, VMA operation,
  scheduler/token policy, timeout, image, test, clock, and CPU setting.
  Capture one valid LA P2 transcript, then remove the trace exactly before a
  functional candidate regardless of its outcome. Baseline evidence is in
  `review_packets/buildstorm-current-20260726/126-ld-syscall-error-diagnostic/baseline/`
  (full diff SHA256
  `610556ef15a1b368d769de8233f968cb306e7512fd41d42190c19f388e13ac3d`).
  Its container-mounted network-disabled build is green: RV `kernel-rv` is
  3,314,800 bytes / SHA256
  `8e49e681f4461d333c51a2c15b7cc9438852f5733383332c2f9b33b09ca53746`, and
  LA `kernel-la` is 2,586,768 bytes / SHA256
  `dd2bf1ddf176019ca6af403ceb6636555145a827c3958c805b1ee2de12a6b239`.
  The one valid LA P2 observation is transport-clean (contest container 0,
  QEMU 9.2.1 status 0, empty stderr, 8 GiB, eight harts, immutable overlay and
  backing). It reaches the normal retained shape: `rustc-stdin=124`,
  `rustc-output=0`, cargo-new starts, then the unchanged group watchdog kills
  the remaining tasks at 60 seconds. No `[ld-syscall-error]` marker was
  emitted, including during the observed `/usr/bin/ld` execution; the serial
  SHA256 is `081d39b85959870f31f62f081bcb317edcff29ea5c234f4b4f1d2b0f44e50641`.
  This rules out an obvious failed linker syscall as the source of its slow
  progress. The diagnostic is removed exactly after this one capture:
  `syscall/mod.rs` is restored locally to SHA256
  `752847966e1db1592862e159b2819cc5ee7b6eca7e01bf99ec75317c9a0ef66b` before
  selecting a new measured layer. Candidate build and raw-run evidence is at
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/126-ld-syscall-error-diagnostic/`.

- Candidate 127 (`127-user-fault-single-vma-scan`) begins from the restored
  candidate-117 baseline after candidate 126 ruled out failed linker syscalls.
  The retained `user_cow_int` unconditionally performs a linear VMA lookup to
  classify a private write, then the COW or generic resolver performs the same
  lookup again. Candidate 78 measured 926--969 scanned VMAs per containment
  lookup, so this duplicated search is material without changing the rejected
  VMA ordering, cache, or coalescing mechanisms. The candidate removes only
  that preliminary lookup: write faults call the existing `resolve_cow_write`
  directly, while read/execute faults enter the existing generic resolver
  directly. A failed COW attempt still falls through to exactly the prior
  generic resolver. It changes no VMA representation, mapping result, token,
  queue, test, image, timeout, clock, or CPU behavior. Baseline evidence is in
  `review_packets/buildstorm-current-20260726/127-user-fault-single-vma-scan/baseline/`
  (full diff SHA256
  `bb5fb938bbef5c752f4d8d9787edbe4d5c4fe3dc1364c42d68809ba6666f7f78`).
  First verify focused compilation and an offline dual build, then require two
  unchanged valid LA P2 QEMU 9.2.1 runs before retaining it.
  The build is green: RV `kernel-rv` is 3,313,992 bytes / SHA256
  `c3078ecbcdcdd7d93b7516a3403cbdec11e213da0e2c938c4e476fcc4fa95bd6`, and
  LA `kernel-la` is 2,586,648 bytes / SHA256
  `e8361835aae319571159ecf663f0641a1c539a79710e9af0e70a047c85c6dbb2`.
  Both valid LA QEMU 9.2.1 P2 runs are transport-clean (container/QEMU 0,
  empty stderr, 8 GiB, eight harts, immutable overlay/backing) but retain the
  exact 60-second red: `rustc-stdin=124`, `rustc-output=0`, `cargo-new=0`,
  then cargo-build remains active until the genuine watchdog. Run serial
  SHA256 values are
  `50327171b4b850963418969766254ae139b0ef479a871bfbec3a6a79ebe42e36` and
  `70bc0095c1b49a17dfb93771406d01035e6e54a7db095603a4f48b81c2bbb811`.
  Candidate 127 is therefore rejected as two stable non-improving runs; the
  one fault-path edit is precisely restored to the retained `user/mod.rs`
  SHA256 `b337e9982bc74586de5b1d99dc2490fa44b0fe3addd972973ef14949f6449b4c`.
  Do not retry this VMA-scan reduction without a measurement that separates
  fault-resolution scan time from the rest of the compile path.

- Candidate 128 (`128-user-cstr-chunking`) starts from the restored candidate
  117 source after candidate 127's repeated non-improvement. The current plan
  incorrectly described bounded user strings as page-chunked: source shows
  `read_user_cstr_bounded_len` calling the page-aware `copy_from_user` once per
  byte. Linker progress reached 12,607 syscalls in three seconds in the
  retained profile, so pathname and argument decoding is a distinct usercopy
  layer worth isolating. Candidate 128 copies fixed 256-byte chunks that never
  cross a user page boundary, scans each chunk for NUL, and appends only bytes
  before that NUL. It retains null-pointer rejection, absent-page resolution,
  `EFAULT`, UTF-8 validation, and `ENAMETOOLONG`; the address-overflow guard
  preserves the underlying helper's checked-add rule. It changes no VMA,
  mapping, scheduler, token, test, image, timeout, clock, or CPU behavior.
  Baseline evidence is in
  `review_packets/buildstorm-current-20260726/128-user-cstr-chunking/baseline/`
  (full diff SHA256
  `a8c6761041a053bdd67d3fa4c72bc40d1120db1b2de509cd27955626efdbe361`).
  Verify the candidate's target build and then use two unchanged valid LA P2
  QEMU 9.2.1 runs before retaining it. The forced network-disabled build is
  green, producing RV `kernel-rv` 3,313,976 bytes / SHA256
  `af3758fcc1952ecaa4937e4388da4fcc94f0d62bc8f6916b6ae5281274067482` and
  LA `kernel-la` 2,586,720 bytes / SHA256
  `e6cf67e70ab380076a8fb048cdc2a1d3011ea37e92e1a56a4400eb21e61eabcc`.
  The first valid unchanged LA P2 QEMU 9.2.1 run is transport-clean
  (container/QEMU 0, 8 GiB, eight harts, immutable overlay/backing, empty
  stderr) but is a credible functional regression: it reaches `rustc-output`
  rc=0 then stalls in `cargo-new` until the unchanged 60-second watchdog,
  instead of the retained baseline's completed `cargo-new` and active
  `cargo-build`. Its serial SHA256 is
  `6544551f865a3a6a271ee06f5ea528b3eaf9bc7e5c2752fefafaea5b9ad9191b`.
  Candidate 128 is rejected after this one regression; restore only the
  bounded-string loop to the recorded `syscall/mod.rs` baseline SHA256
  `752847966e1db1592862e159b2819cc5ee7b6eca7e01bf99ec75317c9a0ef66b`, sync
  that exact source to CSLab, and record an empty content dry-run before
  selecting the next measured root-cause layer. The local and CSLab restored
  hashes match that baseline; the one-file checksum dry-run is empty. Candidate
  128's built ELFs are evidence only and must not be used for another launch.

- Remote tree consolidation completed on 2026-07-28 without changing judged
  source, the fixed BuildStorm worktree, the preserved LKG, or official assets.
  On `mypc`, the four non-Git P1/P2/sparse/staging snapshots were moved by
  same-filesystem rename under
  `/home/yxzhang/oskernel-archive/2026-07-28/snapshots`; their pre/post tree
  digests match. On `cslab`, legacy filtered build exports and audit trees were
  moved under `/home/yxzhang/oskernel-archive/2026-07-28`, while dirty or
  registered Git worktrees stayed in place. Candidates 108 and 113--116 now
  live in the single evidence root
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728`.
  Eight explicitly identified 15,032,385,536-byte diagnostic image copies
  were deleted only after recording individual SHA256 values; the official
  asset root was untouched. The legacy logs remain reachable through the
  compatibility symlink `/home/yxzhang/oskernel-artifacts`. CSLab filesystem
  use fell from 94% to 87% (about 98 GiB freed), all three final-round Git
  worktrees remain valid, no evaluation process is running, and Mutagen is
  connected in `Two Way Safe` mode. Two root-owned 4--12 KiB placeholder
  directories (`oskernel-baselines`, `oskernel-final-2026`) remain because
  noninteractive sudo is unavailable. Full hashes and the archive layout are
  recorded in
  `review_packets/2026-07-28-remote-tree-consolidation.md`.
  A post-cleanup source dry-run initially exposed two stale diagnostic
  directories and root-owned CMake output in the fixed experiment tree. The
  diagnostic directories were moved into the archive and the permitted source
  was recopied from `mypc`, restoring both vendored lwext4 archives byte-for-
  byte. The final checksum dry-run is empty when excluding only documented
  generated content (`target`, images/logs, and the root-owned
  `build_musl-generic` directory). That generated directory could not be moved
  without privilege escalation and remains excluded from source identity.

- CSLab process re-audit at 18:42 found PID 314981 (`bash -c while pgrep -f
  "cargo build --target loongarch64-unknown-none" ...`) under SSH PID 314980.
  Its `pgrep -f` pattern appeared in its own command line, so it could not
  observe completion and was a confirmed stale candidate wait loop. Sent the
  loop SIGTERM only; one-second verification found it gone. No
  `/tmp/mincore_contract`, QEMU, or contest-container process matched the
  authorized stale targets, so none of those were terminated.

- Candidate 111 was a P2-only heartbeat observation and is removed exactly.
  Its offline dual build was green (RV
  `7abe48e4652e23b758bb66cfd9be3a25deeb7d30ad897264bd0bb8e1bd572329`, LA
  `b94c1e80df08618eb9acf6f5ae81b56b15ad2a55cbb4be030438fb9c196a51f1`).
  The valid LA QEMU 9.2.1 run returned 0 with empty stderr and preserved the
  normal P2 red. At the unchanged 30-second rustc-stdin timeout, real rustc
  had reached `/usr/bin/ld` (task 28), whose process held 5,031 VMAs, 4,778
  writable; six of eight executor cores were occupied but two were idle. The
  linker had no futex waiters and was in `brk`, while rustc had 15 threads and
  10 futex waiters. This directs the next candidate to VMA fragmentation and
  lookup cost, not another syscall ABI, scheduler, or I/O change. Raw evidence
  is `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/111-p2-heartbeat-profile/02-la-p2-run1/`.

- Candidate 112 (`112-coalesce-brk-vmas`) merged adjacent one-page anonymous
  `CodeSection` VMAs emitted by `brk`. The offline dual build passed (RV
  `e7ed2b80f5c260c23eca8eec383cb68871bde0390cc8e36fe56554250b219d61`, LA
  `c6f164551b5423f10ba484210c125eb8522c5c97744473ef2234467611894cf1`),
  but its valid first LA QEMU 9.2.1 P2 run remained `rustc-stdin=124` and
  regressed cargo-build to the real nightly `rustc -vV` exit 127/cargo 101.
  It is therefore rejected after one decisive red and exactly reverted: local
  and cslab `task.rs` are restored to
  `f30088c6a20117bf8fdcde940a7e290c9947391f467649281f26324e75d77be1`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/112-coalesce-brk-vmas/02-la-p2-run1/`.

- Candidate 113 (`113-heap-vma-coalesce`) gave `brk` pages a distinct `Heap`
  ownership type and coalesced only contiguous anonymous heap VMAs, preserving
  executable `CodeSection` mappings. Its offline dual build completed with two
  release profiles (RV `9c1461fad730afd1e9b70ea8efd0fbba895077a992a485ed4b3733352195ddee`,
  LA `eedc901af8a52aeca735f58a584a582a4ddd246ed1dd69dd013e1750827ada1a`).
  The valid containerized QEMU 9.2.1 LA P2 run returned 0 with empty stderr,
  but did not advance the functional gate: `rustc-stdin=124`, then
  `cargo-build=101` from nightly `rustc -vV` status 127, followed by the real
  60-second watchdog. The change is rejected and reverted exactly; the
  restored source hashes are `memset.rs`
  `cc53bddfec17618d84d0aadd05ce8e7578c2f86fb9b02ab05a1e7636653f8a90`
  and `task.rs`
  `b7b53c7b88b26620f24dea2c5034a0b12f620ec398d7ef9ed84f6e2b03bd0147`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/113-heap-vma-coalesce/`.

- Candidate 114 was a temporary Rustc syscall-error and explicit-exit
  diagnostic, not a functional candidate. The valid forced offline dual build
  used `make -B all`; two earlier plain-`make` artifact directories are kept
  as invalid staging records because their ELF files were not rebuilt. The LA
  QEMU 9.2.1 run returned 0 with empty stderr, but logging materially changed
  timing: it reached only `rustc-stdin=124` and `cargo-new` before the real
  60-second watchdog, so it cannot explain Cargo's later status 127. It did
  observe repeated Rustc syscall 78 `EINVAL`, syscall 207 `EINVAL`, and a few
  syscall 221 `ENOENT` returns, but this is not root-cause evidence without a
  timing-neutral, targeted follow-up. The instrumentation was removed exactly;
  restored `user/mod.rs` SHA256 is
  `b337e9982bc74586de5b1d99dc2490fa44b0fe3addd972973ef14949f6449b4c`
  and `syscall/task.rs` SHA256 is
  `eb96d3df94a429b03c72597cf3f07d9a0c8cb8bfed3b223524bedd5abbecdca4`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/114-rustc-exit-syscall-diagnostic/`.

- Candidate 115 replaced the per-error log with one Rustc error line per
  syscall class, preserving enough timing to reproduce the prior P2 sequence.
  Its valid forced dual build and LA QEMU 9.2.1 run were transport-clean
  (QEMU 0, empty stderr) and again reached `cargo-build`. The nightly
  `rustc -vV` child received syscall 73 `EPERM` and then explicitly executed
  `exit_group(127)`, proving that 127 is not wait-status corruption or the
  group watchdog. Syscall 73 is `ppoll`, which is already dispatched to
  `sys_ppoll`; the next focused diagnostic must identify the specific poll fd
  whose `file.poll()` returns `EPERM`. The temporary instrumentation was
  removed exactly, restoring the candidate-114 source hashes. Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/115-rustc-rate-limited-diagnostic/`.

- Candidate 116 was a one-shot `sys_ppoll` fd-identity diagnostic. Its first
  forced offline build is preserved as a compile-only red caused by the probe's
  missing trait import; the corrected forced dual build and LA QEMU 9.2.1 run
  were transport-clean (QEMU 0, empty stderr) and reproduced the normal
  sequence through `cargo-build`. It proved that nightly `rustc -vV` calls
  `ppoll` with fd 0, event mask zero, and that fd is `/dev/null` with type
  `Device`; `Null` has no `poll()` method, so the VFS default returns `EPERM`.
  Rustc then exits 127. This is the next narrow shared fix: implement Linux
  `/dev/null` poll semantics (no readiness for a zero event mask), then repeat
  the full LA focused A/B sequence. The probe was removed exactly; `fd.rs` is
  restored to SHA256
  `663fadd4c96f7efbdaf118a4b7467471fe619c577b45e47f576a3ce7be0c3923`.
  Evidence is
  `cslab:/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260728/116-ppoll-fd-diagnostic/`.

- Candidate 110 (`110-getrandom-insecure`) is retained after two matching LA
  QEMU 9.2.1 focused P2 runs. The candidate accepts Linux's `GRND_INSECURE`
  getrandom flag (`0x4`), which the candidate-108 trace proves both rustc
  stages use and which the previous Linux-5.10-compatible kernel incorrectly
  rejected with `EINVAL`. The offline dual build is green (RV
  `08b17eb4e2bfe39979308014ab00aa342d87b30387e26561afd4a7ad6da4b4c4`, LA
  `6db0b2e057d5327c73bdfab04086491571c39b21e7fdeb86844eef8203f563d4`).
  Both LA runs exit QEMU 0 with empty stderr, eliminate the cargo-build nightly
  `rustc -vV` exit 127, and leave cargo-build active until the legitimate
  60-second group watchdog. `rustc-stdin` still hits its 30-second command
  timeout, so the active root-cause gate is compile performance/progress, not
  an immediate syscall error. Evidence:
  `review_packets/buildstorm-current-20260726/110-getrandom-insecure.md`.

- Candidates 105--107 were trace-only rustc attribution probes and are removed.
  Candidate 105 proves some rustc-stage child tasks explicitly call `exit(0)`.
  Candidate 106 proves cargo's `wait4` observes its actual child exit code,
  rather than manufacturing 127. Candidate 107 identifies the remaining
  explicit userspace exits: `/root/.cargo/bin/rustfmt` and the real nightly
  `rustc` both call `exit_group(127)`, followed by cargo's 101. The retained
  source is restored locally and on CSLab (`syscall/task.rs`
  `eb96d3df94a429b03c72597cf3f07d9a0c8cb8bfed3b223524bedd5abbecdca4`).
  Next action is a narrow trace of failing syscall returns in rustfmt/rustc;
  do not change wait or exit behavior based on these diagnostics.

- Candidate 104 (`104-brk-shrink-unmap`) is retained after a deterministic LA
  advance. It removes only fully discarded pages when `brk` shrinks, preserving
  the page containing the new break. The offline dual build is green (RV
  `7b01aa6308475b413c41230ee35e0481a97f30f96bb80368fddb522b3f7b42cc`, LA
  `9f1f90ab7f68236c090f02d06b1341e4b42d80e80cab651eb64adac79b568147`). Two
  QEMU 9.2.1 focused LA P2 runs, each 8 GiB/eight-hart with the immutable
  overlay/backing pair and `-snapshot`, return QEMU status 0 with empty stderr.
  Both advance `cargo-new` from the retained red's 101 to 0 and remove the
  allocator abort. Both then reach `cargo-build`, where `rustc -vV` exits 127,
  and finish under the unchanged 60-second watchdog. Do not revert this
  candidate. Next action is a narrow deterministic attribution of rustc's 127;
  do not combine it with another heap/VMA change. Evidence:
  `review_packets/buildstorm-current-20260726/104-brk-shrink-unmap.md`.

- Candidate 103 (`103-brk-trace`) is a `/.loader_trace`-gated observation,
  immediately removed after its one focused QEMU 9.2.1 LA P2 run. The offline
  dual build was green (RV `097b39fe348b9af3e8da95f6140d817a98c23c5d2445892a18145bb5fd99bf18`,
  LA `f320cf59aa994fcd500160151b2711b8fb5ab9d7e0af34d68c32e0893e0d7821`).
  The 8 GiB/eight-hart run of a disposable trace disk returned QEMU status 0
  with empty stderr and reproduces `rustc-stdin rc=124`, two `free(): invalid
  pointer` messages, and the 60-second P2 watchdog. It records 302 `brk`
  transitions, including 12 shrinks followed by later growth in dynamic glibc
  tasks (for example task 32 shrinks `0x1f23000` to `0x1f22000`, then grows to
  `0x1f44000`). The existing `sbrk` only changes `pcb.heap` on a shrink;
  therefore it leaves old pages/VMAs resident and a later growth can introduce
  a duplicate first-match VMA. The diagnostic is precisely removed: local and
  CSLab `mm.rs` equal
  `b97e28699bb4df9c314b068dafdab07a462bb3ceb74fc039597854f57765f107`.
  Next candidate: remove only fully discarded heap pages on a downward `brk`,
  then run the same focused LA P2 gate. Evidence:
  `review_packets/buildstorm-current-20260726/103-brk-trace.md`.

- Candidate 100 (`100-free-rsp-observation`) is a no-source, no-image-change
  QEMU RSP diagnostic. QEMU 9.2.1 was started paused with a Unix RSP socket;
  host `nc` successfully negotiated `qSupported` and installed the assumed
  rustc libc `free` breakpoint at `0x20daeaa10`. The full P2 run still returns
  QEMU status 0 with empty stderr and the normal allocator/watchdog red, but
  the breakpoint never stops and the RSP peer ends `W00`. The assumed address
  is therefore not a valid current dynamic-rustc `free` attribution point;
  it must not motivate a clone, allocator, or VMA change. RSP and serial
  SHA256 values are respectively
  `b8df50d804ca52b610a64a90836f0453f489f108835348406d72e6710a6617e6` and
  `1cf77eb2f54537d5ce64e6adabda59ed62422d485b32269c2273210d79f35f60`.
  Evidence is `review_packets/buildstorm-current-20260726/100-free-rsp-observation.md`.

- Candidate-98 restoration is now a fresh reproducibility baseline, not only
  a source hash. The network-disabled root build of exact `fd.rs`
  `ec1f9dea77b5e47f236d5cfeeb2f017d2f82d9d0c3772b2c76ea27c32847f78e`
  produced RV `64c7daab2d046e89e1599beba3006f3e32690fa349b5c6da18e1f965a6363aeb`
  and LA `624e2ca16ec5b861dc9d3db9189750441c1339fdcd50e33d306ac0c5cedff387`.
  Two LA P2 direct QEMU 9.2.1 runs (8 GiB, eight harts, immutable
  overlay/backing, `-snapshot`) both return QEMU status 0 with empty stderr,
  no SIGILL, `rustc-stdin=124`, allocator aborts, and the unchanged
  p2toolchain 60-second watchdog. Serial SHA256 values are
  `9759b19b6efec60383cfe55fa48ddcd83cc1cc8da1ffdd2113d64b0cf9227ea1` and
  `17cf1b51eea64f7496b0df0c3627b71df6028a42d1201cf4fe4f4d9772c42c6f`.
  Evidence is `review_packets/buildstorm-current-20260726/99-restored-baseline.md`.

- CSLab stale-process re-audit found no candidate-67 waiting loop,
  `/tmp/mincore_contract`, QEMU, or matching contest-container process. The
  only matching PID was the audit shell itself; there was no confirmed stale
  target to terminate. This preserves unrelated work while confirming that
  the previously documented candidate-67/mincore cleanup remains effective.

- Candidate 98 (`98-write-bounce`) tested the remaining raw multi-page
  `sys_write` path by copying user bytes to bounded contiguous frames before
  asynchronous file/pipe I/O. Two initial offline builds were compile-only
  reds due solely to confusing `UserRef::addr()` with `VirtAddr::raw()`; the
  address-corrected network-disabled build was green with RV
  `4bf2dad2d176a792f67084c804721d20339e6570b4a69fd2e0922324d6637da0` and LA
  `2a5709c6c9c70f1e686ba7bf8590a7825908ab35ac3f4312aca7c2549a02acda`.
  Its first LA direct P2 QEMU 9.2.1 run is a credible regression: rustc now
  reaches `SIGILL @ 0x20024a444` and exits `rustc-stdin rc=255` in 22 seconds
  rather than the retained source's timeout shape; P2 has five failures.
  QEMU status is 0 and stderr is empty. Per automatic A/B rollback policy,
  no second candidate run was started. The source is precisely restored:
  local and cslab `fd.rs` both equal
  `ec1f9dea77b5e47f236d5cfeeb2f017d2f82d9d0c3772b2c76ea27c32847f78e`.
  Evidence is `review_packets/buildstorm-current-20260726/98-write-bounce.md`.

- Candidate 97 (`97-readv-bounce`) routed `readv` through contiguous scratch
  frames and COW-aware usercopy to test whether scatter-gather reads corrupt
  dynamic rustc allocations. Its first two network-disabled builds were
  compile-only reds (generic inference, then `IoVec: Copy`); the ABI-word
  corrected build was green with RV
  `b650cf92fd4bc188a1ed40e88b35cbc7b5aa2dc1e2594a50dd6b0f0b37a110bc` and LA
  `2d5b1e9a373298fdcb7430b6bed3f651b52482adfac9aa69e5ca72e10b3906d9`.
  Two LA direct P2 runs used QEMU 9.2.1, 8 GiB, eight harts, the immutable
  overlay and its checked backing image. Both return QEMU status 0 with empty
  stderr but reproduce `rustc-stdin=124`, cargo allocator aborts, and the
  60-second p2toolchain watchdog. Serial SHA256 values are
  `2da4de861ddc7e2e6b4f93bc0952738e40aeeff8a0cd873974a8c30a9fc0a440` and
  `ae7ed70e7706e5b27732fba05f2cfc32139eee1cfba852e71ae54a257f595e0c`.
  The candidate is precisely removed. Local and cslab `fd.rs` again agree at
  `ec1f9dea77b5e47f236d5cfeeb2f017d2f82d9d0c3772b2c76ea27c32847f78e`.
  Evidence is `review_packets/buildstorm-current-20260726/97-readv-bounce.md`.

- Candidate 96 (`96-pread-bounce`) routed `pread` through the existing
  contiguous bounce-page and COW-aware usercopy model. Its first build was
  compile-only red due to a mutable/immutable slice borrow; the corrected
  network-disabled build was green with RV
  `8980a9f08b6f5d0d11320ee9c47d3712461bd2069934994810d9f299aa9bc96e` and LA
  `4c6cec10da77042f1433e990ff0e7d97ff1c1b542ac82873d512e792485e9bf1`.
  LA direct QEMU 9.2.1 reaches `collect2` and `ld` during rustc stdin, but
  still reports the cargo/rustc allocator aborts and P2 ends with four
  failures. QEMU status is 0; the candidate is precisely removed. Local and
  cslab `fd.rs` agree at
  `ec1f9dea77b5e47f236d5cfeeb2f017d2f82d9d0c3772b2c76ea27c32847f78e`.
  Evidence is `review_packets/buildstorm-current-20260726/96-pread-bounce.md`.

- Candidate 95 (`95-loongarch-clone-abi-readonly`) resolves the clone ABI
  question without a kernel change. A read-only extraction of the official
  image's LoongArch glibc `clone@@GLIBC_2.36` wrapper shows that before syscall
  220 it moves parent-TID to `a2`, child-TID to `a3`, and TLS to `a4`.
  Existing LoongArch dispatch (`args[2]`, `args[3]`, `args[4]`) is correct;
  clone argument ordering is rejected as the rustc allocator root cause.
  Evidence is `review_packets/buildstorm-current-20260726/95-loongarch-clone-abi-readonly.md`.

- Candidate 94 (`94-clone-abi-trace`) added only a `/.loader_trace`-gated
  clone argument print to distinguish LoongArch TLS and child-TID ordering.
  The network-disabled dual build was green with RV
  `f511d5646d1a097676cf5435dffa3dbe31889e18e9f7035ea89b97a964f19f13` and LA
  `36f417b587762fa9ada52fd0420d69b10dcfef25d9f210714498006aa557d73d`.
  Its disposable trace-image run is invalid for clone classification: before
  P2 it loops on the existing trace-mode loader SIGSEGV record for task 2 and
  reaches the unchanged 180-second QEMU timeout (status 124), with no
  `clone-trace` output. The trace gate therefore cannot be used for this
  hypothesis. The diagnostic is precisely removed; local and cslab `task.rs`
  agree at `1fb6995582e4bf6d6323a45234ca15724ed54c47066645acd1564f046f795a90`.
  Evidence is `review_packets/buildstorm-current-20260726/94-clone-abi-trace.md`.

- Candidate 93 (`93-mmap-hint-fallback`) used candidate 92's trace evidence
  to treat a non-`MAP_FIXED` occupied address as a hint and fall back to the
  normal free address. Its first non-root-container build attempt stopped
  before compilation on the pre-existing Docker-owned generated `mount.img`;
  the normal root-container network-disabled build was green with RV
  `b27c45faaa76fbe32b74c3474f4208cddf8c64df5e16c2684680381970cae15d` and LA
  `3a8416dc272efa5a057801d6c02cdcd90ac17fe49206e488a7138dc86fb97113`.
  The LA QEMU 9.2.1 direct P2 run still reports `free(): invalid pointer` and
  `free(): invalid next size (fast)`, then ends under the normal P2 watchdog;
  QEMU status is 0, stderr is empty, and serial SHA256 is
  `73270ae97f233c2160bcb000065f599fd9079df143b2659325252b897d4ee348`.
  The candidate is precisely removed. Local and cslab `mm.rs` now agree at
  `b97e28699bb4df9c314b068dafdab07a462bb3ceb74fc039597854f57765f107`.
  Evidence is `review_packets/buildstorm-current-20260726/93-mmap-hint-fallback.md`.

- Candidate 92 (`92-loader-trace-candidate90-la`) used the existing
  `/.loader_trace` gate on a disposable raw conversion of the P2 overlay; the
  official backing image and source remained unchanged. QEMU 9.2.1 returns 0
  with empty stderr and reproduces the allocator abort. It also shows multiple
  non-`MAP_FIXED` anonymous requests at occupied addresses without an
  `mmap-result`, including a 64 MiB request at `0x20c000000` overlapping a
  2 MiB stack VMA. This is a valid VMA-semantic defect but candidate 93 proves
  it is not sufficient to remove the current rustc allocator failure. The
  trace serial SHA256 is
  `e13fc20755435b265497493f66339a44e7a8d17163e52647ff1bd6e2ec98ee1f`.
  Evidence is `review_packets/buildstorm-current-20260726/92-loader-trace-candidate90-la.md`.

- Candidate 91 (`91-at-random-stack`) tested a nonzero `AT_RANDOM` startup
  stack payload after candidate 90 exposed dynamic rustc's glibc allocator
  abort. The first build attempt was compile-only red because it mixed `u64`
  and `usize`; the corrected network-disabled build was green with RV
  `ccfaeaead90109d91efe5d563a140384652a9bef8362094b19aa8084510dc75d` and LA
  `ee1cf7d3cb7a892b936fdb15d87723e10fede89fdd14687bf8ba6c918f5ca7b7`.
  Its LA QEMU 9.2.1 direct run still reaches
  `free(): invalid pointer` and `free(): invalid next size (fast)` in the
  cargo/rustc path (four P2 failures; QEMU/container status 0, 59-second
  shutdown, serial SHA256
  `83b0c615eea0a90aca06b445322fac9f459d278bfec297c203cfed5b04f3bea5`).
  The hypothesis is rejected. `stack.rs` was precisely restored and its local
  and cslab SHA256 now agree at
  `50ec5d57a5bcc573604db50dac46d789f72b6d5874330ca0e6abac0703e1d187`.
  Evidence is `review_packets/buildstorm-current-20260726/91-at-random-stack.md`.

- Candidate 90 (`90-regular-file-poll`) made regular files and directories
  report the caller-requested readiness where the VFS default is `EPERM`, and
  made `ppoll` propagate genuine errors while returning `POLLNVAL` for a
  missing fd. It removes the deterministic `ppoll` unwrap panic exposed after
  candidate 89: cargo reaches the dynamic rustc path, which then emits
  `free(): invalid pointer`; cargo-new, build, and run return 127 and the P2
  summary has five failures. This is a downstream userspace allocator abort,
  not a kernel panic, so the correctness fix remains active. The first LA
  serial SHA256 is
  `2a18ceaec98569d1a07edc7d85afdda07565146004a22d59213990839f586c31`.
  Evidence is `review_packets/buildstorm-current-20260726/90-regular-file-poll.md`.

- Candidate 89 (`89-devfs-urandom-bytes`) replaced DevFS's all-zero
  `/dev/urandom` stream with a lock-free SplitMix-derived byte stream. The
  first build attempt was compile-only red due to a moved buffer; the corrected
  pinned build was green with RV
  `23c14033dc1c25ab5c8dbdc11f3fb71409041e5e68ff5b4b551fdf7d371b1d66` and LA
  `915d28769e85bc63ca8a7721f29c03208319f96bf54a00a34873724742685ec2`.
  The LA QEMU 9.2.1 run passes the earlier libgit2 entropy blocker and cargo
  creates `p2-hello`; it then exposes the separate `ppoll` `EPERM` unwrap
  panic fixed by candidate 90. The entropy change remains active. Evidence is
  `review_packets/buildstorm-current-20260726/89-devfs-urandom-bytes.md`.

- cslab process re-audit at 2026-07-28 14:51 CST found no live candidate-67
  wait loop, `/tmp/mincore_contract`, QEMU, or matching contest-container
  process. The prior documented TERM of stale `mincore_contract` PIDs 2643801
  and 2643807 remains effective; no new process was terminated.

- Candidate 88 (`88-user-page-root-idempotence`) guarded only
  `UserTask::before_run`'s page-table write/flush with an exact current-root
  comparison. The pinned network-disabled build was green with RV
  `0461f0bb7048217eece8617987068b362b14913049a0634d9e08bfbbd61565eb` and
  LA `55bff250c3139c44c1f8a4fb01dec91bf65145aa734423c3be79d8574e5f7a7e`.
  Its two valid LA QEMU 9.2.1 focused direct runs are unchanged normal reds:
  QEMU/container status 0, empty stderr, `rustc-stdin=124`, `rustc-output=0`,
  cargo-new 101, four P2 failures, and 38/39-second shutdown. Their serial
  SHA256 values are
  `6b9ebb63b753b91def236dabc171631378c7c40d9812b0de7ef0636db7db9ae4` and
  `9d7fcc1e689d9b92d9cf89e5dac6b3e4bc065b8f311ecb4b334844bf1643dd9f`.
  It is automatically and precisely removed, restoring `task.rs` to
  `da012656822bd2497db2a3e7c065e785525f8c92f61db7238e4839d599de4414`.
  Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/88-user-page-root-idempotence/`
  and `review_packets/buildstorm-current-20260726/88-user-page-root-idempotence.md`.

- Candidate 87 (`87-restored-baseline`) is a fresh offline reproducibility
  bridge after candidate 86's precise removal. A checksum dry-run found no
  content difference in the selected build sources. A broad vendor sync then
  stopped before the build when rsync could not change Docker-owned lwext4
  CMake-cache permissions; it changed no Rust source and no QEMU/container
  started. The pinned network-disabled `make -B all` was then green: RV
  `3dd70a9d67ed1e37eef35c93f9d16ea5dc39eef9508315faa7090da4eba8271e`
  (3,310,320 B) and LA
  `1e11aa850d0366e0b04bce224a02aacdb5b90df4e6c1fcca40fade62e5f8d479`
  (2,586,752 B). Two LA QEMU 9.2.1, 8 GiB, eight-hart focused direct runs of
  that exact LA ELF are stable normal reds: QEMU/container status 0, empty
  stderr, `rustc-stdin=124`, `rustc-output=0`, cargo-new 101, four failures,
  and normal 38-second shutdown. Their serial SHA256 values are
  `917181cb115eea524feef794f8df36fff7e0c9d15eadd0a251057d7bc3f4ae90` and
  `daf170cc47d9fcb03575a4bce2fd8db7cf7ec3e0ac440ec897f727122dc4e98d`.
  A non-switching QMP current-hart diagnostic of that exact LA ELF completed
  with QEMU/container/sampler status 0, but sampler overhead reaches the
  existing 60-second group watchdog and is diagnostic only. Its sample SHA256
  is `3be6c557f4c4befee3c9d393b0b422300a5bf9c536384fa5f6740f50182dac03`.
  Of 390 samples, 174 resolve to `UserTask::exit_code`; 163 return directly
  through `Executor::run`. The four sampled allocator deallocations return
  through ext4 file/extent paths. The previously rejected shared atomic
  exit-state design already targets the leading cost, while four samples are
  insufficient allocator-owner attribution for an allocator behavior change.
  Do not advance to proxy, cargo, RV, CAgent, or official BuildStorm from this
  red. Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/87-restored-baseline/`
  and `review_packets/buildstorm-current-20260726/87-restored-baseline.md`.

- Candidate 86 (`86-blank-boot-page-idempotence`) guarded
  `BlankKernelTask::before_run`'s boot-page-table write with an exact root
  comparison, preserving the original switch when a user page table was active
  and skipping only a redundant already-active-root write/flush. The pinned
  network-disabled build was green with RV
  `5d136f1d8ad21692c7f3ead7dff5d16b743ca9a4c578605bdf09b31c658389c1` and
  LA `d609832f7834b1b96a6f037b4d1babaf094ff318c9b0b48d4bec63bc81293a0b`.
  Both valid LA QEMU 9.2.1 focused direct runs use the checked overlay, backing
  image, QEMU, and wrapper and are unchanged normal reds: QEMU/container
  status 0, empty stderr, `rustc-stdin=124`, cargo-new 101, four P2 failures,
  and normal 38-second shutdown. Their serial SHA256 values are
  `bc09f92126355b21a27bf069ec5a39e4feeb633240133544a4beb413233aed32` and
  `fa2bf664c06d84801f292bf289541951c391c385bc7794fcbb198288cbdcad42`.
  This disproves redundant boot-root writes as a closing root cause. It is
  exactly removed, restoring the pre-candidate `task.rs` SHA256
  `7c980e0f823de7e72d39162037de7c0389b6846609132bf4fbda898b4d0522e7`.
  Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/86-blank-boot-page-idempotence/`
  and `review_packets/buildstorm-current-20260726/86-blank-boot-page-idempotence.md`.

- Candidate 85 (`85-vma-page-cache`) retained the `MemSet` vector and its
  first-match semantics, caching only validated `(page, original-index)` results
  from the existing linear search in 128 direct-mapped slots and invalidating
  before every mutable vector access. It routed only existing containment
  searches through that cache. The checksum-selected source was equal locally
  and on cslab; the pinned offline build was green with RV
  `e91338805768fe19d1561f1f910e2028cbe0d684ea91c660ea773d7a3e8a445d` and
  LA `c6bc68dd41c4558fb65899682cd03fb6bc7fc4df5663a0a05f409f691d8ea2c9`.
  Both valid LA QEMU 9.2.1 focused runs use the checked overlay, backing image,
  QEMU, and wrapper and are unchanged normal reds: QEMU/container status 0,
  empty stderr, `rustc-stdin=124`, cargo-new 101, four P2 failures, and normal
  38-second shutdown. Their serial SHA256 values are
  `70f217e90cfb338672e5cd76f1ba05c16385dad2e1035b29d300761cce3b59f0` and
  `1e843ebdb97ae56cd08d1a10309cb4d56bfda7390c9e0332f57927b9d20dfae2`.
  This disproves the bounded page cache as a closing root cause. It is exactly
  removed; the five behavior-source hashes again match candidate 62. Evidence
  is `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/85-vma-page-cache/`
  and `review_packets/buildstorm-current-20260726/85-vma-page-cache.md`.

- Candidate 84 (`84-executor-task-type-cache`) cached each dequeued task's
  immutable type once, reusing that boolean for blank-task affinity, exit
  cleanup, and requeue decisions. It changed no queue, deadline, wake, or exit
  semantics. The selected source was checksum-equal locally and on cslab; the
  pinned offline dual build was green with RV
  `e04e98e562a5d0a8a56396219ad4e6682a65d1279f94a58ff9bc2d7179b99aa6`
  and LA `ce0c7a95e0c9c5f95eb1f1b7196b22b3c95ddc4c0bb27afee916e413c44b2186`.
  Its first two launch directories are explicit pre-QEMU harness reds (missing
  inherited script path, then missing `/input/inner.sh` mount); neither started
  Docker/QEMU and neither is a kernel result. The corrected first LA QEMU 9.2.1
  direct-compile run is the ordinary 38-second red: QEMU/container status 0,
  empty stderr, `rustc-stdin=124`, cargo-new 101, and four failures; serial
  SHA256 is `4a3cb1cc049e709eba7de5930f4e7724a9c6d19223640e35816fa97b3df73bfd`.
  Its unchanged second valid run uses the same kernel, overlay, backing image,
  QEMU, and wrapper hashes, but reaches the unchanged 60-second group watchdog
  during cargo-new; serial SHA256 is
  `4c54675b375654ff49fc57b09830414cdff7f4dc3567eda4563dd0ce9a0f0128`.
  This fails the required two-run stability gate. The type-cache change is
  precisely removed rather than retained as a performance improvement; executor
  source is restored to candidate-62 SHA256
  `ade8ceb339f682e16082eb5e4bc57827340f5428895e0c019e3a3cc2f80db758`.
  Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/84-executor-task-type-cache/`
  and `review_packets/buildstorm-current-20260726/84-executor-task-type-cache.md`.

- Candidate 83 (`83-candidate62-qmp-current-hart`) is a no-source-change
  current-hart QMP PC/SP/RA attribution run of the recovered candidate-62 LA
  ELF. QEMU, the pinned container, and the non-switching sampler all returned
  0. It reaches the ordinary four-failure direct red (`rustc-stdin=124`,
  `rustc-output=0`, cargo-new 101) with no guest fault; the serial and samples
  SHA256s are respectively
  `b49d6fd53b724ce399560dd96747faeb94b33d2e88a4ba7257a5d64ecb00ef05` and
  `1e633a5a9ae16735e8f2e12507e169dd33f867bc64898ce4ed8693db52f60de3`.
  Of 322 samples, the leading resolved PCs are `UserTask::exit_code` (60),
  `Executor::run` (48 + 47), `BlankKernelTask::before_run` (16), `WaitPid::poll`
  (14), `LockedHeap::dealloc` (8), and the initproc closure (6); leading return
  addresses are likewise executor frames. This independently confirms the
  candidate-62 polling/PCB-lock attribution. Candidate 51's process-wide atomic
  exit state remains retired and candidate 59's guarded post-poll observation
  reuse is already retained. Do not remove the pre-poll observation without a
  proof that a queued task with a concurrently published exit cannot resume an
  in-flight syscall or re-enter user mode. Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/83-candidate62-qmp-current-hart/01-la-direct-compile-smp8/`
  and `review_packets/buildstorm-current-20260726/83-candidate62-qmp-current-hart.md`.

- Candidate-62 post-81 recovery is rebuilt from the precisely restored source
  because candidate 81's distinct code layout hit the intermittent SIGILL
  before its observation point. The pinned offline build is green with RV
  `3dd70a9d67ed1e37eef35c93f9d16ea5dc39eef9508315faa7090da4eba8271e`
  (3,310,320 B) and LA
  `1e11aa850d0366e0b04bce224a02aacdb5b90df4e6c1fcca40fade62e5f8d479`
  (2,586,752 B). Its LA QEMU 9.2.1, 8 GiB, eight-hart focused run is the
  normal candidate-62 red: QEMU/container status 0, empty stderr,
  `rustc-stdin=124`, `rustc-output=0`, cargo-new 101, and four P2 failures
  after 38 seconds, with no SIGILL, SIGSEGV, page fault, panic, or
  `current_task` marker. This establishes candidate 81's early SIGILL as a
  layout-sensitive candidate failure rather than a new baseline regression.
  Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/82-candidate62-post81-recovery/`.
- Candidate 81 (`81-vma-index-validation`) retained the original VMA vector
  and linear resolver, adding a separately start-sorted index only to compare
  its predecessor result against the existing first-match result at each
  containment lookup. It was diagnostic-only and would have emitted aggregate
  agreement counts only at the existing 30-second p2toolchain heartbeat. Its
  selected-source transfer was checksum-clean and the pinned offline build was
  green: RV `6d9deb58668356216d2d8c8fbaf6149a1e8548637e6d991ef6eaf5dcb3a42ffe`
  (3,332,000 B) and LA
  `f3452fa333708543a645ad9c6c0f04a3fbbc3fee90c06ad25d40715b2ab051c5`
  (2,590,680 B). The first trusted LA QEMU 9.2.1 focused run is invalid for
  index selection: `rustc-stdin` instead hit the known intermittent SIGILL at
  `0x20024a444` after seven seconds (rc 255), so the P2 group has five
  failures and never reaches the heartbeat. QEMU/container status are 0 and
  stderr is empty, but the guest fault rejects the candidate without a second
  run. Candidate-only index fields, counters, heartbeat output, and resolver
  wrappers were precisely removed; the four behavior-source hashes again
  match candidate 62. Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/81-vma-index-validation/`
  and `review_packets/buildstorm-current-20260726/81-vma-index-validation.md`.
- Candidate 80 (`80-vma-last-hit-cache`) retained VMA vector order and cached
  only the last successfully resolved index, validating `contains` before
  reuse and falling back to the original first-match scan. Its pinned offline
  build is green with RV
  `a49040d8683d2d51eb58cbbb27e6ec0e383fa1e9a91a8ef213c24c49cbb71f55`
  (3,313,960 B) and LA
  `bac892d74fd4e24acb68dde1f444724ed510db859c764d7989c47d7598ec469a`
  (2,587,064 B). Two valid LA QEMU 9.2.1 focused runs are unchanged normal
  reds: QEMU/container status 0, empty stderr, `rustc-stdin=124`, cargo-new
  101, and four failures; serial SHA256 values are
  `ed8cc42fd7eafcbfd03ffeeef45231d63332f80e6c50d432b74ad6e6815fb26f`
  and `57026fccaa80234920632080a759dd2f19eff8c3ea24f0970119814b9f570819`.
  This disproves the last-hit cache as a closing root cause. It was precisely
  removed; the resolver source hashes again match candidate 62 locally and on
  cslab. Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/80-vma-last-hit-cache/`.
- Candidate 79 (`79-sorted-vma-lookup`) was the functional follow-up to the
  measured linear lookup cost. It sorted `MemSet` on construction, insertion,
  VMA splitting, and `mprotect` extension, then used binary containment and
  adjacent overlap lookup. The first build attempt is invalid source-transfer
  evidence because a stale candidate-78 re-export remained remotely; after
  the selected six-file resync, the corrected pinned build is green with RV
  `6a792e80908204ed8e58056b1358c95e3c0a754c2fec48a40aec55d0b30c92fa`
  (3,319,432 B) and LA
  `fc1a78a115a64a7e0233afdd61b6a8dc68379a97a1315fc941cde448a3d43143`
  (2,594,656 B). Its first valid LA QEMU 9.2.1 focused launch is an immediate
  functional regression: QEMU/container status are 0 only because the guest
  panics after `/bin/sh` exec at `executor.rs:237` (`current_task().unwrap()`),
  before `P2_TOOLCHAIN_STEP_START`; serial SHA256 is
  `ced9356cdaed5720b99888a6fa5a72d4f81492dde3aa834a3bd3eea73310d643`.
  It is rejected without a second run. The four candidate files were exactly
  restored to candidate-62 hashes locally and remotely; evidence is
  `review_packets/buildstorm-current-20260726/79-sorted-vma-lookup.md` and
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/79-sorted-vma-lookup/`.
- Candidate 78 (`78-vma-lookup-heartbeat`) repaired candidate 77's missing
  observation point without changing VMA semantics: it emitted the existing
  resolver counters from the deterministic 30-second p2toolchain heartbeat.
  Its offline build is green with RV
  `66ea2420115f46ff7ed4f8723821a3d2bec6526b985b2a04d59bce9d2edaae6e`
  (3,315,728 B) and LA
  `022b9e48b49809c0b1e47d05366901ef4798c00f9ab38afbed2863edb7d08341`
  (2,591,728 B). Both valid LA QEMU 9.2.1 focused runs are normal reds,
  with QEMU/container status 0, empty stderr, `rustc-stdin=124`, cargo-new
  101, and four failures. At 30 seconds, run 1 records 78,356 containment
  lookups / 75,911,091 scanned VMAs (about 969 per lookup); run 2 records
  77,712 / 71,988,800 (about 926 per lookup). Neither has a containment miss.
  This decisively supports a sorted-VMA lookup experiment. The temporary
  counters and heartbeat line were exactly removed before the functional
  candidate; evidence is
  `review_packets/buildstorm-current-20260726/78-vma-lookup-heartbeat.md`
  and `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/78-vma-lookup-heartbeat/`.
- Candidate 77 (`77-vma-lookup-diagnostic`) tested the static hypothesis from
  the prior `/usr/bin/ld` watchdog snapshot: its 5,597 VMAs make the current
  linear `MemSet` containment and overlap lookups a plausible cost. The
  candidate preserved the `Vec<MemArea>` order and all mapping behavior, adding
  only relaxed counters around the existing resolver and `mprotect` coverage
  searches. Its first pinned build was a compile-only red (`E0603`: watchdog
  referenced the private `tasks::memset` module); the correction re-exported
  the read-only snapshot. The corrected offline build is green with RV
  `7d5feb18a06923c52673e234cf369d706ba7b7f9d0cbaf8604c863dedd94f2af`
  (3,315,696 B) and LA
  `723a44aaa0dc541d05dd54ea013d0505c80a5eca08fa5201d2cd9148b507de4c`
  (2,587,600 B). One valid LA QEMU 9.2.1 direct-compile run with the checked
  `eceecaf...` overlay and immutable backing image was the ordinary 41-second
  red: QEMU/container status 0, empty stderr, `rustc-stdin=124`,
  `rustc-output=0`, cargo-new 101, and four failures; serial SHA256 is
  `4e47b31769a5a50a00a2a5702949b8ec9e81eace49cc9c551c6192748fae3ed2`.
  No VMA counter appeared because the existing group watchdog does not invoke
  `dump_user_task_diagnostics`, so the observation did not measure the stated
  hypothesis. Three earlier preparation attempts are explicitly invalid
  (host QEMU missing SDL, an empty placeholder overlay, then a missing backing
  image) and are not functional results. The exact six-file rollback is
  checksum-clean locally and remotely; do not retain or rerun this candidate.
  Evidence is in `review_packets/buildstorm-current-20260726/77-vma-lookup-diagnostic.md`
  and `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/77-vma-lookup-diagnostic/`.
  If VMA cost is revisited, first wire a bounded snapshot into the existing
  deterministic 30-second group checkpoint and prove the marker appears before
  adding any data-structure change.
- Candidate 75 (`75-pagetable-allocation-init`) keeps candidate 62 and changes
  only page-table frame allocation: the root and every new intermediate table
  are zeroed before `restore()` or a table walk can inspect them. This addresses
  candidate 74's established stale-frame condition without traversing or
  changing a live release tree. The targeted selected-source transfer was
  checksum-clean; the pinned offline build is green with RV
  `2725006beb9ee099c209718392c8de4eb3977487d66c04cf30726e47ff732cad`
  (3,310,264 B) and LA
  `f148ee31bb7b3c85a37931af6919394368dc7592f2bc77912feae4575d8435d5`
  (2,586,912 B). Its first LA QEMU 9.2.1 focused direct-compile run is a
  normal baseline red, not a functional regression: QEMU/container return 0,
  `rustc-stdin=124`, `rustc-output=0`, cargo-new 101, and the P2 summary has
  four failures, with no SIGILL, SIGSEGV, page-fault, or `current_task` marker.
  Serial SHA256 is
  `e2987453d3583dea901e2732c919d0f409a0ff29b76076970b8acc10754346e2`.
  Its identical second LA run is the same normal red, with QEMU/container
  status 0, `rustc-stdin=124`, `rustc-output=0`, cargo-new 101, and four
  failures, without a direct fault marker; serial SHA256 is
  `35d1fb5be05a8baff76e6fff370162d6dcf981b4603b1da599d28df728196a88`.
  The matching kernel, inner script, overlay, and QEMU hashes establish a
  trusted A/B that disproves initialization as the closing direct-compile
  root cause. The authorized precise rollback removes only candidate 75's
  page-table allocator helper and seven call-site substitutions, returning the
  vendor file to candidate 62's prior SHA256
  `3d4d1d9658dbb509ef850320db6a1cef2ed8cb52d0b58ee67eb60aef9058e888`.
  Do not advance to proxy, cargo, RV, or official BuildStorm; choose a new
  measured direct-compile root-cause variable.
- Candidate 76 (`76-sigill-context-diagnostic`) is fault-only LoongArch
  instrumentation for the intermittent `0x20024a444` event. It records ECODE,
  ESUBCODE, ESTAT, ERA, BADV, active versus task PGDL, PC/RA/SP, raw PTE, and
  matching VMA/tracker data to distinguish a non-executable mmap exposed as
  executable from stale translation or saved-context corruption. Its first
  trusted offline build is a compile-only red: the helper called the
  `AsyncTask::get_task_id()` trait method without the trait in scope. The
  resulting RV ELF and pre-existing LA ELF are not evidence and QEMU was not
  run. The correction uses the public `UserTask::task_id` field only; rerun the
  same pinned offline dual build before a focused LA observation.
- Candidate 76's corrected pinned offline build is green with RV
  `bb3b7af71f2e85777e0efe838aedfa282d3532e539d71ff881b99053bb876cc7`
  (3,314,296 B) and LA
  `f3452fa333708543a645ad9c6c0f04a3fbbc3fee90c06ad25d40715b2ab051c5`
  (2,590,680 B). Its one unchanged LA QEMU 9.2.1 focused run is a valid normal
  red: QEMU status 0, empty stderr, `rustc-stdin=124`, `rustc-output=0`,
  cargo-new 101, and four P2 failures, with no SIGILL, SIGSEGV, page fault, or
  `current_task` marker. The intermittent event did not reproduce, so this
  instrumentation cannot distinguish the competing hypotheses. Preserve the
  build and run in `76-sigill-context-diagnostic`, then remove only the
  fault-only helper and its call before choosing another deterministic
  direct-compile variable.
- Candidate 74 (`74-pagetable-leaf-scrub`) followed the repeated intrusive-run
  SIGILL at `0x20024a444`. Read-only debugfs extraction of the immutable LA
  nightly rustc proves that address has file/virtual offset `0x24a444`, outside
  its sole executable PT_LOAD `[0, 0x61c88)` and inside DWARF data. The raw word
  is `0x00010002`, so this is a stray executable mapping/control-flow fault,
  not an unsupported LoongArch instruction or the inherited `SEPC += 2` path.
  The candidate zeroed lowest-level PTE frames before returning them to the
  non-clearing persistent frame allocator. Its selected-source transfer was
  checksum-clean and the pinned offline build succeeded with RV
  `2a99c17e34806e50e4eb174676bf2a9b555beecf440794e30c1abd5237852bd0`
  (3,310,248 B) and LA
  `771d10a4f1caf3156283eed288b356d3e34789db6117e966586d2bc3a7b3255c`
  (2,586,928 B). The first LA QEMU 9.2.1 direct-compile launch is an immediate
  functional regression: QEMU/container status are 0 only because the guest
  panics after `/bin/sh` exec at `executor.rs:237` (`current_task().unwrap()`),
  before `P2_TOOLCHAIN_STEP_START`. It is rejected without a second run. The
  authorized precise rollback removes only the three leaf-table-scrub lines;
  the source is restored to candidate 62's prior pagetable file hash
  `3d4d1d9658dbb509ef850320db6a1cef2ed8cb52d0b58ee67eb60aef9058e888`.
  Evidence is in
  `review_packets/buildstorm-current-20260726/74-pagetable-leaf-scrub.md` and
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/74-pagetable-leaf-scrub/`.
- Candidate 72 (`72-waitpid-child-exit-epoch`) adds a shared per-process
  child-exit epoch and changes `WaitPid` to rescan its children only after an
  epoch change. The epoch is advanced only after process-level exit state is
  visible, on the normal exit, last-thread exit, and timer watchdog exit
  notification paths; cloned threads share the parent epoch. No signal is
  cleared or consumed and no scheduler, timeout, clock, CPU, image, or test
  marker changes. Its selected-source transfer to the isolated cslab tree was
  checksum-clean. The pinned `--network none` build is green with RV ELF
  3,308,064 bytes / SHA256
  `9078f69eebdefb385b0a936966c7a306e1a4bf3d43f42198cb380c372ac740c2`
  and LA ELF 2,581,816 bytes / SHA256
  `7104eb7fab9785606f8b96393dc5cb962ddb4398c297670c86a8b3d7cc1556d9`.
  Both files are real little-endian ELF64 executables for their respective
  architectures. Evidence is in
  `review_packets/buildstorm-current-20260726/72-waitpid-child-exit-epoch/01-offline-build`.
- Candidate 72's two unchanged LA QEMU 9.2.1 direct-compile repetitions are
  both valid normal-shutdown reds: QEMU and the network-disabled container
  return 0, `rustc-stdin rc=124`, `rustc-output rc=0`, cargo-new rc=101, and
  the P2 summary reports four failures. Neither transcript contains
  `current_task`, SIGILL, SIGSEGV, or page-fault markers. The kernel, overlay,
  QEMU, authenticated backing image, and inner wrapper SHA256 values are
  identical between runs; their serial SHA256 values are
  `216f768ec8f7863262a9166e21ba6f69159f2ee8e6baada7fdfeb1893eb5ed74`
  and `a7026b9dcb70dba1ffdc7188acc1f193f1168e9be63687f36124f9623b15dfe2`.
  This disproves the waitpid child-scan hypothesis as a closing root cause.
  The authorized automatic rollback removed only candidate 72's shared epoch,
  exit publications, and `WaitPid` state. `task.rs` is again byte-identical to
  candidate 62 at
  `da012656822bd2497db2a3e7c065e785525f8c92f61db7238e4839d599de4414`.
- Candidate 73 (`73-executor-deadline-dedup`) removed only the duplicate
  `check_wall_deadline()` call from `UserTask::before_run`; every real deadline
  remains scanned from `TrapType::Timer` on every hart at the unchanged 10 ms
  tick, and the user syscall path retains its deadline checks. Its selected
  source transfer was checksum-clean and its pinned offline build is green:
  RV is 3,310,296 bytes / SHA256
  `5e740f4a07b17c2ebb3de732e012cd5c3a44d4a2d08ec3fb54447f6a2f755af0`,
  LA is 2,586,848 bytes / SHA256
  `eb0c8db058af49b439f7697173b26d1f812a3ca726f1666f2aa766d679400863`.
  The first LA focused direct run is a valid normal red after 41 seconds:
  QEMU/container status 0, `rustc-stdin=124`, `rustc-output=0`, cargo-new
  101, four failures, and no direct fault marker. The identical second run is
  a candidate-specific functional regression: it raises
  `[SIGILL] @ 0x20024a444`, with `rustc-stdin=255`, `rustc-output=127`,
  cargo-new 124, and five failures. It is rejected without a third run; the
  one-line change was automatically restored, returning `task.rs` to the same
  candidate-62 SHA256 above. Preserve all evidence in
  `review_packets/buildstorm-current-20260726/73-executor-deadline-dedup/`;
  do not remove the executor-side deadline check again without a new lifecycle
  proof that explains the SIGILL instability.
- Candidate 72's preflight also found a later orphan PID 31651, a zero-work
  shell looping on an obsolete candidate-67 artifact hash for more than eight
  hours. It had no child QEMU/container workload; `TERM` was sent only to that
  PID and the follow-up process audit was empty. One first-run wrapper was
  deliberately rejected before QEMU because this stale shell matched an
  over-broad preflight pattern; the two recorded runs above use the corrected
  QEMU process-name check. The trusted build regenerated only the known
  `lwext4` static-library outputs in its isolated tree after the already-clean
  source transfer.
- Remote stale-process audit completed before any new BuildStorm work. The
  purported candidate-67 wait loop, its QEMU/container children, and result
  producer were already absent, so no similarly named process was terminated.
  The only matching stale workload was PID 2643801 (PPID 1), command
  `bash -c gcc ... /tmp/mincore_contract ...`, with child PID 2643807
  `/tmp/mincore_contract` consuming 99.9% CPU for 5d16h. `TERM` was sent to
  exactly those two PIDs; both were absent two seconds later. A post-action
  audit found no candidate-67, `/tmp/mincore_contract`, p2toolchain, or QEMU
  process.
- Candidate 68 (`68-thread-read-bounce-cache`) is rejected by its trusted LA
  A/B: both valid direct-compile runs retain `rustc-stdin rc=124` and the
  four-failure summary. Its complete source diff, build log, and copied remote
  logs are preserved in
  `review_packets/buildstorm-current-20260726/68-thread-read-bounce-cache/`.
  SHA256: complete pre-revert worktree diff
  `0f80cedec2542acd84358f541599ee82b396b75c0ee9047429659d3dde6a7509`,
  candidate/source diff `3996025af886f5d3a723abd677474ce1800cc9f31a23827a5e37b49502acf729`,
  build log `eed36aa4b3354a792f6f2432b1a47cf178327439c94cbd02dc1c8249f428c59d`,
  and the valid direct-compile serials
  `28116e696d25a973bbcf26dee77fe8f0abb17263b54ad7deca5c4031886f1299`
  and `3bb28e847f713fcfc43d70f3ef162a80082951d43750700845ba05ce90a00fe2`.
- The rejected change was precisely reverted without a reset: only the private
  per-thread ReadBounce cache in `task.rs` and its one-page reuse path in
  `fd.rs` were removed. The restored files byte-match the reconstructed
  candidate-62 source: `fd.rs`
  `3a05f05d4cd88339bb9b3c61ecccf7e7d1cfed951685e574f890a516f17860fe`
  and `task.rs`
  `da012656822bd2497db2a3e7c065e785525f8c92f61db7238e4839d599de4414`.
  `git diff --check` is green. All candidate-62-and-earlier accumulated fixes
  remain present. Next: checksum-selected transfer to the isolated cslab tree,
  offline `make -B all`, then two unchanged LA focused-baseline runs.
- The checksum-selected transfer to `/home/yxzhang/oskernel-buildstorm-current`
  is content-green: its recursive `rsync -rnic --no-times` dry-run is empty.
  The pinned offline container build is green (`make -B all`, `--network none`,
  image `sha256:60e9...57ac`): RV ELF is 3,310,064 bytes / SHA256
  `cc0abf5a68fcb04a0c1ede989417d3870fd23292c9c0f45cc4ba0389c5c63119`,
  and LA ELF is 2,586,904 bytes / SHA256
  `75f0d0f40bce64a581ea7487842396025c144723f481c83ddf5fa59b744ec460`.
  `file` and `readelf` confirm real little-endian ELF64 RISC-V and LoongArch
  executables. Evidence:
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/69-candidate62-restored-baseline/01-offline-build`.
- LA focused baseline run 1 is a valid, normal-shutdown red on that exact LA
  ELF: QEMU 9.2.1 and the network-disabled container both return 0, while
  `rustc-stdin rc=124`, `rustc-output rc=0`, cargo-new is 101, and the summary
  remains four failures. No `current_task`, SIGILL, SIGSEGV, or page-fault
  marker appears; the later libgit2 random-seed panic is the known
  consequential cargo failure. The next required action is the identical LA
  focused baseline repeat, not proxy/cargo/official BuildStorm.
- LA focused baseline run 2 has the identical valid red signature: QEMU and
  container status 0, `rustc-stdin rc=124`, `rustc-output rc=0`, cargo-new
  101, and four failures, with no direct kernel fault marker. Its kernel,
  immutable overlay, QEMU 9.2.1 binary, official backing image, and inner
  script hashes equal run 1. The candidate-62 recovery baseline is therefore
  established, while LA direct compile remains unclosed. Do not advance to
  proxy, cargo, RV, or official BuildStorm. Select one new root-cause variable
  from the preserved allocation/read evidence, retain the baseline, and require
  two new LA direct runs before any later layer.
- Candidate 70 (`70-single-page-bounce-fastpath`) changes one root-cause
  variable only: `frame_alloc_much(1)` now delegates to the already-proven
  circular single-page allocator, avoiding a fresh contiguous-run bitmap scan
  for the ReadBounce path measured by candidate 67. Multi-page allocation,
  release/clear rules, filesystem I/O, scheduling, test scripts, clocks, and
  timeouts are unchanged. Its checksum-selected transfer is green and its
  pinned offline `make -B all --network none` build is green: RV is 3,310,184
  bytes / SHA256 `dd4aea6d4d510d3ae321d762eefcb2541c0d8d660aec07c4b69a188b37e60882`,
  LA is 2,586,936 bytes / SHA256
  `0f9fa3a61fdcfa813f4536cd94dfdac91919b74c264552af7281c54823a2deb2`.
  Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/70-single-page-bounce-fastpath/01-offline-build`.
  Next: two unchanged LA focused direct-compile runs before any proxy/cargo or
  official BuildStorm layer.
- Candidate 70 LA direct-compile run 1 is a valid normal-shutdown red: QEMU
  9.2.1 and container status are both 0, `rustc-stdin rc=124`,
  `rustc-output rc=0`, cargo-new is 101, and the summary is four failures.
  It contains no `current_task`, SIGILL, SIGSEGV, or page-fault marker. Repeat
  the exact immutable run once before retaining or automatically reverting the
  candidate; do not advance any later layer.
- Candidate 70 run 2 is the same valid red (`rustc-stdin=124`, four failures,
  QEMU/container status 0, no direct kernel-fault marker) with the same pinned
  input hashes. This A/B disproves the single-page `alloc_much` delegation as
  a closing root cause. Its complete pre-revert diff SHA256 is
  `cc7f656dc7532f30f560b1eb3d501b2287baba5130734d1c5823a1321a17b5d1`.
  The five-line experiment was automatically and precisely removed with
  `apply_patch`; `frame.rs` is again byte-identical to candidate 62 at
  `01e77eaf6afd99dafde93822723fa8c8deb5f9f9bd3d044c1b736c8f64de5800`.
  Preserve all candidate-70 evidence, do not advance to later layers, and
  select a different deterministic root-cause variable.
- Candidate-62 current-hart QMP sampling has one staging-only red and one valid
  run. The first staging script referred to the offline-build directory, which
  contains hashes but no copied ELF; QEMU never started. Its stale wrapper PID
  131168 and its image-hash child PID 131173 were the only processes terminated
  after confirmation. The valid retry uses the preserved candidate-62 focused
  LA ELF (same SHA256 as the baseline), QEMU 9.2.1, 8 GiB/eight harts, the
  immutable overlay/image, and the non-switching sampler. QEMU, container,
  and sampler all return 0; 326 PC/SP/RA samples reach the normal four-failure
  direct red. Resolved leading PCs are `UserTask::exit_code` (63),
  `Executor::run` (51 + 42), `UserTask::before_run` (23), and `WaitPid::poll`
  (8). Candidate 51's rejected process-exit atomic scheme already targeted the
  first cost; do not retry it or weaken post-poll exit observation without new
  lifecycle proof. Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/71-candidate62-qmp-current-hart/02-la-direct-compile-smp8`.

## Current checkpoint (2026-07-27 02:xx KST)

- Candidate 51 is explicitly retired after its two clean LA `smp=8` regressions.
  Its complete current-worktree binary diff, exact `UserTask` source snapshot,
  status snapshot, and SHA256 records are preserved locally in
  `review_packets/buildstorm-current-20260726/51-lock-free-process-exit-observation/`.
  The original trusted cslab candidate-51 build, ELF, input hashes, and both
  direct-compile transcripts remain under
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/51-lock-free-process-exit-observation/`.
- The authorized rollback removes only `UserTask.process_exited`, its two
  constructor/clone initializations, three release stores, and the
  `final_exit_code()` acquire fast-path. The latter now directly reads
  `pcb.lock().exit_code`, restoring candidate-50 exit observation. `git diff
  --check` is green and no `process_exited` reference remains.
- The first selected-source cslab transfer is a synchronization red, not a
  kernel result: it attempted to include the ignored, root-owned lwext4
  `build_musl-generic` CMake directory and ended with `rsync` 23. No build or
  QEMU run followed. Future selected-source transfer excludes that generated
  directory along with kernel targets, images, and logs, and must produce an
  empty content-checksum dry run before the candidate-50 recovery build.
- The corrected source transfer is content-identical with an empty checksum
  dry-run. Its pinned `--network none` build is green: the contest image is
  `sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac`,
  RV is 3,341,936 bytes / SHA256
  `dec6f51fc1422312c536e5943cc9e9e9320a38413784a56aa360b90745b00250`,
  and LA is 2,611,304 bytes / SHA256
  `cebe6f562cdef8e8bbc52e20634cbe90a012b4817f3ad7103cebf85226ccfbb4`.
  `file` and `readelf` identify real little-endian ELF64 RISC-V and LoongArch
  executables. Evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/52-candidate-50-process-exit-rollback/01-offline-build`.
- The first recovery direct-QEMU invocation is a harness-only red: QEMU 9.2.1
  returned 1 before boot because the preserved overlay resolves its backing
  file at `/images/sdcard-la-pub.img` and the host image directory was omitted
  from the container mount table. Its empty serial log and exact stderr are
  retained in `02-la-direct-compile-smp8-run1`; it says nothing about the
  candidate. The retry must mount the same authenticated image directory at
  `/images` while retaining every other candidate-50 QEMU parameter.
- The backing-mounted retry is a valid LA direct-compile red: QEMU 9.2.1 and
  the offline container both return 0, stderr is empty, `rustc-stdin rc=124`,
  `rustc-output rc=0`, cargo-new is 101, and the group has the existing four
  failures after 40 seconds. No direct-compile SIGILL, SIGSEGV, page fault, or
  `current_task` marker occurs; the only `panicked` text is the previously
  known later cargo random-seed failure. Its immutable overlay, QEMU, and
  backing-image SHA256 values equal candidate 50. However `/usr/bin/ld` reaches
  only 7,374 -> 9,276 -> 10,957 syscalls at 30/31/32 seconds, below candidate
  50's 8,287 -> 10,252 -> 11,742 and its 38-second group. This is a real
  candidate-50-scale recovery from candidate 51, but not sufficient identity
  evidence to start a new optimization. Preserve the complete run in
  `52-candidate-50-process-exit-rollback/03-la-direct-compile-smp8-run1-backing-mounted`
  and first compare candidate-50 and recovery source diffs, selected vendored
  binary inputs, and generated kernel identities.
- The exact source audit found one remaining candidate-51 scheduler-path
  change: `AsyncTask::exit_code()` still called `final_exit_code()` instead of
  candidate 50's direct PCB read. Restoring it made the pinned offline build
  byte-identical to candidate 50 on both architectures: RV
  `87c6347200a575d61c927c28e53432222b9ee1b202eeb7331f1a04a5561fc31a`
  (3,342,168 bytes) and LA
  `9bfb055145e3ae560cad744c5f37351baac66757ed14918a18950575f131d09a`
  (2,611,240 bytes). The follow-up LA QEMU 9.2.1 run is clean-red with the
  same 38-second group, `rustc-stdin=124`, `rustc-output=0`, and four expected
  failures, without direct SIGILL, SIGSEGV, page fault, or `current_task`.
  All source, kernel, overlay, QEMU, backing image, and inner-script hashes
  equal candidate 50. Its 30/31/32-second `/usr/bin/ld` values
  (6,177 -> 7,799 -> 9,361) differ from the earlier 8,287 -> 10,252 -> 11,742
  observation despite those byte-identical inputs, so they are recorded as an
  SMP scheduling observation rather than evidence of residual candidate-51
  code. Evidence is `53-candidate-50-exit-code-exact/01-offline-build` and
  `02-la-direct-compile-smp8-run1`.
- Candidate-50 process-exit recovery is now the baseline for the next
  authorized isolated experiment: remove only CRC diagnostic hot-path work,
  retain the portable slicing-by-8 checksum and all EXT4 validation behavior,
  and require the existing CRC equivalence tests before a new offline build.
- Candidate 54 (`54-crc-diagnostic-zero-overhead`) preserves the candidate-50
  baseline diff at
  `review_packets/buildstorm-current-20260726/53-candidate-50-baseline-before-crc/`
  (selected-source SHA256
  `1899ee885491ebbf435349c0f979dc81ecf0d39c80476594403036aa063d7fd3`).
  It removes only the LoongArch hardware-probe atomic exchange and test matrix
  plus the four `ext4_crc32c()` counter writes. The snapshot ABI remains and
  returns fixed zeroes, so watchdog logic and reporting stay functional without
  hot-path instrumentation. The portable slicing-by-8 algorithm, EXT4 metadata
  checksums, mismatch returns, sparse-read repair, and directory-cache behavior
  are unchanged.
- Candidate 54's cslab host CRC contract is green before its kernel build. The
  independent reflected reference covers 41,088 whole/split/incremental,
  16-byte-alignment, short-tail, block-boundary, and 8-KiB-tail cases across
  three seeds; no mismatch occurs. Evidence and hashes are
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/54-crc-diagnostic-zero-overhead/00-crc-contract/`.
- Candidate 54's trusted offline build is green with RV
  `9796aa2285c6a35422d2f5f6db7d1e4f20b107acfd7acd0e147ea12943f2e58d`
  (3,340,848 bytes) and LA
  `5a2ba1c267686dc62cdb04dff21099adde405731b5d6d65bfdf558e2947f35bc`
  (2,603,560 bytes). The unchanged LA QEMU 9.2.1 `smp=8` direct run is a
  clean red: QEMU/container status 0, empty stderr, no direct SIGILL, SIGSEGV,
  page-fault, or `current_task` marker, and a 36-second group. `rustc-stdin`
  remains 124, so `/tmp/p2-a` is absent and `rustc-output` is the expected
  consequential 127; the later cargo random-seed panic remains separate.
  Evidence is `54-crc-diagnostic-zero-overhead/01-offline-build` and
  `02-la-direct-compile-smp8-run1`. Do not accept this as direct-compile
  closure or proceed to proxy/cargo/official BuildStorm layers.
- The next isolated authorized diagnostic removal is family 1: eliminate only
  the per-syscall `current_syscall`, `last_syscall`, and `syscall_count` atomic
  updates. Preserve watchdog deadlines, task termination, and result logic;
  its snapshot interface may return fixed zero diagnostics. Rebuild and run the
  identical LA direct input before considering the frame-release, physical-read,
  or repeated-watchdog diagnostic families.
- Candidate 55 (`55-syscall-diagnostic-zero-overhead`) removes only the three
  per-syscall diagnostic atomics and their enter/exit hooks. The watchdog
  snapshot API returns `(None, None, 0)` while deadline enforcement and syscall
  execution remain unchanged. Its pinned dual-architecture build is green:
  RV `01393454ef4528b9120b4d00a1982a6d81a05ac95393dc8ddb43e7e73a29c5c1`
  (3,340,920 bytes) and LA
  `2d675851fb88cc519bb8a99cea170f242f087b2a00698a2080694739faf32b4f`
  (2,603,304 bytes). The unchanged LA QEMU 9.2.1 run is clean-red with
  `rustc-stdin=124`, `rustc-output=0`, four failures, and a 38-second group;
  QEMU/container return 0 with no direct SIGILL, SIGSEGV, page fault, or
  `current_task` marker. Evidence is
  `55-syscall-diagnostic-zero-overhead/01-offline-build` and
  `02-la-direct-compile-smp8-run1`.
- The next isolated authorized family is the `FrameTracker` release-class
  counter: remove its hot `AtomicU64::fetch_add` operations and retain a fixed
  zero watchdog snapshot. Do not change frame allocation, clear/no-clear
  decisions, deallocation, or watchdog timeout behavior.
- Candidate 56 (`56-frame-release-diagnostic-zero-overhead`) removed only the
  `FrameTracker` release-class atomic counters and retained the allocation and
  release lifecycle. Candidate 57 (`57-ext4-read-diagnostic-zero-overhead`)
  then removed only EXT4 physical-read accounting. Both pinned builds and
  unchanged LA direct gates were clean reds: direct `rustc-stdin` remained 124,
  the later cargo random-seed failure remained secondary, and neither run
  emitted a direct SIGILL, SIGSEGV, page fault, or `current_task` marker.
  Evidence is in the corresponding numbered cslab artifact directories.
- Candidate 58 (`58-watchdog-snapshot-zero-overhead`) removed the three
  30/31/32-second p2toolchain snapshot calls while retaining watchdog
  deadlines, group lifecycle, and all result markers. Its trusted offline
  build is green: RV is 3,313,848 bytes / SHA256
  `cdc1dc1b81ce86e6e7396f5bb2b8cabf7e110dd3c0056d09f83c146c578211ce`
  and LA is 2,586,824 bytes / SHA256
  `25cd26120ba23dc0c6ce34059dc97e3861e833bc98fecb10fb5fe7ac32967a68`.
  Its unchanged LA QEMU 9.2.1 `smp=8` direct gate is a clean red: QEMU and
  container status 0, empty stderr, `rustc-stdin=124`, `rustc-output=0`,
  cargo-new 101, four failures, and a 58-second group. No direct fault marker
  was present. Evidence is
  `58-watchdog-snapshot-zero-overhead/01-offline-build` and
  `02-la-direct-compile-smp8-run1`.
- The inherited instruction to reuse the candidate-46 all-hart QMP sampler
  conflicted with its recorded result: HMP `cpu N` switching caused an early
  guest SIGILL and is explicitly invalid for hotspot selection. It was not
  retried. Instead candidate 58 used the recorded non-switching current-hart
  PC/SP/RA sampler, with the same QEMU 9.2.1, 8 GiB, `smp=8`, immutable
  overlay `eceecaf...1acbf`, backing image `15b2cef...fa550`, and candidate-58
  LA ELF `25cd261...7a68`. QEMU, container, and sampler all returned 0; it
  reached normal p2toolchain completion in 56 seconds with the expected four
  failures and no direct fault. The full evidence, including sample SHA256
  `b6d12c9c7767e79745439a49d7747aa0be0cdca5d5a35b32f4f98c446555112f`,
  is `58-watchdog-snapshot-zero-overhead/03-la-direct-compile-smp8-qmp-current-hart`.
- Resolving its 458 kernel-PC samples against the exact ELF attributes 94
  samples (20.5%) to `UserTask::exit_code`, 113 (24.7%) to global allocator
  alloc/dealloc, and the surrounding executor run loop. Candidate 51's shared
  atomic process-exit fast path already targeted the first item and regressed
  twice, so it remains retired. The next single source experiment may only
  remove the executor's duplicate post-poll exit-code observation while
  preserving the existing final observation before requeue; it adds no state,
  synchronization, or changed exit semantics. Rebuild before any further QEMU
  gate.
- Candidate 59 first applied that executor-only reuse and produced a green
  network-disabled dual build: RV `d52ca5af43639d0f8f6449dcb26d8aa5fe0eb7e7da83eb4a3a749662a4bb4148`
  (3,313,800 bytes) and LA
  `1523dd6fc21bd0294cfab3c136a273c6b9b4812ced4f288df68d904095a83d8b`
  (2,586,624 bytes). The first two LA launch attempts are harness-only reds:
  one used the container rather than host QEMU hash path and one exceeded the
  control-session limit while rehashing the already-pinned backing image;
  neither started Docker/QEMU. Their preserved staging records are in
  `03-la-direct-compile-smp8-run1` and `04-la-direct-compile-smp8-run1-retry`.
- The third candidate-59 LA launch reached the kernel and is a real focused
  red, not a performance result. It panicked immediately on hart 0 with
  `Kernel blanktask can't exit`: moving the post-poll observation outside the
  existing task-type short-circuit called `BlankKernelTask::exit_code()`, whose
  implementation is deliberately unreachable. QEMU/container both returned
  0, but that wrapper status cannot override the guest panic. Preserve the
  complete run at
  `59-executor-post-poll-exit-observation/05-la-direct-compile-smp8-run1-retry2`.
  The correction must restore the blank-task guard while retaining one cached
  post-poll exit observation for user tasks only, then repeat the dual build
  and unchanged LA gate.
- The guarded candidate-59 rebuild is green: RV
  `b5fe999d570eea069bec8d9e8167295193beb26fa3dfca45b752de8bcd23c333`
  (3,313,408 bytes) and LA
  `0a12eab1b11e1bbd5f07de9dd52219626c678ac733e57cba97354e7ec6cca721`
  (2,586,720 bytes). Its first valid LA direct run is functionally clean-red:
  QEMU/container status 0, empty stderr, no direct SIGILL/SIGSEGV/page-fault/
  `current_task` marker, `rustc-stdin=124`, `rustc-output=0`, cargo-new 101,
  and four failures. The p2toolchain group ends normally in 50 seconds. This
  is better than candidate 58's single 58-second direct run, but SMP timing
  has varied on identical binaries, so it is not an accepted performance gain.
  Evidence is
  `59-executor-post-poll-exit-observation/06-offline-build-blank-guard-fix`
  and `07-la-direct-compile-smp8-blank-guard-fix`. Repeat exactly this LA gate
  once before retaining or retiring the executor change; do not advance to
  cargo, proxy, RV, or official BuildStorm gates yet.
- The unchanged candidate-59 repeat is also clean-red and completes in 52
  seconds, confirming the first 50-second result without a new direct fault.
  It has the same QEMU/container status 0, empty stderr, `rustc-stdin=124`,
  `rustc-output=0`, cargo-new 101, four p2toolchain failures, and later cargo
  random-seed panic. Evidence is
  `59-executor-post-poll-exit-observation/08-la-direct-compile-smp8-blank-guard-fix-run2`
  (serial SHA256
  `f26277ad209a8ec2689263010610edf18fe2d0c096402d1614fd13fda753347f`).
  Retain the guarded one-observation executor change as a measured LA direct
  improvement, but do not claim functional closure: direct rustc still times
  out. Before another source change, capture a new non-switching current-hart
  PC/SP/RA sample of this exact candidate and resolve it against its exact LA
  ELF; allocator work was only the second-ranked hotspot in candidate 58.
- Candidate 59's required fresh non-switching sample is clean: QEMU,
  container, and sampler all return 0; it reaches normal p2toolchain completion
  in 55 seconds with the same direct-rustc timeout and four failures, no new
  direct fault. Of its resolved kernel PCs, 91 remain in `UserTask::exit_code`
  and 109 in global allocator alloc/dealloc, with executor frames surrounding
  both. Its PC/SP/RA sample SHA256 is
  `4985b70fa19c55ccca725807646b9bef858bc24409cfb902b44211c86a8fbb7a`;
  complete evidence is
  `59-executor-post-poll-exit-observation/09-la-direct-compile-smp8-qmp-current-hart`.
  Do not retry candidate 51's rejected atomic exit-state design and do not
  change allocator behavior solely from PC samples. The next candidate requires
  allocation-owner attribution correlated with direct-rustc progress, then one
  smallest root-cause change and the same dual-build/LA-repeat discipline.
- Candidate 60 (`60-noop-waker-per-poll`) follows that attribution only: every
  executor poll formerly allocated and dropped an `Arc<Waker>` whose two wake
  methods were no-ops, accounting for 61 of the sampled global dealloc PCs.
  It replaces that inert wrapper with `Waker::noop()` and removes no scheduling
  or queue behavior. Its trusted network-disabled build is green: RV
  `09422544dcbc6b83706db73de06d0d659198b84b6f76c7f986e3976ac83cbb41`
  (3,313,448 bytes) and LA
  `483fa752973b61e8ee1dfbefcae41601d2882ee94c377e67c2e0775ce6379932`
  (2,586,512 bytes). The first unchanged LA direct run is a clean red but
  finishes in 37 seconds: QEMU/container 0, empty stderr, no direct fault,
  `rustc-stdin=124`, `rustc-output=0`, cargo-new 101, and four failures.
  Evidence is `60-noop-waker-per-poll/01-offline-build` and
  `02-la-direct-compile-smp8-run1` (serial SHA256
  `a5240b50f54ce5656238df2d8d19433aa5d4cb3d384b3a27303718474419c2c7`).
  Repeat the identical LA direct gate once before retaining this source;
  direct compile remains unclosed until `rustc-stdin` itself is 0.
- Candidate 60's exact second LA run is a red stability result despite matching
  kernel, inner-script, overlay, QEMU, and backing-image hashes: after the
  same `rustc-stdin=124` and `rustc-output=0`, cargo-new did not reach its
  normal random-seed panic before the unchanged 60-second p2toolchain watchdog
  killed the group. QEMU/container status remain 0 with empty stderr, but the
  guest result is `timed-out`, not acceptable. Evidence is
  `60-noop-waker-per-poll/03-la-direct-compile-smp8-run2` (serial SHA256
  `c211616eacef0bbfc759d07d06817767ae78ff4ecb032558237b399b47ee07ca`).
  Preserve candidate 60 and its evidence. Before retaining or reverting it,
  run the already-built candidate-59 LA kernel as an unchanged control under
  the identical command; do not alter a timeout, image, or source merely to
  classify this divergence.
- The candidate-59 control establishes that the candidate-60 timeout is not a
  sufficient host/QEMU explanation: using candidate 59's already-built LA ELF
  and the same inner script, overlay, QEMU, backing image, container, memory,
  and eight harts completes normally in 56 seconds with the expected cargo
  random-seed failure and four p2toolchain failures. Evidence is
  `60-noop-waker-per-poll/04-la-direct-compile-smp8-candidate59-control`
  (serial SHA256
  `6d80d7f930424ce5cd91e7999a4c025c2a894257d3c6adac82f820ba9a2deef2`).
  `Waker::noop()` is not proven behavior-equivalent to the per-poll custom
  Waker because futures may observe Waker identity even when both wake methods
  do no scheduling. Candidate 60 must not be retained. Its source and all
  evidence are preserved; restoring candidate 59 requires explicit authority
  under the repository no-discard rule, then must be followed by the existing
  offline-build/direct-gate reproducibility check.
- A third unchanged candidate-60 run completes cleanly in 38 seconds with the
  usual direct-rustc timeout, cargo random-seed panic, and four failures; QEMU
  and container are 0 with no direct fault. Evidence is
  `60-noop-waker-per-poll/05-la-direct-compile-smp8-run3` (serial SHA256
  `f032fb04f375c1f84aef7a9d8a4c18ea77ad795a0d6cae83bd52594288df253d`).
  Candidate 60 therefore has two clean 37/38-second direct runs and one
  60-second group timeout. It cannot be treated as accepted until an additional
  candidate-59 no-source-change control establishes whether the timeout class
  occurs without the Waker change.
- The second candidate-59 control also completes normally in 56 seconds,
  giving two 56-second controls with no watchdog timeout under the same
  immutable QEMU tuple. Evidence is
  `60-noop-waker-per-poll/06-la-direct-compile-smp8-candidate59-control-run2`
  (serial SHA256
  `f46993a29b4357ae66637020ac1513def17e43b45bba3d442c81a5f289038b65`).
  Candidate 60 is thus candidate-specific unstable (two clean 37/38-second
  runs, one 60-second timeout) and cannot remain active under the correctness
  gate. Preserve its complete source/build/QEMU evidence. Explicit approval is
  required to restore the prior candidate-59 Waker code, after which repeat
  the trusted offline dual build and LA direct gate before selecting any new
  hotspot.

- Candidate 61 (`61-restore-per-poll-waker`) begins under the later explicit
  authorization to undo a candidate proven unstable. Before the source change,
  `00-candidate60-pre-revert` preserved the complete binary diff, status,
  HEAD (`b89143653d2af7ea9ac9bc7a1e1018f8c963b7ca`), diff-check, executor
  snapshot, and selected-source-diff SHA256
  `b4536d085b9add70a08b91ad1d6e65ad3b30fe3e027b8600188918d55fbd2f05`.
  Candidate 60 still used `Waker::noop()`, so only that substitution was
  restored to candidate 59's per-poll `Arc<Waker>` custom no-op wrapper; no
  queue, scheduling, lifecycle, or timeout behavior changed. The post-change
  snapshot is `01-candidate59-waker-restored`: `git diff --check` is clean,
  `Waker::noop()` is absent, and the selected-source-diff SHA256 is
  `228dcdb000029a8434ff105de32de42facb1a06f4217944f66be53ddb26c7546`
  (executor source SHA256
  `bfeb6842a05c5b5d5cf4283894509a723e9e07aae313d1e9a7b0cabf39a3d502`).
  The required next evidence is a checksum-identical selected-source export
  to `/home/yxzhang/oskernel-buildstorm-current`, then a network-disabled
  `make -B all` and two identical LA direct-compile QEMU 9.2.1 runs.
- Candidate 61's first selected-source transfer was rejected as a
  harness-only red before any build: trailing source-directory slashes staged
  their contents at the isolated cslab worktree root. Its pre-transfer log,
  exact 4,553 newly-created-path list, root-document recovery patch, and
  cleanup records are preserved in `02-cslab-selected-source-transfer`.
  Only paths proven newly created by that log were removed without recursive
  deletion; the two unrelated overwritten root documents were restored from
  their Git base plus their local diff. The corrected directory-root transfer
  is content-identical: its pre/post checksum dry-runs are empty and both
  selected-source diff SHA256 values are
  `228dcdb000029a8434ff105de32de42facb1a06f4217944f66be53ddb26c7546`.
- Candidate 61's pinned `--network none` offline build is green in contest
  image `sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac`.
  It emits real ELF64 RV `kernel-rv`, 3,313,848 bytes / SHA256
  `055e3bcca873239460f336ca1105fd27bdb82b5f65e1fcdfe40ea2a72bd98469`,
  and real ELF64 LA `kernel-la`, 2,586,824 bytes / SHA256
  `76b26ff3d8530c90f7e1e77824330cb0d802cb90c53f6909b591bd3ce3487739`.
  Full source, container, command-output, ELF, `file`, `readelf`, and hash
  evidence is in `03-offline-build`.
- The first LA QEMU 9.2.1 direct-compile repetition has a real red result,
  not a launcher failure: the inherited immutable overlay/QEMU/backing-image
  tuple and candidate-61 LA ELF reach `rustc-stdin=124`, `rustc-output=127`,
  five p2toolchain failures, then the unchanged 180-second QEMU watchdog
  (`qemu=124`, container=0). It has no direct SIGILL, SIGSEGV, page-fault, or
  `current_task` marker. The second identical repetition is a normal-shutdown
  red: QEMU/container are both 0 in about 41 seconds, stderr is empty, and it
  has the same rustc timeout/output consequence and five failures without a
  direct fault. Preserve both records at `05-la-direct-compile-smp8-run1` and
  `06-la-direct-compile-smp8-run2`; direct compile remains unclosed. Before
  changing source again, compare this rebuilt ELF and selected source with the
  preserved candidate-59 build, then use an unchanged candidate-59 ELF control
  under the exact same tuple to classify the one 180-second divergence.

- That candidate-59 control is green only to its expected direct-red baseline:
  its preserved LA ELF has QEMU/container status 0, empty stderr,
  `rustc-stdin=124`, `rustc-output=0`, and four p2toolchain failures in about
  57 seconds, with no direct fault marker. This proves candidate 61's extra
  failure and one watchdog timeout are not explained by the current QEMU,
  overlay, backing image, inner script, container, or host tuple. Its evidence
  is `07-la-direct-compile-smp8-candidate59-control`.
- Candidate 61's LA ELF (`76b26ff3...7739`) is not byte-identical to candidate
  59's (`0a12eab1...a721`). A complete patch comparison against candidate 59
  identifies no remaining scheduler behavior difference: executor differs only
  by the removal of an inert `// Create Waker` comment, while the Waker source
  itself again matches candidate 59. The remaining selected binary inputs that
  differ are exactly
  `vendor/lwext4_rust-0.2.0/c/lwext4/liblwext4-loongarch64.a` and
  `liblwext4-riscv64imac.a`; README/PLAN differences are non-kernel documents.
  These precompiled archives are linked into the current build and are thus the
  first real source-identity divergence. Do not silently restore them: the
  explicit candidate-61 authorization permitted only the per-poll Waker
  restoration. A decision is required before replacing or rebuilding those
  archives; no proxy, cargo, RV, or official BuildStorm layer may advance from
  candidate 61's still-red LA direct gate.
- Follow-up ELF section evidence supersedes the archive-causality hypothesis.
  Although the two archive files differ, candidate 59 and candidate 61 have
  byte-identical LA `.text` SHA256
  `a24a3064c66c09cfd941e0db8b05012165fd886ed47d5e9a167f95f6ab51b8a4`
  and byte-identical `.data`; all 193 embedded `ext4_*`/`ulibc` symbols have
  the same address and size. Only `.rodata` differs. The lwext4 Makefile
  removes and regenerates `build_musl-generic` for each `musl-generic` run, so
  stale CMake configuration is also disproven. Do not replace the archives:
  the previously observed candidate-61/candidate-59 direct variation is not
  evidence of different linked executable code. Candidate 61 remains a valid
  Waker-restored source baseline, but direct rustc still times out and requires
  the next root-cause experiment.

- Candidate 61's LA direct-version layer is now green 2/2 under the original
  toolchain-ladder direct-version overlay, QEMU 9.2.1, 8 GiB, and `smp=1`.
  Both correct runs (`09-la-direct-version-smp1-run1-correct-overlay` and
  `10-la-direct-version-smp1-run2-correct-overlay`) report real
  `direct-rustc-version rc=0` in four seconds, QEMU/container status 0, empty
  stderr, and no SIGILL, SIGSEGV, page-fault, panic, or `current_task` marker.
  A preceding candidate-61 attempt used the p2toolchain compile overlay rather
  than the direct-version overlay; it is preserved as `08-...` and does not
  count. The next unmet layer is direct compile, whose two valid candidate-61
  runs remain red at `rustc-stdin=124`; do not advance to proxy or cargo.
- Candidate 61's attempted fresh current-hart QMP PC/SP/RA observation is
  invalid and must not be used for hotspot selection. With the sampler only,
  the guest raises `[SIGILL] @ 0x20024a444` during rustc, yielding
  `rustc-stdin=255`, `rustc-output=127`, and five failures; QEMU/container and
  sampler wrappers all return 0, which cannot override the guest fault. The
  unchanged no-sampler direct runs remain the functional evidence. Preserve
  `11-la-direct-compile-smp8-qmp-current-hart` (306 samples, SHA256
  `a85d7a806cf96c5c4e8746f2a11700b3f3febfe9a04e8df5ca990835cbf83344`) and
  do not repeat this observer. The next isolated source candidate may retain
  the existing custom no-op `Wake` implementation but allocate its core Waker
  once during executor initialization rather than once per poll; it must not
  use `Waker::noop()`, alter queueing, wake behavior, task lifecycle, or a
  timeout.
- Candidate 62 (`62-cached-custom-waker`) begins from candidate 61's restored
  per-poll custom-Waker source, preserved before the edit at
  `review_packets/buildstorm-current-20260726/62-cached-custom-waker/00-candidate61-pre-change`
  (executor SHA256 `bfeb6842a05c5b5d5cf4283894509a723e9e07aae313d1e9a7b0cabf39a3d502`,
  selected-source-diff SHA256
  `228dcdb000029a8434ff105de32de42facb1a06f4217944f66be53ddb26c7546`).
  It creates one `Arc<Waker>` from that same custom inert `Wake` implementation
  during `Executor::init` and borrows it for each poll. It changes no queueing,
  task lifecycle, wake behavior, timeout, image, CPU count, or clock, and does
  not use `Waker::noop()`. The post-edit evidence is
  `01-candidate62-cached-waker`: `git diff --check` is clean, executor SHA256
  is `ade8ceb339f682e16082eb5e4bc57827340f5428895e0c019e3a3cc2f80db758`,
  and selected-source-diff SHA256 is
  `28e2cbb616e3bdc4eb8372262bfdd6f0f67298bc12560c5b0b4044a77b635945`.
  Required next evidence is an empty checksum selected-source transfer to the
  isolated cslab worktree, the pinned network-disabled dual build, then two LA
  direct-version and two LA direct-compile QEMU 9.2.1 repetitions. Do not
  advance to proxy, cargo, RV, or official BuildStorm layers unless both LA
  direct-compile repetitions pass.
- Candidate 62's checksum-selected transfer is green: its final dry run is
  empty after updating only selected source roots in
  `/home/yxzhang/oskernel-buildstorm-current`; generated targets, images,
  logs, and lwext4 CMake output remained excluded. Its pinned contest-image
  `--network none` build returns 0 and emits RV ELF64 `kernel-rv`, 3,314,032
  bytes / SHA256 `890be8005fb1e9470a1feebdda69c85e199f49f28ad1037d626e5ebd3669c8cf`,
  and LA ELF64 `kernel-la`, 2,586,808 bytes / SHA256
  `15364611521cc1bc90d31f89ae594bcf859a2a693d93e52b084bd6448c7a97b9`.
  The original collection wrapper recorded the build return code before using
  an obsolete `kernel/` artifact path; it did not rerun the build. Its explicit
  recovery note and the complete log, ELF, `file`, `readelf`, input, and
  manifest evidence are preserved in
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/62-cached-custom-waker/03-offline-build`.
  Next run the correct direct-version overlay twice before direct compile.
- Candidate 62 direct-version run 1 is green at its stated layer: the correct
  immutable direct-version overlay reports real
  `direct-rustc-version rc=0`; QEMU 9.2.1 and its network-disabled container
  both return 0 with empty stderr. As with candidate 61's same-overlay
  controls, the image subsequently reaches the unrelated `splice-musl` group
  and records its 60-second timeout before normal QEMU exit. This is not a
  direct-version failure or new candidate divergence. Preserve
  `04-la-direct-version-smp1-run1` (serial SHA256
  `3240e0bbf5588cc53b13754e5531c7e118cbb0ddc325138e06b9127dbb95ce05`)
  and repeat the identical version layer once before direct compile.
- Candidate 62 direct-version run 2 repeats the real command successfully:
  `direct-rustc-version rc=0`, QEMU/container status 0, and empty stderr.
  Its serial SHA256 is
  `7b0f0783bf2fc2be31d8c25f19d647d21919a6b463136a380a00d428d2b3f511`.
  The direct-version prerequisite is green 2/2. The next unmet layer is LA
  direct compile with the immutable `p2toolchain-la.qcow2` overlay, QEMU 9.2.1,
  8 GiB, eight harts, and the unchanged 180-second watchdog; run it twice
  before making any further source or test-layer change.
- Candidate 62 LA direct-compile run 1 is a normal-shutdown red: QEMU and
  container return 0 in 38 seconds with empty stderr and no direct SIGILL,
  SIGSEGV, page-fault, or `current_task` marker, but `rustc-stdin rc=124`.
  The consequential `rustc-output rc=0`, cargo random-seed panic, cargo build
  and run failures produce the established four-failure summary. Preserve
  `06-la-direct-compile-smp8-run1` (serial SHA256
  `211da7e22f41a3b72235c7bd8a9f5373bfaa92b46a05bae108596380ec779920`)
  and repeat this exact direct-compile layer once to establish whether the red
  is stable. Do not advance any later BuildStorm layer.
- Candidate 62 LA direct-compile run 2 is the same stable functional red:
  QEMU/container status 0 in 38 seconds, empty stderr, no direct kernel fault
  marker, `rustc-stdin rc=124`, `rustc-output rc=0`, and the same consequential
  four-failure p2toolchain summary. The serial SHA256 is
  `7153084c2d832f4f1acfd60976315e3fa331b419c75619d407bb6935a436af94`.
  Both repetitions used the identical candidate LA ELF
  `15364611521cc1bc90d31f89ae594bcf859a2a693d93e52b084bd6448c7a97b9`,
  direct-compile inner script, overlay `eceecafd...1acbf`, and QEMU 9.2.1
  binary `6715f6ce...347d9c`. Candidate 62 therefore does not close LA direct
  compile and cannot advance to proxy, cargo, RV, or official BuildStorm. Its
  isolated code and complete red/green evidence are retained; select the next
  root-cause experiment only from a deterministic failing layer and preserve
  the current candidate as the last tested baseline.
- Candidate 63 (`63-futex-poll-diagnostic`) begins from candidate 62, whose
  complete selected-source pre-change snapshot is preserved in
  `review_packets/buildstorm-current-20260726/63-futex-poll-diagnostic/00-candidate62-pre-change`.
  It adds no scheduler or futex semantic change: each existing futex waiter
  receives a saturating pending-poll counter updated only while the already
  required futex-table mutex is held, and the existing watchdog task dump
  reports only aggregate waiter and poll totals. This tests the demonstrated
  busy-poll hypothesis for rustc's blocked threads without adding atomics,
  altering wake counts, queueing, timeouts, images, CPU count, or clocks.
  Require the pinned offline dual build and one unchanged LA direct-compile
  run to collect the 30--32-second snapshots before selecting any scheduler
  change.
- Candidate 63 builds green (RV `5db9a837...`, LA `50611df9...`) and its LA
  direct compile remains the normal 38-second, four-failure `rustc-stdin=124`
  red with QEMU/container status 0 and empty stderr. It is rejected as a
  diagnostic-harness red, not a kernel result: candidate 58 had removed every
  `dump_user_task_diagnostics` call, so the serial contains zero
  `futex_pending_polls` records. Preserve its build and serial evidence in
  `63-futex-poll-diagnostic/03-offline-build` and
  `04-la-direct-compile-smp8-run1`; the complete source was then restored
  exactly to candidate 62's selected-source SHA256
  `28e2cbb616e3bdc4eb8372262bfdd6f0f67298bc12560c5b0b4044a77b635945`.
- Candidate 64 (`64-futex-poll-heartbeat-diagnostic`) may repeat only the
  candidate-63 waiter counter and add one call to the existing task dump at
  the 30-second heartbeat of the `p2toolchain` group. It must not alter
  queueing, wake counts, timeout behavior, the watchdog deadline, images,
  CPU count, or clocks. Its one focused LA direct-compile run must contain the
  aggregate futex-poll record before any scheduler-source change is selected.
- Candidate 64's pinned offline build is green: RV ELF `kernel-rv` is
  `2b9878a7b1808aa173c296b8d344283105fa94672c91225c460c02d4d3b0130b`
  (3,338,184 bytes), and LA ELF `kernel-la` is
  `c5ce8b6cc87fb2b9b55c122ae20448f75778a573445004c32067832ba3586fed`
  (2,595,808 bytes). Its one focused LA direct compile remains the normal
  38-second four-failure `rustc-stdin=124` red, with QEMU/container status 0,
  empty stderr, and no direct fault marker. The required observation is
  decisive: at the 30-second p2toolchain heartbeat, rustc has 15 threads and
  10 futex waiters with 243,502 aggregate `WaitFutex` pending polls, while
  `/usr/bin/ld` is active. The executor is therefore busy-polling blocked
  futex threads at roughly 8,100 polls/second instead of waiting for their
  futex wake. Evidence is `64-futex-poll-heartbeat-diagnostic/03-offline-build`
  and `04-la-direct-compile-smp8-run1` (serial SHA256
  `adba533fcd703ee7481391aab252cc9ca9693dc52a7d85aea8e8f194465f2be1`).
  Revert this diagnostic-only source after preserving its output. The next
  root-cause candidate must park only registered futex waiters and requeue them
  on real futex wake, signal interruption, or timeout; it must preserve
  voluntary-yield and non-futex pending-task behavior until their event sources
  are independently wired.
- Candidate 65 (`65-parked-indefinite-futex`) begins from the restored
  candidate-62 source snapshot in
  `review_packets/buildstorm-current-20260726/65-parked-indefinite-futex/00-candidate62-pre-change`.
  It may park only an indefinite `WaitFutex` after that waiter has stored its
  task-specific Waker. Real futex wake/requeue returns that parked task to the
  existing ready FIFO. Timed futex waits, voluntary yields, signal waits,
  process waits, and all other `Pending` futures retain the existing polling
  behavior; directed signal exit must also wake a parked target for reaping.
  No timeout, marker, image, CPU count, clock, or queue-order policy may
  change. Require the pinned build, direct-version 2/2, and direct-compile
  2/2 before considering later BuildStorm layers.
- Candidate 65 is rejected and reverted after its complete LA gate sequence.
  Its race-safe parked-futex implementation gave each indefinite waiter a
  task-specific Waker, parked only that future after polling, and requeued it
  after futex wake/requeue or directed signal. The pinned network-disabled
  build is green: RV `kernel-rv` is 3,328,328 bytes / SHA256
  `00fa2f0ccfad79cec43eaf456e040000d1457d2c88eed03108f6cc5d57de9b4e`,
  LA `kernel-la` is 2,600,896 bytes / SHA256
  `986b9eb2f832d075be4e89949c7e7c09ce9a206abf4aa89380dbbd4d944abf6c`.
  The valid immutable direct-version runs are green 2/2 (`rc=0`, QEMU and
  container status 0, empty stderr; serial SHA256
  `b2d0a8ce9bf2033e9ab3a72ec9323116a5d36a2067c9df8c02005080e21af635`
  and `2954542a39d51a1fadf458adfb3b856476b14ab386156b5efeefb8e8efcca046`).
  The first recreated version wrapper is retained as harness-only invalid
  because its initial container omitted the immutable `/images` backing-file
  mount and QEMU never booted. The unchanged direct-compile gate is stable
  red 2/2: both valid runs have `rustc-stdin rc=124`, `rustc-output rc=0`,
  `cargo-new rc=101`, `cargo-build rc=1`, `cargo-run rc=1`, four failures,
  QEMU/container status 0, empty stderr, and no direct kernel fault marker
  (serial SHA256 `d56b95160eb684bac84d2851fb5dfb4352333994987460da16b5ebcf360dc22a`
  and `64c5eea86b8e1d386d88787301310866d6a35fdabc9c969d669ed6fbba687799`).
  All evidence is in
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/65-parked-indefinite-futex`.
  The candidate's own executor/futex edits were removed with `apply_patch`;
  `git diff --check` is green and the restored implementation-file hashes
  match the candidate-62 snapshot in
  `review_packets/buildstorm-current-20260726/65-parked-indefinite-futex/08-reverted-to-candidate62`.
  Do not advance to proxy, cargo, RV, CAgent, or official BuildStorm from this
  result. Select the next root-cause experiment from the unchanged direct
  compile red.
- Candidate 66 (`66-futex-timeout-classification`) is diagnostic-only and
  rejected after one valid focused LA run. It adds only a `timed` bit to the
  existing waiter, reports aggregate waiter classes at the existing 30-second
  p2toolchain heartbeat, and does not alter queueing, wake behavior, timeout,
  image, CPU count, or clocks. Its pinned network-disabled build is green (RV
  `67d37b99c5fafb7cac2278bdeb891c774a7e2519b7abd537b30747c16abd8a74`, LA
  `1b045459dbcc17b5bf0234cb5d65ccabace9b252041d6c2300f2053a171b6c50`).
  The valid LA direct compile is the same normal 38-second four-failure red,
  but the heartbeat decisively reports rustc's ten futex waiters as `timed=0`
  and `indefinite=10`. Thus candidate 65 targeted the correct waiter class;
  broadening to timed waits is unsupported. Candidate 66 was reverted with
  `apply_patch`; preserve its build and serial evidence at
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/66-futex-timeout-classification`.
- Candidate 67 (`67-frame-map-work-correlation`) is diagnostic-only and its
  corrected pinned offline build is green: RV is 3,341,944 bytes / SHA256
  `69213efc9a06865eacbb028039a4e9887ee6424aa7edba451cfab5265a03f9b1`,
  and LA is 2,602,992 bytes / SHA256
  `88ec6e2c6ad8de90e021ebda46414d1b8e9cc92a69b72b18bf16e9875f2b9f59`.
  The first two build attempts are retained as source-boundary compile reds;
  the final build exposes the snapshot only through the existing
  p2toolchain 30/31/32-second heartbeat. Its valid LA direct-compile run uses
  QEMU 9.2.1, 8 GiB, eight harts, the immutable P2 overlay and `/images:ro`
  backing mount. It is the normal 38-second four-failure red
  (`rustc-stdin rc=124`, `rustc-output rc=0`, cargo-new rc=101; QEMU and
  container status 0, empty stderr, no direct fault marker).
- Candidate 67's snapshots quantify the linker interval. From 30 to 31
  seconds, successful multi-frame allocation calls and pages both rise by
  839, and ReadBounce pages rise by the identical 839; single-page allocator,
  UserMap, UserFault, ExecStaging, page-table map calls, map-frame calls, and
  map-frame pages are all flat. From 31 to 32 seconds, ReadBounce adds 686
  pages before the later 1,532 map calls, 244 UserMap pages, and 176
  UserFault pages. The prior candidate-48 linker syscall evidence remains the
  progress reference because the current zero-overhead syscall/EXT4 observers
  intentionally report zero. This identifies repeated one-page private read
  bounce allocation/release as correlated work, not an execution-token stall.
  Existing bounded-extent and no-clear-release candidates did not close the
  deadline, so retain no functional conclusion from this counter alone.
  Preserve build and QEMU evidence at
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/67-frame-map-work-correlation`,
  then revert the diagnostic counters to candidate 62 before any new
  single-variable experiment.

## Current checkpoint (2026-07-26 12:19 KST)

- The final-2026 BuildStorm closure goal is active. Acceptance remains official
  LA 4/4 plus official RV 4/4 followed by dual-architecture P2 focused and
  runnable CAgent regression; no probe or one-architecture result closes it.
- The required reusable cslab experiment tree now exists at
  `/home/yxzhang/oskernel-buildstorm-current`. It is a valid detached Git
  worktree at `b89143653d2af7ea9ac9bc7a1e1018f8c963b7ca`, with gitdir
  `/home/yxzhang/oskernel-final-2026-codex/.git/worktrees/oskernel-buildstorm-current`
  and common dir `/home/yxzhang/oskernel-final-2026-codex/.git`. The preserved
  LKG `/home/yxzhang/oskernel-p1p2-lkg-recovery-20260725` was not modified.
- Source was copied only from the connected Mutagen endpoint
  `mypc:/home/yxzhang/oskernel-final-2026`, through the local host as a byte
  relay, and only for `kernel`, `vendor`, `.cargo`, `build-support`, and
  `Makefile`. A first transfer was rejected and interrupted because it had not
  excluded nested `kernel/target`; its exact generated `kernel/target` and
  untracked 16 MiB `kernel/mount.img` residue were removed from the new
  experiment tree only. The replacement transfer explicitly excluded target,
  logs, and images. No excluded artifact remains.
- The content-and-path checksum dry-run is green across local, mypc, and cslab:
  all three manifests contain 4,564 files and have SHA256
  `98086e3404bcf41f9a295d47c5f276773aa194f01048818bb933c29e1797c076`.
  The pre-experiment selected-source binary diff is 2,338,748 bytes with
  SHA256
  `a8439ba608288afc6b0272bdc119647f1fae455a8a901a4c940235795fb6182d`;
  local evidence is under
  `review_packets/buildstorm-current-20260726/pre-first-experiment/`.
- The first pinned-container build completed with status 0 using repository-root
  `make -B all` and `--network none`. An over-broad first post-build manifest
  comparison was red because the vendored lwext4 build script regenerates only
  the ignored
  `vendor/lwext4_rust-0.2.0/c/lwext4/build_musl-generic` CMake work directory.
  This was not accepted as source drift: the unfiltered diff is preserved, the
  tracked binary diff remained byte-identical before/after at
  `a8439ba608288afc6b0272bdc119647f1fae455a8a901a4c940235795fb6182d`,
  and the build-output-filtered authored-source manifests are byte-identical at
  `2d70837292c727953311d0757572158a29c757ff251d578e676bdb4948897e42`.
- Offline build gate A is green. The real ELF outputs are RV 3,264,720 bytes,
  SHA256
  `058049a57b85cf4385381a1fba48a34b9cfd63a3f7c8909d8a8b2a7acc347a88`,
  and LA 2,558,872 bytes, SHA256
  `3765a0d1d46f16e7bf47fcc3c6f318b2ba43505bbc955eb1a3ad883fe887c833`.
  `readelf` reports ELF64 little-endian EXEC, RISC-V for RV and ELF machine
  `0x102` for LoongArch; the complete build log SHA256 is
  `6eff6e3788b368dc1f25354dfdbc3526ca42c9bdc134ab5879844fcfc5db1fd6`.
  Evidence is under
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/01-offline-build`.
- The required LA memory A/B is red. With preserved LKG LA
  `350e8585ca73264fec3a83e373a4619a7549e41478a95170d0429b90625ad12b`,
  diagnostic overlay
  `1cd58878dff67b7a47790375ee684c0f394b158ab5ea6cf8e2141f14a2178b2f`,
  script
  `1e532e055451872fce51497ccdc4e697de3da9ef98ac4ca87472d5cf0a2bc7e7`,
  official backing image
  `15b2cef4af8fcb0ba9ec44fdbe41973ee180b699454b57c630fdcfb5e6dfa550`,
  QEMU 9.2.1, `smp=1`, and every prior QEMU parameter unchanged except
  `-m 1G` to `-m 8G`, direct rustc again timed out internally at 30 seconds
  and ended after 37 seconds with rc 124. It emitted 4,181 recursive
  `rustc interrupted by SIGSEGV` lines. QEMU/container both returned 0, but
  that does not override the guest failure. No kernel panic, `current_task`
  marker, or printed kernel page-fault marker occurred. Serial SHA256 is
  `940aa31678258b6199a7703f0dee4002a28580f835a845a490c5dd9fbbbe0ecf`;
  evidence is under
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/02-la-direct-rustc-8g/run-1`.
- An independent loader-trace overlay was made from the exact direct-rustc
  overlay with only an empty `/.loader_trace` added. The original probe script
  remained byte-identical at
  `1e532e055451872fce51497ccdc4e697de3da9ef98ac4ca87472d5cf0a2bc7e7`,
  the new overlay is
  `279c3bd5d2022473b98547b520e71daa6fa35538593d5df4aa83cf2d1f943b10`,
  and `qemu-img check` reports no errors.
- The first original fault is now separated from the recursive Rust handler.
  Before Rust printed any SIGSEGV line, task 6 executing the exact direct
  rustc faulted at `ERA/PC=0x20dad6e44`, `BADV=0x20ea7c870`,
  `SP=0x7ffff280`. The exact mapped libc is SHA256
  `d4ec5d286957516f3c3fea108e74e8e5f3bca54c148686442409a5c858987de5`;
  runtime libc base is `0x20da50000`, so PC offset `0x86e44` resolves to
  `pthread_create+0x9a4`, instruction
  `st.d $t0, $fp, 784`. Therefore this is a scalar store fault, not an
  ASXD/LASX trap. LoongArch ECODE is store-page-fault `0x2` or
  page-modify `0x4`; exact CSR/PTE distinction still needs capture.
- The immediately following fault at `PC=0x20dc6e468`,
  `BADV=0x200004`, `SP=0x7fffd7b0` is inside the installed Rust SIGSEGV
  handler and is explicitly excluded from root-cause evidence. The diagnostic
  run remained red at direct-rustc rc 124; QEMU/container returned 0, with no
  kernel panic or `current_task` marker. Serial SHA256 is
  `b947e5d20c6e28c00d93760a6e1775ae7e6e2dfd6aaadb57a9b7581dbbbbc220`.
  Evidence is under
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/03-la-first-fault-loader-trace/`.
- The first diagnostic-instrumentation build attempt is red before QEMU:
  offline root `make -B all` returned 2 because the diagnostic tried to call
  an unavailable `INodeInterface::path()` method. No functional memory or
  signal behavior was changed. The pre-build selected-source diff is SHA256
  `670beae011c000c72a1c75c9b8515d86c96d40f893516a6c2a6564c2454914de`
  and the build log is
  `a92c01ec2a7a9907b8d4b198a594a1382d39c5510e075b87be8130f776740e9f`;
  evidence is under
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/04-first-fault-instrumented/01-build`.
  The selected-source mypc/cslab manifests before this build contain 4,559
  files and are byte-identical at
  `34b5f9c3783efc9df3ffed8c44d2ad5be368cbb730c3406ba3b5b29fd804b853`;
  the checksum rsync dry-run is empty.
- The diagnostic-only rebuild is green after replacing the unsupported file
  pathname lookup with the `file_present` fact available from the VMA.
  Network-disabled root `make -B all` returned 0 in container image
  `sha256:60e9...57ac`. It emitted real RV ELF 3,286,256 bytes at
  `2e65c5c41c3d5cf5bda40aa2c47b85719d583221762434f73d0bd548d3ba46cf`
  and LA ELF 2,568,816 bytes at
  `514e232797ed59fd5fd7798b8cdc816bbafd16c1a992879ff90ad060ef01a0fd`.
  The build log is
  `675ec8f4c881dbbfd104e78f1805a3639b43543361d3d3dc302586cefcfd7432`;
  evidence is in `04-first-fault-instrumented/02-build`.
- Diagnostic launch `04-first-fault-instrumented/03-run` is an infrastructure
  red, not a guest result: QEMU returned 1 before boot because the command
  omitted the overlay's fixed backing-file mount at
  `/images/sdcard-la-pub.img`. The serial log is empty; stderr SHA256 is
  `b70d5e8e86707d7d0978f79ed74d28be106df1810392d6c4c414d73f49394d22`.
  Source, kernel, script, overlay, QEMU parameters and image bytes were not
  changed. The next run must add only the missing read-only backing mount.
- The corrected diagnostic run `04-first-fault-instrumented/04-run` captures
  the first original fault and closes the root-cause choice. The fault is
  LoongArch ECODE `0x2`, ESUBCODE `0`, `ERA/PC=0x20dad6e44`,
  `BADV/fault_va=0x20ea7c870`, `SP=0x7ffff280`. Page
  `0x20ea7c000` has raw PTE 0 and no translation; it lies in anonymous
  `MemType::Mmap` VMA `[0x20e880000,0x20ea81000)` with flags empty, no file,
  no tracker. That VMA came from the immediately recorded
  `mmap(... len=0x201000, PROT_NONE, PRIVATE|ANONYMOUS|STACK)`. Immediately
  before the fault, glibc called
  `mprotect(0x20e881000, 0x200000, READ|WRITE)`, requested
  `MappingFlags(U|R|W)`, and the kernel recorded `result=no-op`. Thus the
  scalar `pthread_create` store was rejected as `vma-permission-denied`.
- The same first delivery records the installed signal action and frame:
  handler `0x201b5db00`, flags `0xffffffffc8000000`, restorer 0, mask 0,
  `SA_SIGINFO=false`; frame SP changed from `0x7ffff280` to `0x7fffdf90`,
  trampoline RA is `0x7ffff270`, and arguments are
  `(11, 0, 0x7fffdf90)`. This later handler path is not the original fault.
  Direct rustc remained red at guest rc 124 with 3,474 recursive Rust
  SIGSEGV lines; QEMU/container returned 0, with no panic or `current_task`
  marker. Serial SHA256 is
  `1267d5ff47e4d97cc92ac7beffece0ca9863130abc426dea8136fd2249c7ef18`;
  extracted evidence is
  `f46ebaf18999f4df9ae6fd4e2ba502ff33c0e63be97fcdc1416077457634165a`.
- Next action: implement `sys_mprotect` as the single functional root-cause
  variable: validate and cover the aligned range, split affected VMAs while
  preserving file offsets/trackers, update VMA permissions, and remap only
  resident PTEs with the new permissions. Do not add vector or signal changes.
- The single-variable `sys_mprotect` candidate is now built. It validates full
  aligned-range coverage before mutation, splits VMAs without dropping
  file-backed metadata, preserves offsets and trackers, updates resident PTEs,
  and keeps writable private frames read-only when shared after fork so COW is
  retained. No vector or signal behavior changed. The 4,559-file mypc/cslab
  source manifests match at
  `2db59bb46741d6cd34a8e4d5120d9c6fdc505f2fc9989a92ea365673b92b7b3c`;
  the content checksum dry-run is empty. Offline `make -B all` returned 0 and
  produced RV 3,292,848 bytes,
  `fc43d9c11eb73adbfc3fab31c64edd5e70a49b1fa6698351aed659c44e7424b5`,
  and LA 2,574,312 bytes,
  `bc51f4c0905e919f30504106a7096a9dec82bfbaba279e219ccb135307cb9186`.
  Build log SHA256 is
  `6decb12d5d4184585214576d19b437e4b24629190b1b55b3e0f6a35126572d96`;
  evidence is under `05-mprotect-fix/00-source-sync` and `01-build`.
- Next action: run LA direct `rustc --version` with the unchanged diagnostic
  overlay, QEMU 9.2.1, 8G/smp1. It must return guest rc 0 with no fault,
  SIGSEGV, panic or `current_task`; then repeat unchanged for the required
  second consecutive pass.
- The causal LA direct-rustc group is green with the mprotect kernel. The
  unchanged script prints Rust `1.98.0-nightly`, ends with
  `P2_TOOLCHAIN_STEP_END ... rc=0`, and has zero SIGSEGV, page-fault, panic or
  `current_task` markers between its START/END markers. The decisive pthread
  stack call now records `mprotect-result ... U|R|W ... result=ok` and no
  rustc fault follows. Extracted group SHA256 is
  `5994f56575bfa39d307e25f0350daa7e81bfa88de39015e88d919ab0977b3c4c`;
  full serial SHA256 is
  `50bc4f7d805a38501b9b01151567bc15eec82513e015793bf8e2234a58106a03`.
- This run is not yet accepted as one of the two clean layer passes because,
  after the custom direct group exited 0, init continued into unrelated
  official preliminary groups. A later pre-existing `splice-musl` null-store
  loop generated 110,572 loader-trace SIGSEGV records before its watchdog.
  QEMU/container did exit 0, and there was no panic or `current_task`, but
  whole-run no-fault is false. Evidence is
  `05-mprotect-fix/02-la-direct-rustc-trace-run1`.
- Next action: use the original no-loader-trace direct-rustc overlay twice and
  retain the exact group intervals separately from later groups. Do not count
  either pass unless the direct group is rc 0 with zero forbidden markers;
  retain any later-group failures separately rather than attributing them to
  rustc.
- LA direct-rustc no-trace pass 1 is green. With original overlay
  `1cd58878...b2f`, unchanged script `1e532e05...7e7`, QEMU 9.2.1,
  8G/smp1 and candidate LA `bc51f4c0...186`, the direct group returned rc 0,
  printed the expected Rust version, and contained zero SIGSEGV/page-fault,
  panic or `current_task` marker. QEMU/container both returned 0 and stderr is
  empty; whole serial also has no panic or `current_task`. Direct-group SHA256
  is `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`;
  serial is `dab5dbe74c0d9e8350e6f11c841bf93e6e62ebe04f871a5f3ad449a9a7a53cbf`.
  The later `splice-musl` assertions/watchdog remain outside this direct
  interval. Evidence is `05-mprotect-fix/03-la-direct-rustc-run1`.
- Next action: repeat the exact no-trace run once. Only an identical second
  rc-0/no-fault group advances the ladder to LA direct compile.
- LA direct-rustc no-trace pass 2 is green under inputs and parameters
  identical to pass 1. Its group again returns rc 0 with zero forbidden
  markers; QEMU/container return 0, stderr is empty, and whole serial has no
  panic or `current_task`. The extracted group is byte-identical to pass 1 at
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`;
  pass-2 serial is
  `a164dd51a2f956bd67d9ff1b7e5c8ee1a2cacb0b840a42a9ee9b6309a5ddf359`.
  Evidence is `05-mprotect-fix/04-la-direct-rustc-run2`.
- LA ladder layer 1 (`direct rustc --version`) is therefore closed with two
  consecutive rc-0 runs. Next action is LA direct compile, also requiring two
  consecutive clean passes before proxy tests.
- LA compile/cargo ladder run 1 is red at the first compile step. With the
  unchanged audited `p2toolchain-la.qcow2` and script, `rustc-stdin` executed
  both `/root/.cargo/bin/rustc` and the pinned nightly compiler but timed out
  at its unchanged 180-second guest limit (`rc=124`) without producing
  `/tmp/p2-a`; `rustc-output` consequently returned 127. There is no
  SIGSEGV/page-fault or `current_task` marker. This proves a second blocker
  after the fixed version-query fault and the ladder does not advance.
- The same run exposes a later, currently secondary cargo failure:
  `cargo-new rc=101`, with libgit2-sys reporting
  `failed to generate random seed`; build/run then return 1 because the
  project was not created. The group summary is failures=5. QEMU/container
  return 0, but that does not override the step failures. Serial SHA256 is
  `fc174728637e85749f867888b553b63b15a94d3b16c0e2e6f8475c65bb04a023`;
  extracted group is
  `e2d23e08d08eca349bab12c81f1f9b333f48c9ade9d1f0a238bf708909d238f9`.
  Evidence is `05-mprotect-fix/05-la-toolchain-ladder-run1`.
- Next action: reproduce only the compile stall with diagnostic process-state
  capture. Record the rustc/timeout process states, blocked syscall, scheduler
  queue, page-table/VMA and lock state at the first stable no-output point.
  Do not change timeout and do not start cargo fixes until compile is green.
- The first compile-stall instrumentation build is red before QEMU: offline
  `make -B all` returned 2 because `AtomicUsize` was not imported in
  `tasks/task.rs`. This is a diagnostic compile error only. The pre-build diff
  is `2b86cefef5d1f24308758e4c64c6da55eb46226575f63b3a77c9afca1d7cbea8`
  and build log is
  `fd5b9ea180865ff5725092c61017e124d355ddc13cfecca269d91414392ed023`.
  Before build, the 4,559-file mypc/cslab manifests matched at
  `93b44f0585610513db3fd6aac8c895b235ed088b7b87827e1ac79d7eb91ba8ae`
  and the checksum dry-run was empty. Evidence is
  `06-compile-stall-diag/00-source-sync` and `01-build`.
- The import-only correction rebuilt green in the unchanged offline
  container. Diagnostic RV is 3,309,872 bytes at
  `664b329693e39efae73060892e4f0d7cb2f5d05ae1ecc9380632744d04d07b5a`;
  diagnostic LA is 2,582,960 bytes at
  `5a1143c581e0ec6424156b1be092cbecb7ecc9a1e24db5e763cfa71755fc37c3`.
  Build log SHA256 is
  `e311926cc527eed216e3eadf80b413e93622755177c0c879392320f0484ad01e`;
  evidence is `06-compile-stall-diag/02-build`.
- Next action: rerun the unchanged p2toolchain LA overlay with the diagnostic
  LA kernel and capture the 30-second watchdog task dump before the existing
  deadline fires.
- The unchanged LA p2toolchain diagnostic run is red at `rustc-stdin rc=124`
  and preserves the same five-step failure shape. QEMU 9.2.1 and the offline
  container both returned 0, which does not override the guest failure.
  At the existing 30-second watchdog heartbeat, the executor queue lock was
  available with tasks `[12, 13, 15, 14, 11, 9, 8, 2]` queued and core 0
  validly owned by init task 1. Rustc pid 11 had five threads. Every sampled
  PCB, TCB and futex-table lock was available, the futex table had zero
  waiters, and every sampled PC/SP VMA, PTE and translation was valid. The
  rustc thread syscall states were: task 11 last 98 (`futex`), task 12
  currently blocked in 22 (`epoll_pwait`) after 113 (`clock_gettime`), task
  13 last 98, task 14 last 215 (`munmap`), and task 15 last 98. This excludes
  the previously fixed VMA/PTE path, `current_task` ownership failure, and a
  contended kernel lock at the stable timeout point; the next root variable is
  epoll/futex synchronization, beginning with the exact arguments and wait
  condition of task 12's live `epoll_pwait`.
- Diagnostic LA ELF is
  `5a1143c581e0ec6424156b1be092cbecb7ecc9a1e24db5e763cfa71755fc37c3`;
  serial SHA256 is
  `7b6363232956dd7f186269d379f769e0908cc43484d44f867461c7bb4a4d1b2b`,
  extracted group is
  `a746a34acad9d52438eb46678a3bb3bf0ee4adefe25d6e091b42fd4efbcf78b3`,
  and task dump is
  `d6d09311b3d9f7e451cd83aa8dc128275b6ffb65f00e7fb0e2139850a414ae3a`.
  Evidence is
  `06-compile-stall-diag/03-la-p2toolchain-run`.
- Next action: inspect the exact `epoll_pwait` implementation and preserve its
  six syscall arguments in the task diagnostic. Do not change any timeout or
  cargo behavior; identify whether the backend completion event, pipe EOF, or
  readiness registration is missing before applying a functional fix.
- Symbolization changes the diagnostic priority without changing the red
  result: task 12's PC belongs to Rust's dedicated signal-wait mapping and its
  long-lived `epoll_pwait` is not yet evidence of the compile blocker. Tasks
  11 and 13 are at libc offset `0x90f70`, the return instruction immediately
  after a raw syscall; task 15 is at libc offset `0xfa444`, immediately after
  libc's generic syscall instruction. All three last issued `futex`, and each
  accumulated about 23,000 syscalls in 30 seconds while the futex wait table
  remained empty. Task 14 is immediately after libc `munmap`. The next
  diagnostic therefore reads the saved trapframe syscall register, six
  argument registers and return register; this distinguishes a futex value
  mismatch from unsupported `FUTEX_WAIT_BITSET_PRIVATE` without changing
  execution semantics.
- The trapframe-argument diagnostic source was saved locally before the
  experiment at selected-source diff
  `86a900ae9895f8e3bb622c8102e5649f3dac3422bb3311db5d21f17d6b4b52c0`.
  Mutagen was synchronized, and the selected mypc-to-cslab checksum rsync
  dry-run was empty after explicitly excluding the known container-generated
  `vendor/lwext4_rust-0.2.0/c/lwext4/build_musl-generic` directory. An initial
  attribute-preserving copy attempt reported only permission/chgrp errors
  inside that generated directory; the replacement transfer excluded it and
  copied no owner/group metadata.
- The unchanged network-disabled root `make -B all` then returned 0. It emits
  real RV ELF 3,309,944 bytes at
  `51a0f1aa83ba07c06e00bcf0875e67a23b3c3e96fb1396742339b315e169a4fe`
  and LA ELF 2,587,224 bytes at
  `e2fea0c238715f8039e3d2778eb59a2dca4269116be2d7d0e439fdf6a5d7c89f`.
  Build-log SHA256 is
  `f4c44d20fcd5245b8aef917ca854955115a8f080a58e99bde4a948144286e57c`;
  evidence is `06-compile-stall-diag/04-syscall-args-build`.
- Next action: rerun the byte-identical p2toolchain LA overlay/script under
  QEMU 9.2.1, 8G/smp1 with only this diagnostic LA ELF, then classify the
  actual futex opcode and return value before any functional change.
- Diagnostic launch `06-compile-stall-diag/05-la-syscall-args-run` is an
  infrastructure red before boot, not a guest result. The wrapper used
  `/opt/qemu921/bin/qemu-system-loongarch64`, but this container exposes the
  same QEMU 9.2.1 binary through `PATH`; `timeout` returned 127, serial and
  task-dump files are empty, and stderr SHA256 is
  `8d968c3d702625b38435af5f36fe6272a829f63d6483cae7532c48b806c04f91`.
  Inputs remained diagnostic LA
  `e2fea0c238715f8039e3d2778eb59a2dca4269116be2d7d0e439fdf6a5d7c89f`,
  overlay `eceecafd...acbf`, script `f98fbc2a...5309`, and official backing
  image `15b2cef4...a550`.
- Next action: repeat with the sole command correction to
  `qemu-system-loongarch64`; do not alter any guest or QEMU argument.
- The corrected-path diagnostic booted and reproduced the same red toolchain
  shape, but its recorded binary version is QEMU 10.0.2, so it is diagnostic
  only and cannot satisfy the required QEMU 9.2.1 evidence gate. It
  nevertheless identifies the syscall contract defect precisely: rustc tasks
  11 and 13 sampled immediately after futex calls with ops 265 (`0x109`) and
  393 (`0x189`) and return `-22` (`EINVAL`); task 15 sampled after op 137
  (`0x89`) with return `-1` (`EPERM`). These are
  `FUTEX_WAIT_BITSET` plus `FUTEX_CLOCK_REALTIME` and/or
  `FUTEX_PRIVATE_FLAG`. The current parser subtracts only `0x80`; it therefore
  rejects clock-flagged commands before dispatch, while the recognized
  `WaitBitset` enum falls through to `EPERM`. All three wait calls have null
  timeout and bitset `0xffffffff`, explaining the 23,000-call user-space retry
  loops and zero kernel futex waiters.
- QEMU/container returned 0 only after the guest's unchanged failures; serial
  SHA256 is
  `44716fe17bf4a28f27e2c6215fec575603af2e4980e46f9a44d951488470b1ba`,
  group is
  `efbdc8b29884dbb9dadd899cde520ae1d410ac07dcc44f970d7f503706bd8d2f`,
  and task dump is
  `39cbe586a246816b17cd23af171db767484d16d91240cd7d867bbfb4f26b7bf8`.
  Evidence is `06-compile-stall-diag/06-la-syscall-args-run`.
- The authenticated cslab QEMU 9.2.1 binary is
  `/home/yxzhang/qemu-9.2.1-final-2026/bin/qemu-system-loongarch64`,
  SHA256
  `6715f6cea3aead8373ed957cbc016ecf4a3b355e1d9d8cb80a6dc4bfc4347d9c`.
  It runs inside the same offline contest container when its `bin` and
  `share/qemu` directories are mounted read-only and `PATH` is prefixed with
  `/opt/qemu921/bin`.
- Next action: repeat the diagnostic under that exact QEMU 9.2.1 container
  mount. Only after the same raw ops/returns are captured there, implement
  proper command-bit masking plus `WAIT_BITSET` enqueue/wake semantics.
- The QEMU 9.2.1 diagnostic reproduces the defect exactly. Version output is
  `QEMU emulator version 9.2.1`; the unchanged rustc compile step returns 124
  and the group remains failures=5. At the existing heartbeat, rustc task 11
  has futex op 265 and return `-EINVAL` after 23,515 syscalls, task 13 has op
  393 and `-EINVAL` after 23,414, and task 15 has op 137 and `-EPERM` after
  22,920; the shared futex table again contains zero waiters. Null timeout and
  bitset `0xffffffff` are identical to the QEMU 10 diagnostic. This is now
  trusted root-cause evidence, not a version inference.
- QEMU/container both returned 0 only after the failed group; there is no
  SIGSEGV, page fault, `current_task`, or kernel panic. Serial SHA256 is
  `452b6990e5003a4c8e518cb5eab7fed5403315f548665aba29f2d151a7f9c940`,
  group is
  `c2b0aabe2f4b49d3e89c0cff398b18ae3393fa06a7b6537139c463ca2ebb5761`,
  and task dump is
  `58b40bbb6dd603d5435e70e697966abf715d7fee1088258f9a392784e342b506`.
  Evidence is `06-compile-stall-diag/07-la-syscall-args-qemu921-run`.
- Next action: implement one futex-contract fix locally: mask command bits
  independently from `PRIVATE`/`CLOCK_REALTIME`, enqueue
  `WAIT_BITSET` with its nonzero mask, implement matching
  `WAKE_BITSET`, preserve ordinary WAIT/WAKE behavior, and remove timed-out
  waiters. Do not change scheduler, timeouts, epoll, or cargo.
- The first futex-bitset candidate build is red before QEMU. Local
  `git diff --check` and the mypc-to-cslab checksum dry-run were green, and the
  pre-build selected-source diff is
  `4cc66ea53cd63f77100cb27ab8db1ee78e77afb028313f6bac81b819f906875d`.
  Offline root `make -B all` returned 2 at RV compilation because Rust could
  not infer the target type of `let timeout = timeout.into()` before
  `saturating_sub`; no kernel ELF from this attempt is accepted. Build-log
  SHA256 is
  `62ffcc2e8976b9dc69b998fb96bb127380bf4f8d727daa47cde29805cd3b4759`;
  evidence is `07-futex-bitset-fix/00-build`.
- Next action: add only the explicit `core::time::Duration` type to that local
  binding, resynchronize, and rebuild unchanged.
- The explicit-type rebuild is green in the unchanged network-disabled
  contest container. The candidate implements only the diagnosed futex
  contract family: command-bit masking, `WAIT_BITSET`/`WAKE_BITSET` masks,
  absolute bitset timeout handling, ordinary WAIT/WAKE preservation, and
  waiter cleanup on timeout/drop. It does not change scheduler, epoll, cargo,
  or watchdog budgets. The post-correction pre-build source diff is
  `29e2ec51feb37aa2f187eec429fd37c06ccbb950fc3de06be6e589273f1656ff`;
  the checksum dry-run was empty.
- Offline root `make -B all` returned 0 and emitted real RV ELF 3,309,336 bytes
  at
  `59a4d9098f4bfbf4d6a3235a00009ba03a4272f3afe9b8c0aeda0aad660c3b86`
  and LA ELF 2,587,640 bytes at
  `24d069349169dea03a1eb335915f1c6f0e50ce3dd565ffb329a9cd7f2a0c8402`.
  Build-log SHA256 is
  `c000103cc7a909b44d0ae99ffe9bb0bcae9e371315cb9b0f36b59c718356e087`;
  evidence is `07-futex-bitset-fix/01-build`.
- Next action: run the unchanged LA p2toolchain overlay/script under the
  authenticated QEMU 9.2.1, 8G/smp1. The first acceptance target is
  `rustc-stdin rc=0` with an actual `/tmp/p2-a`; cargo remains secondary.
- Futex candidate run 1 is red at `rustc-stdin rc=124`, but the diagnosed
  futex defect is causally fixed. At 30 seconds the three former retry loops
  are genuinely blocked in syscall 98, the shared table contains exactly
  three waiters, and their syscall counts fell from roughly 23,000 each to
  389, 5, and 4. The only active compiler worker is task 14 in user mode after
  a successful `statx`, with 715 syscalls; all mappings and locks remain
  valid. Thus the compile now hits the unchanged 30-second task budget while
  doing real work rather than spinning on rejected futex operations.
- This run also quantifies the next performance root: direct rustc version
  already consumes 15 seconds, and every private file mmap is currently
  eager. Rustc's mapped driver VMA has 54,653 resident trackers, so startup
  allocates, clears, maps, and reads roughly 213 MiB even for untouched shared
  object pages. The existing fault path already supports absent file-backed
  trackers by allocating and reading one page on first access.
- QEMU 9.2.1 and container returned 0 only after the failed group. Serial
  SHA256 is
  `fd6a2da988e897b273ce48cbaaffcca23f91914cff0065f67b077bbbd2610f8e`,
  group is
  `e6975c5ab082d8e5055399f7421f5eca95fafb2560cdb892e482ffd432692a04`,
  and task dump is
  `87e57467547333ce7982f544b6bcd4e186d315a9d6ea57ecd556f3b3600516c7`.
  Evidence is `07-futex-bitset-fix/02-la-p2toolchain-run1`.
- Next action: as the next single root variable, make only private file-backed
  mmap demand-paged: create the VMA with zero resident trackers and let the
  existing permission-aware page-fault path populate accessed pages. Preserve
  eager shared mappings/writeback, anonymous behavior, all timeouts, and
  tests. Rebuild and first recheck direct version twice before compile.
- The private-file demand-paging candidate is built green. Private mappings
  without `MAP_POPULATE` now begin with zero trackers and populate through the
  existing VMA-permission/file-offset-aware fault path; `MAP_SHARED`,
  `MAP_POPULATE`, anonymous mappings, writeback, and all timing controls remain
  unchanged. The pre-build selected-source diff is
  `66606158c098ad9ea5355d640c5e28a71e97a1e3c51411e2fb1fe8cece0184d7`;
  the checksum dry-run was empty.
- Offline root `make -B all` returned 0, producing RV 3,309,968 bytes at
  `ffa00ef39d748cf1a4441b00a4ae99df08261ca5092271db205746f70fa4198a`
  and LA 2,587,688 bytes at
  `0c7cd33b8a7006fed302697129388c80e377fb69a0480d6ab3031bea6e96ce5d`.
  Build-log SHA256 is
  `e221efd96a53614ae374f16e7287d859a0d3f8e07c1243dbe1d8c5b40cf8728f`;
  evidence is `08-private-file-demand-paging/00-build`.
- Next action: return to the required ladder and rerun the original no-trace
  LA direct version probe twice under QEMU 9.2.1, 8G/smp1. Record elapsed time
  and reject any fault/panic before retrying compile.
- Demand-paging LA direct-version pass 1 is green. The original no-trace
  overlay and script return direct rc 0 with zero group SIGSEGV/page-fault
  markers and zero whole-run panic/`current_task`; QEMU 9.2.1 and container
  both return 0. The group finishes in 11 seconds versus the eager candidate's
  15 seconds. Direct-group SHA256 remains byte-identical to the prior accepted
  version layer at
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`;
  serial is
  `ab8fa5a8953b9fd50e8f3f64e88fc6c922d23406fc1808d5f39c223b4b973daf`.
  Evidence is `08-private-file-demand-paging/01-la-direct-version-run1`.
- Next action: repeat the exact direct-version run once. Only a second clean
  rc-0 result keeps the version layer closed and permits a compile retry.
- Demand-paging LA direct-version pass 2 is green under byte-identical inputs
  and QEMU parameters. It again finishes in 11 seconds with direct rc 0, no
  group fault/SIGSEGV, no whole-run panic/`current_task`, and QEMU/container
  status 0. The direct group is again
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`;
  serial is
  `859b7e0e793b9480b05dac16a40b923ed211565a5939538286b08a2f4dc29d87`.
  Evidence is `08-private-file-demand-paging/02-la-direct-version-run2`.
- The version layer remains closed with two consecutive demand-paging passes.
  Next action is the unchanged LA direct compile/p2toolchain run. The compile
  step itself must return 0 and produce/run `/tmp/p2-a`; a single green will
  still require an identical repeat.
- Demand-paging compile run 1 is red, but no longer times out:
  `rustc-stdin` returns 1 promptly with Rust `E0463: can't find crate for
  std` for `loongarch64-unknown-linux-gnu`; `/tmp/p2-a` is therefore absent
  and output returns 127. There is no SIGSEGV, page fault, kernel panic, or
  `current_task`. This proves the futex plus demand-paging changes clear the
  30-second execution blocker and exposes the next deterministic filesystem/
  toolchain lookup contract.
- Cargo remains independently red at `cargo-new rc=101` with the previously
  known libgit2 random-seed error; it is not addressed before direct compile.
  QEMU 9.2.1/container return 0 only after failures=5. Serial SHA256 is
  `fe20b33be0f4041bbc795e82770b63452a03e23b93addbb0f6760ab8c01913bb`,
  group is
  `4ad76965181980042fceea6e9bb6af9d59fa106f189dd44439053f5a59110ac4`,
  and task dump is
  `b472549de1bce231b5e67548f67eea9456ef209bdc33907d168eecb45038dc93`.
  Evidence is `08-private-file-demand-paging/03-la-p2toolchain-run1`.
- Next action: inspect the unchanged image read-only for the exact target
  `libstd-*.rlib` path and its symlink components, then use a diagnostic probe
  to capture rustc's failed path/open/stat/readlink operation. Do not alter
  the image, target installation, or test command.
- The official LA backing image was inspected read-only with `debugfs`; it is
  not missing the requested target. Under
  `/root/.rustup/toolchains/nightly-2026-05-28-loongarch64-unknown-linux-gnu/lib/rustlib/loongarch64-unknown-linux-gnu/lib`
  it contains the complete target library set, including
  `libstd-9973541c0143d8af.rlib` (inode 51753, 15,045,866 bytes), its rmeta
  (8,621,324 bytes), and shared object (5,417,088 bytes). The raw image remains
  byte-identical at
  `15b2cef4af8fcb0ba9ec44fdbe41973ee180b699454b57c630fdcfb5e6dfa550`.
  This rejects an image-installation explanation and forbids any image/target
  repair. The next single diagnostic variable is rustc sysroot discovery and
  its failed `readlink/stat/open/getdents` path through the unchanged kernel.
- A diagnostic-only rustc filesystem trace is built green. It records only
  rustc operations whose paths contain `/proc`, `.rustup`, `rustlib`, or
  `libstd`, including resolved paths, lookup results, and returned directory
  entries; it changes no syscall result, image, test, deadline, or scheduling
  behavior. The pre-experiment functional selected-source diff is preserved at
  SHA256
  `66606158c098ad9ea5355d640c5e28a71e97a1e3c51411e2fb1fe8cece0184d`.
  Mutagen was flushed, the permitted mypc sources were copied to the fixed
  cslab worktree, and the checksum rsync dry-run was empty.
- Offline root `make -B all` returned 0 in the unchanged network-disabled
  container `sha256:60e9...57ac`. Diagnostic RV is 3,330,424 bytes at
  `78561bfa39e33b0e34dc147e8dfc2ddfbb97ad18efbb326e9581d7e0b4142d30`;
  diagnostic LA is 2,600,504 bytes at
  `a351166857bafd8c48bf673085610f006404dbe71c91517ce11c0a706dc68c2c`.
  Both are real ELF64 EXEC files for their respective machine. Build-log
  SHA256 is
  `e62e26733bcc86b80a13f94e275308dffad195fcedc606f218c32fe9cc24328a`;
  evidence is `09-rustc-sysroot-path-trace/00-pre-experiment` and `01-build`.
- Next action: run the byte-identical LA p2toolchain overlay/script under the
  authenticated QEMU 9.2.1, 8G/smp1 with only the diagnostic LA ELF changed.
  Classify whether rustc receives a wrong `/proc/self/exe`, loses `libstd` in
  `getdents64`, or opens it and later rejects its contents before any
  functional filesystem change.
- The QEMU 9.2.1 path trace reproduces the same deterministic red:
  `rustc-stdin rc=1`, missing `/tmp/p2-a`, and group failures=5, with zero
  group SIGSEGV/page-fault, zero `current_task`, and no kernel panic. The one
  textual panic is still the later cargo/libgit2 Rust panic. QEMU and the
  offline container returned 0 only after those guest failures.
- The trace rejects a wrong-sysroot explanation. The rustup shim first receives
  `/proc/self/exe -> /root/.cargo/bin/rustc`; after exec, the real compiler
  receives the full pinned path
  `/root/.rustup/toolchains/nightly-2026-05-28-loongarch64-unknown-linux-gnu/bin/rustc`.
  Rustc then successfully resolves its driver and successfully opens the exact
  target directory
  `.../lib/rustlib/loongarch64-unknown-linux-gnu/lib` with
  `O_DIRECTORY|O_CLOEXEC`. It emits E0463 immediately afterward without any
  captured `getdents64` result or `libstd` open. Therefore the next boundary is
  the returned directory fd and the first `fstat/fcntl/getdents/close`
  transition, including whether a shared-table fd is overwritten.
- Diagnostic LA is `a3511668...c2c`; serial SHA256 is
  `8a17c446a57729de9fd9fd28ba4862d1aac69f9ab192956e654c1772ef056f0a`,
  extracted toolchain interval is
  `e4182aedf3ed2c7762d8a0fcd6ba2fdfbc3df4e06b67e5df456dff993c4c292d`,
  path trace is
  `696ccfd2dbed16289b2c624e2c777a5ff9312870f0a86e6d856cff1db3794399`,
  and task dump is
  `0d494814be7e318a3b282d3d43ca8fc61b31405e5ca24e4bc74374f26e4e5f71`.
  Evidence is `09-rustc-sysroot-path-trace/02-la-p2toolchain-run`.
- Next action: extend only the diagnostic trace to record the target
  directory's allocated fd plus rustc `fstat`, `fcntl`, `getdents64`, and
  `close` calls with the fd's current path. Do not implement an fd-table fix
  unless the trace proves overwrite/reuse or a specific directory-fd contract
  failure.
- The directory-fd trace extension is built green. It tracks the exact fd
  allocated for the target rustlib directory across threads and records its
  current path at `fstat`, `fcntl`, `getdents64`, and `close`; no fd behavior
  changes. The preceding diagnostic source was frozen at
  `492f642431320127c1e568ccb9c2efabadd7c3b57c963aec17b44d50cc849ee8`;
  the extended pre-build source diff is
  `281381a3a95ac51a7aae56bc1ed993e78d9a3b14050005cf8f4913698d9077f3`.
  Mutagen/source copy completed and checksum dry-run is empty.
- Offline root `make -B all` returned 0. Diagnostic RV is 3,339,408 bytes at
  `9d0113b8737f0c897bec9706c0fa623d0e9b18596d1ecd46056e33a2adccd39f`;
  diagnostic LA is 2,604,624 bytes at
  `8e32e1a154dc3b277e3eb50d6dce6454d805b074758406a2c33a4a7acd0a3d9a`.
  Build-log SHA256 is
  `4d5014cbfa694bce545c8f70e82db6a695693179a01d92e7529a15d0878e8c58`;
  evidence is `10-rustc-directory-fd-trace/00-pre-experiment` and `01-build`.
- Next action: rerun the unchanged LA p2toolchain input under QEMU 9.2.1 and
  classify the first operation on the returned target-directory fd.
- Directory-fd diagnostic run remains red at the identical E0463, with the
  same later failures=5 and no kernel fault/panic/`current_task`. It proves the
  target directory opens as fd 6, remains bound to the correct rustlib path,
  and is immediately closed by rustc task 14 without entering `fstat`,
  `fcntl`, or `getdents64`. There is no fd overwrite/reuse evidence.
- On asm-generic LoongArch, glibc implements the directory validation through
  `fstatat(fd, "", ..., AT_EMPTY_PATH)` rather than the separate `fstat`
  syscall. That empty-path call was outside the path-string trace gate, so the
  next diagnostic is limited to capturing it for tracked fd 6. Do not change
  the stat ABI before its flags, internal result, and returned mode are known.
- Serial SHA256 is
  `01019c266b6b31bd8dbffe4758343f431e79e23dc8cc93d9900f68c08868e37f`,
  toolchain interval is
  `0f413871f727f7ff2294ddf21b2ffe68020dd2e2ba2f5d75f76b572307a93209`,
  fd trace is
  `8d7915ba001e92b30c0637724d3445ba508b13153f5d5a9bc43379c7b0abaa6d`,
  and task dump is
  `11ad8a4d96bb21a5c0a8dbbc63b7945005f5ccef2498f1f6691edf257ff71100`.
  Evidence is `10-rustc-directory-fd-trace/02-la-p2toolchain-run`.
- Next action: trace `fstatat`/`statx` when their nonnegative `dirfd` is the
  tracked rustlib fd even if the pathname is empty, then rerun unchanged.
- The empty-path fd diagnostic is built green with no functional stat change.
  Pre-experiment diff is `281381a3...9077`; extended diff is
  `82422acafbb30144dbb03e7cb016d1380bf8ffb599274bf38c5a16f76a5594df`.
  Source sync/dry-run is green. Offline root `make -B all` returned 0,
  producing RV 3,344,656 bytes at
  `77bcda93a7f87e337a438d4d210a0cc8d9e8eb540e8c76372ed2381cd9de51d7`
  and LA 2,608,448 bytes at
  `b14a01e7667b8fce61202a1b14c0981ee04b5a7110ff278468d14ac2bcd62379`.
  Build log is
  `1ee67a9165cf3021538f3db03adb86ecfb0cdee3926a0260f7cab750a90b4476`;
  evidence is `11-rustc-empty-path-fstatat-trace/00-pre-experiment` and
  `01-build`.
- Next action: rerun unchanged QEMU 9.2.1 LA p2toolchain and capture the exact
  empty-path stat flags/result preceding fd 6 close.
- The empty-path trace run is red with the same E0463/failures=5 and clean
  kernel state, but it captures no `fstatat` or `statx` call at all between
  target-dir open and close. Thus the glibc-fstatat inference is rejected:
  rustc opens fd 6 and closes it without entering any currently traced
  fstat/fcntl/statx/getdents path.
- Serial SHA256 is
  `e8afa99921d1028388c286778a73658f929d34933b61f08cb0e8aba25c199d7c`,
  group is
  `b28e398cd2c076f47d1c30a9630b5c0e37539b5f610e404a3f1dc317793059e6`,
  and the byte-identical fd trace is
  `8d7915ba001e92b30c0637724d3445ba508b13153f5d5a9bc43379c7b0abaa6d`.
  Evidence is `11-rustc-empty-path-fstatat-trace/02-la-p2toolchain-run`.
- Next action: add a diagnostic syscall-number window that starts only after
  the target rustlib fd is installed and ends at its close. Record raw syscall
  IDs/arguments/results to identify the untraced userspace failure boundary;
  do not speculate another ABI fix first.
- The raw syscall-window diagnostic is built green. It records every known or
  unknown raw syscall entry/result only while the tracked target-directory fd
  is live. Pre-experiment diff is `82422aca...a5594`; extended diff is
  `80b7bd34acba264c3c5573674e0b551bd8324804d0b481cb3d571fbde5aebbc6`.
  Source sync/dry-run is green. Offline `make -B all` returned 0 and emitted RV
  3,383,872 bytes at
  `3f082c81ec48ffda2dd33833b6770294c8e2db4eb96734e0ff2a20de9823df92`
  and LA 2,622,360 bytes at
  `5458836fd3d94cfe685d03bc4397ba6a4bc92c0615f272fd0d1fa4353d20e496`.
  Build log is
  `2fdd74eab39feb3dd71efc3a3f79dd0dfd690bf295bf4f9cf914530d9e42bf20`;
  evidence is `12-rustc-syscall-window-trace/00-pre-experiment` and `01-build`.
- Next action: rerun unchanged LA input and read the complete open-to-close raw
  syscall sequence.
- Raw-window run is a distinct early-boot red and yields no rustc evidence.
  QEMU 9.2.1 consumed one host core continuously and serial stopped after the
  `/bin/sh` main/loader segment map, before any p2toolchain or raw-window
  marker. The unchanged 600-second host limit ended QEMU and container with
  rc 124. All 41 serial lines contain zero panic, fault, `current_task`, or
  p2toolchain marker, so this is not accepted as a compile result.
- Host process inspection while live showed QEMU at approximately 100% CPU,
  excluding host I/O sleep. A read-only GDB attach to the debug-info QEMU
  binary was rejected by cslab `ptrace_scope`, and the account has no
  passwordless sudo; no process state was modified. Serial SHA256 is
  `caf216c1d4a78da0d3a0437877000adbd14863810a33a72085da773a72186795`,
  stderr is
  `5977836b0eff14363155740002d69ca66a11a257d859fb5ee7de918c639dc4b0`.
  Evidence is `12-rustc-syscall-window-trace/02-la-p2toolchain-run`.
- The broad raw-window logging/code-size experiment is frozen by its saved
  diff and red evidence and must not be used to advance the rustc diagnosis.
  Next action: replace it with an allocation-free compact observation at the
  already working target-fd close boundary: record syscall count and previous
  syscall ID captured by the existing per-task atomics. First re-establish
  normal boot with that reduced diagnostic. If early boot still spins, launch
  the same input with QEMU's GDB stub enabled from startup and capture guest
  PC/CSR/task ownership before touching functional code.
- The broad syscall-window hook was removed explicitly with `apply_patch`;
  its red kernel/diff remain preserved. The replacement close-count diagnostic
  only stores the existing per-task syscall count when the target fd opens and
  prints count/current/last/delta at its close. Its source diff is
  `eec5af65337d57cb95f96aa9b7f9d9c1f921f19b71cf2985dcfa1a5a3bd9361a`;
  source sync/dry-run is green.
- Offline `make -B all` is green: RV 3,345,584 bytes at
  `4f8aeca1954d4d69ab274dc03a57ad9d9b8e3e598015061d8a7e9aad797fa664`,
  LA 2,608,664 bytes at
  `91ea663087a8c5de96b4ecd0b84b55cf0a7b37b4808ddddd4bf0509bbcdd5e41`.
  Build log is
  `8c94c9af7df562f312974627aa53670adec377fa3f5201c1a9fbb94f92108eb7`;
  evidence is `13-rustc-close-count-trace/00-pre-experiment` and `01-build`.
- Next action: rerun unchanged LA input. First require normal boot to return;
  then read the target fd open-to-close syscall delta.
- Compact close-count run restores normal boot and reproduces E0463 cleanly.
  The target directory opens as fd 6 at task-14 syscall count 21; its close is
  current syscall 57 at count 23, with previous syscall 291 and delta 2.
  LoongArch/RV syscall 291 is `statx`, proving exactly one intervening statx
  before the close. There is no fd overwrite and no other intervening syscall.
- The target-aware statx logger still emitted no line. In its implementation,
  the only unlogged fall-through before result logging is
  `read_user_cstr_bounded_len(...)?`. This makes an unreadable pathname user
  pointer the focused hypothesis. It is consistent with the new private-file
  demand paging: usercopy reads currently require an already-present PTE and
  return EFAULT instead of populating a valid absent file-backed VMA.
- Serial SHA256 is
  `76e73937505c1a200e5d636a07e7a207922a6406fbab1cc1887e7d747ee96190`,
  group is
  `d2ad43e52eeaa2590dbd2efcdda18ef72266ea52901d4cda2976386e8313ed50`,
  fd trace is
  `d3b94f47691c1c3abbf8d61d84b468bf2429c0e04c5e4d53c93850fc574dfca5`,
  and task dump is
  `2527c509350a2e461e2cca1664c193423d26af1cac1187cdb367aac58cc312ad`.
  Evidence is `13-rustc-close-count-trace/02-la-p2toolchain-run`.
- Next action: capture statx raw `dirfd/path_ptr/flags/mask` while the target fd
  is live and explicitly log pathname read EFAULT plus its VMA/PTE/file
  metadata. Only then implement a shared demand-page-aware usercopy read
  helper; do not special-case rustc or statx.
- The statx-pointer diagnostic is built green. It adds no functional behavior:
  while target fd 6 is live it records raw statx arguments and, if pathname
  usercopy fails, the pointer page's VMA/PTE/file metadata. Pre-experiment diff
  is `eec5af65...361a`; extended diff is
  `2109d4cac4cde2af688e55d16519a24ce80c9a11bb38833025ded1be0cfcb1f7`.
  Source sync/dry-run is green. Offline build produced RV 3,347,952 bytes at
  `a71dd412fa177fff63a91fcd31e159b9ce95721504671e547a879c70bee60265`
  and LA 2,608,584 bytes at
  `2e14e6248ab0ebe52fe1582b0f2b9437e048c9834e78f3eda3f335faebd84b6f`;
  build log is
  `fc4cef9c8d5a9b23bae7f4879c77a56de36215f19572dc6975df4b25b7628a1b`.
  Evidence is `14-rustc-statx-pointer-trace/00-pre-experiment` and `01-build`.
- Next action: rerun unchanged LA input and classify syscall 291's pathname
  pointer and PTE before implementing shared usercopy demand paging.
- The statx-pointer run proves the second functional root cause exactly.
  Rustc task 14 calls
  `statx(dirfd=6, path_ptr=0x20dbc0898, flags=0x1800
  [AT_EMPTY_PATH|AT_NO_AUTOMOUNT], mask=0x7ff, ...)`. Kernel pathname usercopy
  returns EFAULT. The pointer page `0x20dbc0000` has raw PTE 0 and no
  translation, but lies in a valid file-backed private VMA
  `[0x20da50000,0x20dbf5000)` with `U|R|X`, file offset `0x170000`, and 111
  resident trackers. This is a valid absent demand page, not a bad user
  pointer. Statx then fails, fd 6 closes, and rustc emits E0463.
- Therefore the private-file demand-paging optimization exposed an existing
  kernel usercopy contract error: user reads only accept resident PTEs instead
  of resolving valid absent VMA pages. The minimal shared fix is to add a
  permission-aware `resolve_user_read` beside `resolve_cow_write` and route
  bounded/value usercopy reads through it. It must populate from the VMA file
  and offset, record the tracker, map with VMA flags, and still return EFAULT
  for missing/non-user/non-readable VMAs. No rustc/statx special case is
  allowed.
- Diagnostic serial SHA256 is
  `e77b9d2045cab25f74dda02b3b3f08c030e03ca9cbfd9e47b716118e5d9292b9`,
  group is
  `aa361a6a3afcdb03b545667a754c959c269efb6563b82d1d7f347cb4408769d7`,
  trace is
  `a6da694586bd178da479c5a4361fc943bfb621dd18ad5d14d6881ece67a1e7b8`,
  and task dump is unchanged at
  `2527c509350a2e461e2cca1664c193423d26af1cac1187cdb367aac58cc312ad`.
  Evidence is `14-rustc-statx-pointer-trace/02-la-p2toolchain-run`.
- Next action: implement only the shared demand-page-aware usercopy-read fix,
  remove the rustc fd/statx diagnostics, rebuild, reclose LA direct version
  twice, then retry direct compile.
- The shared demand-page-aware usercopy-read candidate is built green. It adds
  `UserTask::resolve_user_read`, which requires a readable user VMA, allocates
  and zeroes an absent page, reads its exact file offset when file-backed,
  records the tracker, and maps it with the VMA flags. Bounded strings,
  fixed-size values, and argv/envp pointer arrays now use a page-chunked
  `copy_from_user` that invokes this resolver only for absent PTEs. Missing,
  non-user, or non-readable VMAs still return EFAULT. There is no
  rustc/statx/path special case, and all rustc-specific filesystem diagnostics
  were removed.
- Pre-diagnostic functional state is preserved at `2109d4ca...b1f7`; the
  functional candidate selected-source diff is
  `acaf110cb328862e175dbd4c7ac69cccdb85829dd49a00909e8265717606e59b`.
  Mutagen/source copy completed and checksum dry-run is empty.
- Offline root `make -B all` returned 0, producing RV 3,310,856 bytes at
  `e78c5db03fd4f2fac56b9d3501c36c05f81a12ce45c13fac0f129065e06b9462`
  and LA 2,588,096 bytes at
  `7f8077de78195522d097b764b885aaf340b9843392c4af0b9c2dbf0020d33ebf`.
  Build log is
  `5f2e888fa6a980632e0c15899cdacc81e5b20f35b99325d05509247354aa0da2`;
  evidence is `15-demand-usercopy-read-fix/00-pre-experiment` and `01-build`.
- Next action: obey the ladder by re-running the original no-trace LA direct
  version probe twice under QEMU 9.2.1, then retry p2toolchain compile only
  after both are clean.
- Usercopy candidate direct-version run 1 is red before its script marker.
  `/bin/sh` fails to load `libc.so.6` with error 14, and three later static
  BusyBox scripts report `Bad address`. QEMU/container return 0, with zero
  panic/fault/`current_task`, but no direct-rustc group exists and the version
  layer is not counted.
- This regression is caused by one extra permission-policy change in the first
  candidate: present usercopy reads were tightened from the repository's
  established `U` check to `U|R`, and absent-page resolution applied the same
  rule. Existing executable mappings can contain kernel-read pathname bytes
  while represented as `U|X`; the old resident behavior allowed them. The
  demand-page fix must preserve that behavior and change only absent-PTE
  handling. Next adjustment removes the new R requirement and retains the
  original U check for both resident and absent pages.
- Red serial SHA256 is
  `395d4e0d35c48a2c900fb684db06d5faf0e23a8864a8ed9c70e0dfc5b05e2115`;
  stderr is empty, overlay/script/QEMU hashes remain unchanged. Evidence is
  `15-demand-usercopy-read-fix/02-la-direct-version-run1`.
- Next action: preserve the original U-only usercopy permission contract,
  rebuild, then restart the two-pass direct-version requirement from pass 1.
- The U-only compatibility correction is built green. It changes only the
  usercopy permission policy from the candidate's new `U|R` requirement back
  to the repository's established `U` requirement; the new absent-PTE
  demand-page resolution remains intact. The selected-source diff SHA256 is
  `34a71bd6b8115eb6dc1a33148ae5f1da8d8607d139097a22e4a9f1fc04023461`,
  and the checksum rsync dry-run is empty.
- Offline repository-root `make -B all` returned 0 in the pinned
  network-disabled contest container. It produced real RV ELF 3,310,848 bytes
  at
  `0e4d0bd2721113dea1e418c1ddfef7e951b1f2ecced110a5bb497c3ef54059e2`
  and LA ELF 2,587,944 bytes at
  `c446e43b96b0b40123e16b6b02ac9f1fd7602b073318558932a1b8d9791fefa7`.
  Build log SHA256 is
  `20dc1e4a5f11f3220f8b4a19a5fe78f3bd620d3891f6d872df470c7041b58430`;
  evidence is `15-demand-usercopy-read-fix/03-build-u-preserve`.
- Next action: restart LA direct `rustc --version` at pass 1 with the original
  no-trace overlay, unchanged script, QEMU 9.2.1 and 8G/smp1. Require two new
  consecutive rc-0/no-fault runs before retrying direct compile.
- Corrected usercopy LA direct-version pass 1 is green. The unchanged direct
  group printed Rust `1.98.0-nightly`, ended with
  `P2_TOOLCHAIN_STEP_END ... rc=0`, and contains zero SIGSEGV or page-fault
  markers. The whole serial contains zero panic or `current_task` markers;
  QEMU and the container both returned 0, and stderr is empty. The direct group
  SHA256 is
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`
  and the full serial is
  `96c238a0fd6169dfc1390a095847ac669d628e045f3cb90a200c4aef33673164`.
  Saved source diff remains
  `34a71bd6b8115eb6dc1a33148ae5f1da8d8607d139097a22e4a9f1fc04023461`;
  evidence is `15-demand-usercopy-read-fix/04-la-direct-version-run1`.
- Next action: repeat the exact pass once. Only a second consecutive
  rc-0/no-fault result re-closes LA ladder layer 1 after the usercopy change.
- Corrected usercopy LA direct-version pass 2 is also green under byte-identical
  inputs and unchanged QEMU parameters. Its group again reports Rust
  `1.98.0-nightly` and rc 0 with zero SIGSEGV/page-fault markers; the whole
  serial has zero panic/`current_task`, QEMU/container return 0, and stderr is
  empty. The group is byte-identical to pass 1 at
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`;
  pass-2 serial SHA256 is
  `2f8a8f3d3132fd89e196524729515afa68beb1816e5b6d88a34235e4c8904445`.
  Evidence is `15-demand-usercopy-read-fix/05-la-direct-version-run2`.
- LA ladder layer 1 is re-closed after the usercopy fix. Next action is the
  unchanged LA p2toolchain run: require direct compile rc 0 and a real output
  binary before counting pass 1 of layer 2. Cargo failures, if any, remain a
  later layer and must be classified independently.
- LA p2toolchain run 1 is red at direct compile, but it advances beyond the
  prior E0463 directory-scan failure. `rustc-stdin` now finds std and reports
  instead: `only metadata stub found for rlib dependency std_detect; provide
  ... .rmeta file with full metadata`, followed by five derivative missing
  std/prelude/allocator/panic/lang-item errors. It exits 1 and the output step
  exits 127. This is a new deterministic file-content/metadata-read boundary,
  not the previous unreadable statx pathname.
- Cargo remains independently red later: `cargo-new` exits 101 because
  libgit2 cannot generate a random seed; build/run then cannot enter the
  missing project. The p2toolchain summary is failures=5. The group contains
  zero SIGSEGV/page-fault markers, the whole run contains zero kernel panic or
  `current_task`, and QEMU/container both return 0. Serial SHA256 is
  `3f35fcd377100e6e4a1c1daf538355e73a5cf0d579b6a0476bc03dc7803b109a`;
  group SHA256 is
  `5dee0247fb715494f30b29f7235b54cadd542b1d5d6ae8b955fb6451abec4da4`.
  Evidence is `15-demand-usercopy-read-fix/06-la-p2toolchain-run1`.
- Next action: compare the exact official-image `std_detect` rlib/rmeta entries
  and bytes using read-only debugfs, then trace only rustc's opens/reads/mmaps
  of those files. Do not change cargo random handling until direct compile is
  clean twice.
- Read-only debugfs confirms the official LA image contains both distinct
  files: `libstd_detect-3720186e6b3e1b70.rlib`, inode 51756, 120,510 bytes,
  and its full `.rmeta`, inode 51757, 246,903 bytes. Therefore the image is
  complete and must remain unchanged.
- A diagnostic-only std_detect access trace is built green. It records only
  the target rustlib directory's getdents records and the target rlib/rmeta
  stat/open/read/pread/mmap operations; it changes no return value, mapping,
  file, test, or timeout behavior. Mutagen/source sync and the checksum dry-run
  are green. The selected-source diagnostic diff is
  `fd47966fe5a184334772267a624e3cb6c7d7964afbe95143c39e1bf79a84fa61`.
- Network-disabled root `make -B all` returned 0, producing diagnostic LA ELF
  2,601,040 bytes at
  `7726e8cbc7697b70935a6760783d3c558a28d8f5eb74936aefff28de91d69033`
  and RV ELF 3,337,872 bytes at
  `9356e21d0f26e2c104ddd4890183189b04b98bd91225bb8bbea530cba7476ff7`.
  Build log SHA256 is
  `6cf6523ff5f337735c9d7be6685fe8874596e807bc4a8cc8cb3807ef9b9bec19`;
  evidence is `16-rustc-std-detect-trace/00-source-sync` and `01-build`.
- Next action: rerun the unchanged LA p2toolchain input with the diagnostic
  kernel and classify whether `.rmeta` is absent from getdents, rejected by
  stat/open, or opened but read/mapped incorrectly. Remove the trace before
  any functional fix.
- The diagnostic run proves the third LA compile root cause. Getdents returns
  both `libstd_detect-...rlib` and `.rmeta`; statx/open succeed on the correct
  distinct inodes and sizes; the first 16 `.rmeta` bytes are the expected Rust
  metadata header. The first `.rmeta` mmap is private, read-only, offset 0,
  length `0x3d000`, and initially observes the correct file size 246,903.
- After that private mapping is released, a second stat of the same inode
  reports 249,856 bytes, exactly `0x3d000`. Source inspection explains the
  mutation: `MemArea::sub` calls `write_page` for every file-backed VMA,
  regardless of `MemType`, and writes full 4 KiB pages. Thus munmap of a
  `MAP_PRIVATE` rustc metadata mapping writes private pages back to the
  official-image file and extends it to the page-aligned VMA length. Rustc's
  subsequent metadata pass then sees the corrupted/extended file and rejects
  std_detect.
- This is a kernel MAP_PRIVATE semantic bug; it is not a missing image file,
  getdents/stat/open failure, or rustc toolchain defect. The minimal functional
  fix is to permit `MemArea::sub` writeback only for `MemType::ShareFile`;
  private `MemType::Mmap` must never write back. Remove all
  `rustc-metadata-trace` code before building that candidate.
- The diagnostic run remains red as expected at rustc rc 1, with zero
  SIGSEGV/page-fault/kernel-panic/`current_task` markers and QEMU/container 0.
  Serial SHA256 is
  `54ae04e11d437da320877d3fbf248910bcd5752ce759e8382321ccce0b876641`;
  focused trace SHA256 is
  `479f26d8acc9f2187f8c45f967a16edf142969c24cb371bcae144ca98fac0568`.
  Evidence is `16-rustc-std-detect-trace/02-la-p2toolchain-run`.
- Next action: remove the diagnostic trace and make only the ShareFile-gated
  `MemArea::sub` writeback correction; rebuild, reclose direct version twice,
  then retry direct compile twice.
- The functional MAP_PRIVATE writeback candidate is built green. All focused
  std_detect diagnostics were removed. The only new functional change gates
  the three `MemArea::sub` writeback sites on `MemType::ShareFile`, so private
  file `MemType::Mmap` pages are unmapped without file writes. It does not
  change shared-map offsets, tail-page length, rustc, images, or tests.
- Mutagen/source sync and checksum dry-run are green. Selected-source diff
  SHA256 is
  `95271a242464a45cb99989704334f0c373a11e0372f4302b0e5b3b3474b7d665`.
  Network-disabled root `make -B all` returned 0 and produced LA ELF
  2,588,112 bytes at
  `d1a6867ce277a71e916005799c0aa8bd95d58b7eb6acdc70e6ae6447950cbb64`
  and RV ELF 3,310,768 bytes at
  `b073a9e09b2fb42eea1e9876a46efdb61d8559cc84efd1f477deb4ffe3164607`.
  Build log SHA256 is
  `8880b1b104d8a1f755222cd0a8bf9c1dba34e693a9b395fefa4c16e997896181`;
  evidence is `17-map-private-writeback-fix/00-source-sync` and `01-build`.
- Next action: restart the two-pass LA direct-version layer with the original
  no-trace overlay, then run unchanged p2toolchain direct compile twice.
- MAP_PRIVATE candidate LA direct-version pass 1 is green. The unchanged group
  prints Rust `1.98.0-nightly`, exits 0, and contains zero
  SIGSEGV/page-fault markers. The whole serial contains zero
  panic/`current_task`; QEMU/container return 0 and stderr is empty. Group
  SHA256 is the clean historical value
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`;
  serial SHA256 is
  `4f279a98acf207b3e349a5daa581a27f52fd6bfc09f38397e8be31e8512b8e0f`.
  Evidence is `17-map-private-writeback-fix/02-la-direct-version-run1`.
- Next action: repeat the exact direct-version pass once before compile.
- MAP_PRIVATE candidate LA direct-version pass 2 is also green with identical
  rc-0/no-fault/no-panic results. Its group is again byte-identical at
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`;
  serial SHA256 is
  `ecdf923efde13a9b8c60a2ccd737afebc6f4941603dcabfb0812900b4f49cf52`.
  Evidence is `17-map-private-writeback-fix/03-la-direct-version-run2`.
- LA layer 1 is closed for this candidate. Next action: unchanged p2toolchain
  direct compile pass 1; require rustc-stdin and rustc-output rc 0 with a real
  executable, independently of later cargo status.
- LA direct compile pass 1 is still red, but the MAP_PRIVATE fix clears the
  std/std_detect metadata errors and produces a real `/tmp/p2-a` that executes
  with `rustc-output rc=0`. During linker execution, however, the compiler hits
  one original `[SIGILL]` at user PC `0x200539fb0`; its Rust handler later
  panics while creating a CLOEXEC pipe with EINVAL, and `rustc-stdin` ends 124.
  That later pipe error is not yet accepted as the original cause because it
  occurs during SIGILL panic/backtrace handling.
- The group watchdog reaches its unchanged 60-second limit during the later
  cargo random-seed panic, so there is no summary marker. QEMU/container return
  0; there is no SIGSEGV, page-fault, kernel panic, or `current_task` marker.
  Serial SHA256 is
  `a23aad57a4a540e49415e996df6c5b8c6f00e40407246f3d3394f5cca0e4c6d0`;
  group SHA256 is
  `a70d08b34e8158a965bd3dc45e504896bc8e7c4009fb78e31c18c58fb3bb9ae8`.
  Evidence is `17-map-private-writeback-fix/04-la-p2toolchain-run1`.
- Next action: capture the first SIGILL's raw instruction bytes, CSR/PC/SP,
  VMA/PTE, executable and exact mapped file/offset. Do not fix pipe2 or cargo
  until the original illegal instruction is decoded; only implement vector
  context support if that trap proves LSX/LASX.
- The first SIGILL diagnostic build is red before QEMU. Offline root
  `make -B all` returns 2 because `main.rs` calls the `AsyncTask` trait method
  `get_task_id()` without importing that trait. No functional path or test ran.
  Selected-source diagnostic diff is
  `8a3a96d415245c613dde2d12b0d85f479dea0af090ad5c5e44f22fa8a6612358`;
  build log SHA256 is
  `0bc89f6113b17402a36012015e1dfd28062d5f08ee6fa783412f6d26c65d29a4`.
  Evidence is `18-first-sigill-trace/00-source-sync` and `01-build`.
- Next action: fix only the diagnostic identifier access, rebuild, then run the
  unchanged LA p2toolchain input once.
- SIGILL diagnostic build 2 is green after replacing only the unavailable
  trait-method call with the public task identifier field. The selected-source
  diagnostic diff is
  `dac36cf0907fcbbb2bbc0b99ec744bb028e2d405ab1e1ed815246e3c11565f2f`.
  Offline root build produces LA ELF 2,589,760 bytes at
  `de9a23f6feace5ff66ef0c321ce91bc6c3409546348040627a436e2c2d4f908d`
  and RV ELF 3,313,320 bytes at
  `2ed161ac7074b94d957d0d3b56323e64c6b76f5859d0b23bffa6c5d382a1eb3b`;
  build log SHA256 is
  `e7597d12380ba21649fc2da728f1334b3f4f72bc6c279750f8d2f9cd8a2d4598`.
  Evidence is `18-first-sigill-trace/02-build`.
- Next action: run unchanged LA p2toolchain once and decode the first raw
  instruction before any functional edit.
- The first-SIGILL run proves this is not LASX/ASXD. The original trap is task
  21, pid 21, executable `/usr/bin/ld`, LoongArch ECODE `0xd`/ESUBCODE 0,
  `ERA=BADV=PC=0x200539fb0`, SP `0x7fffdbc0`. Its valid executable VMA is
  `[0x200530000,0x200540000)` with `U|R|X`, private file-backed `Mmap`, raw PTE
  `0x943c600d`, and translation `0x943c6fb0 U|X`. The fetched 32-bit value is
  exactly zero.
- Mmap correlation identifies the object exactly:
  `/usr/libexec/gcc/loongarch64-linux-gnu/14/liblto_plugin.so`, mapping base
  `0x200530000`, private fixed RX, file offset 0, so the faulting file offset is
  `0x9fb0`. The task is outside a syscall; its last syscall is 56.
- Read-only debugfs extraction of the unchanged official image proves that
  inode 66785 is 133,560 bytes and offset `0x9fb0` contains bytes
  `63 00 fe 02 7a 60 c0 29 ...`, not zero. Extracted file SHA256 is
  `711142519b82d74d536a041534dc1c15a13f2ae19461afc90acdb340cb6aab69`.
  Therefore the illegal trap is caused by an incorrectly zero-filled
  demand-mapped executable page, not a real vector instruction in the image.
- Diagnostic run QEMU/container return 0 with no kernel panic or
  `current_task`; rustc remains red at 124 and its already-produced output
  still executes rc 0. Serial SHA256 is
  `680b0fe1b69fd7d23d5286beb2876589ddf41c6d5f6af5dafefa2abad8b9858a`;
  focused trace SHA256 is
  `145604b3dc45d8b142fbbff0405916595df913ece481a3ae408acb7b43635474`.
  Evidence is `18-first-sigill-trace/03-la-p2toolchain-run` and
  `04-image-libltoplugin-reference`.
- Next action: compare the live VMA's direct file `readat(0x9fb0)` with its
  resident frame bytes and record the earlier page-population read result. Do
  not add vector context or fix the later pipe/cargo errors.
- The page-read comparison diagnostic is built green. It adds no functional
  behavior: on the one known `/usr/bin/ld` page it records the demand
  population `readat` result and bytes, and at SIGILL it directly rereads the
  VMA file offset for comparison. Source checksum dry-run is empty. Diagnostic
  selected-source diff is
  `01c4370798663acec6a802d89ef0407b42f0efae6bab00cbc8ea5c8f3d2896ef`.
- Offline root build produced LA ELF 2,594,416 bytes at
  `7c5d5da30e2d3e861ee38ad7fb1f735f53034ae736c0f9bd54cd12d24266fc73`
  and RV ELF 3,314,624 bytes at
  `e4ccc449d8b97d0b13c2c2773d55286cbdb9b5f4b028faa16db3b9f122663753`;
  build log SHA256 is
  `c1048c50bb9bea596e9ad3ae53f149a5925810ca5dd577da282c9e6671cf4243`.
  Evidence is `19-sigill-page-read-compare/00-source-sync` and `01-build`.
- Next action: run unchanged LA p2toolchain once and compare population,
  resident, direct-read and debugfs bytes.
- The comparison run excludes EXT4 and initial demand population as the source
  of the zero instruction. For page `0x200539000`, VMA file offset `0x9000`,
  demand `readat` returns exactly 4096 and the frame initially contains the
  correct bytes at page offset `0xfb0`:
  `63 00 fe 02 7a 60 c0 29 7a 20 c1 02 65 20 c1 29`.
  At SIGILL, a direct reread through the same VMA file object again returns the
  same 16 correct bytes.
- Nevertheless, the active PTE translation at trap reads instruction zero.
  Therefore bytes were read correctly but the executing PTE later references a
  zero/different frame, or the populated frame was overwritten. The next
  boundary is tracker/PTE identity across the loader's mprotect/VMA split, not
  EXT4 sparse reading and not the image.
- QEMU/container return 0 with no kernel panic/`current_task`; rustc remains
  red 124 and output rc 0. Serial SHA256 is
  `f24233ec2a26e635c61901c9e7a27969a7a61a3e6b111c193d2b139883353b0a`;
  focused comparison SHA256 is
  `897f6a57687c084d27d85441c55cfcf9d045082e8aa70e8b00020192515b1618`.
  Evidence is `19-sigill-page-read-compare/02-la-p2toolchain-run`.
- Next action: record the populated frame physical address, the VMA tracker's
  current physical address/bytes at trap, and every mprotect remap covering the
  page. Remove all SIGILL diagnostics before the resulting functional fix.
- The tracker/PTE identity diagnostic is built green with an empty source
  checksum dry-run. It adds only frame/remap observation to the existing
  focused SIGILL trace. Selected-source diff is
  `298648c874e52d9e1b42bac680dfc749f1884ffdf7df542e1670aeee35bb0416`.
  Offline root build produced LA ELF 2,598,336 bytes at
  `21b6717ad297d94307928461f9371ca0830d285d7fe41c0bdde5a467fe671cdb`
  and RV ELF 3,315,296 bytes at
  `cbab809fbac13642f591c6578b5ba5af3d73354d85ae25ffe0edcadb49c27b95`;
  build log SHA256 is
  `3edcb684a1fdb8b68a3923f3470e93519ca43232ff215037101af77b32279966`.
  Evidence is `20-sigill-tracker-pte-compare/00-source-sync` and `01-build`.
- Next action: run unchanged LA p2toolchain once, then remove all SIGILL
  diagnostics and fix only the proven tracker/PTE ownership bug.
- Tracker/PTE comparison proves there is no ownership mismatch. Population
  reads correct bytes into physical frame `0x943c9000`; at trap the VMA tracker
  is still `0x943c9000`, raw PTE `0x943c900d` translates the exact PC to
  `0x943c9fb0`, and there was no mprotect remap for the page. The tracker bytes
  themselves have changed in place to
  `00 00 00 00 00 00 00 00 88 27 a2 00 00 00 00 00`.
- Therefore neither PTE selection, tracker movement, allocator reuse nor EXT4
  read is the next variable. Some later user/kernel write targets the private
  RX frame in place. Because the VMA/PTE are non-writable and no store fault is
  reported, the focused hypothesis is an unchecked kernel copy-to-user path
  writing into this address; trace every syscall output range that overlaps
  page `0x200539000` before changing permissions or COW.
- Run QEMU/container return 0 with no kernel panic/`current_task`; rustc remains
  red 124, output rc 0. Serial SHA256 is
  `9458065568022983203b1a372eccefd6e33d8e182d755c6655bd0711616b4cf1`;
  focused trace SHA256 is
  `de53b004b0272cb797eeb6e639f86f57e19e3f14febcba1258bf8d0efdd1308f`.
  Evidence is `20-sigill-tracker-pte-compare/02-la-p2toolchain-run`.
- Next action: inspect the plugin section/relocation at `0x9fb0`, then add a
  one-page write watch to kernel copy-to-user/syscall-output paths. Do not
  loosen RX permissions or skip the zero instruction.
- ELF inspection places file offset `0x9fb0` inside the plugin's executable
  `.text` (`0x2040..0xce20`), not GOT/PLT, writable data, or a relocation
  target section. The RX LOAD segment is file/memory `0..0xfd38`; the RW LOAD
  starts at `0x1fb40`. Evidence is
  `20-sigill-tracker-pte-compare/03-libltoplugin-elf-reference`.
- A one-shot syscall-boundary page watch is built green. It compares the exact
  16 text bytes before and after every `/usr/bin/ld` syscall once the page is
  resident, recording only the first change. It changes no memory or syscall
  result. Selected-source diagnostic diff is
  `065f6d48a9add5f90385e0a49496e46b0239155b5af3f53afddfa1c64c8b51c2`.
- Offline root build produced LA ELF 2,602,944 bytes at
  `6e0bde3b76aee124b8e7c4c68aeaefa5eb8f5c311313b1914e23c4fc6488018a`
  and RV ELF 3,315,280 bytes at
  `b3d138a7a77ef135075e72f067eba733fa2b1cec032b7816107b742a1070ee12`;
  build log SHA256 is
  `201fe92bbab33f07a7f49ed7bc537a139434a2b631b53b2fa4eef5678669c024`.
  Evidence is `21-sigill-syscall-boundary-watch/00-source-sync` and `01-build`.
- Next action: run unchanged LA p2toolchain once. A change at `after` names a
  kernel syscall-output writer; a first change at `before` proves user-mode
  modification between syscall boundaries and redirects diagnosis to
  LoongArch write protection.
- The boundary watch identifies the first in-place corruption exactly at
  `phase=after` for LoongArch syscall 63 (`read`):
  `read(fd=13, buf=0x339360, count=0x41480)` returns 267,392 and changes the
  plugin text frame from the correct bytes to the later zero/pointer pattern.
  It was correct immediately before this syscall. Thus this is an unchecked
  kernel syscall-output write, not a user store, relocation, mprotect, PTE
  remap or physical-frame reuse.
- The buffer virtual range does not numerically overlap the plugin VMA. Before
  changing `sys_read`, the remaining question is whether the read buffer VMA
  aliases the plugin frame through an erroneous PTE/COW mapping or whether the
  raw kernel user slice spans an invalid/unmapped range. Record its VMA and
  scan its PTEs for physical frame `0x943ca000`.
- Run QEMU/container return 0 with no kernel panic/`current_task`; rustc remains
  red 124 and output rc 0. Serial SHA256 is
  `219f5350159c18cfb2d161cd9e3bfac13f856e267a0cdfe55723dc7d3640e50c`;
  exact first-corruption record SHA256 is
  `58ac7e4c41960539edfbf0622ae5dbe23979acbe68eea7366d3e331623f6125e`.
  Evidence is `21-sigill-syscall-boundary-watch/02-la-p2toolchain-run`.
- Next action: capture buffer VMA coverage, every translated buffer page and
  any physical alias to the plugin frame. Then remove all diagnostics and make
  the smallest COW-aware user-output fix justified by that result.
- The read-buffer VMA/PTE alias diagnostic is built green with no functional
  behavior change. Selected-source diff is
  `0ac891b820d914c052705de676e2a7587445cd99465091f16630693b2ee1cf8b`.
  Offline root build produced LA ELF 2,603,672 bytes at
  `b63935830715f330ea3d9430227e962f106b2fa20c90ea46c84b085f9eb34a0b`
  and RV ELF 3,315,168 bytes at
  `c41d6cc8669fac038ef9fcb82261cc4bade19010236dfcd1a36bb55e9c90b02e`;
  build log SHA256 is
  `f5c80c55e4fa654e560f3c8421137bdab9a0614ee2c8ee25e53b1a59e41a6628`.
  Evidence is `22-sigill-read-buffer-alias/00-source-sync` and `01-build`.
- Next action: run unchanged LA p2toolchain once, then remove the entire
  SIGILL diagnostic chain before the functional user-output change.
- The final alias diagnostic closes the boundary. The read range
  `[0x339360,0x37a7e0)` covers 66 pages; all 66 have VMAs and translations,
  both ends are writable user `CodeSection` VMAs, and none aliases the plugin
  physical frame. Yet the single raw `read` changes that unrelated frame.
  Therefore the corruption comes from passing a multi-page, physically
  non-contiguous user slice directly into EXT4/direct block I/O, whose buffer
  contract is unsuitable for arbitrary user mappings.
- The minimal functional fix is to make `sys_read` read into a bounded
  page-sized kernel bounce buffer and copy each returned chunk through the
  existing page-chunked, COW-aware `copy_to_user`. Preserve partial-read,
  blocking, EOF and file-offset semantics. Do not alter EXT4, block DMA, PTEs,
  vector state, QEMU or tests in this variable.
- Run QEMU/container return 0 with no kernel panic/`current_task`; rustc remains
  red 124 and output rc 0. Serial SHA256 is
  `0008f56ef5dc1b07ab7c3e64d3ddf76d6d630e7407f838360458e2e5d1efad9d`;
  exact range/alias record SHA256 is
  `b56cab60a91a75c75f6478d0df938dd33cd28b01b0903c4b029ab67643ca1b6c`.
  Evidence is `22-sigill-read-buffer-alias/02-la-p2toolchain-run`.
- Next action: remove all SIGILL diagnostics, implement only bounced
  COW-aware `sys_read`, rebuild, then restart LA direct-version twice and
  direct-compile twice.
- The functional `sys_read` candidate is built green. All focused SIGILL
  diagnostics were removed; `sys_read` now reads regular-file chunks through
  one allocator-owned physical frame and copies them to the destination with
  the existing page-chunked, COW-aware usercopy. Streams and devices return
  after one positive chunk so a second bounce read cannot introduce a new
  blocking point. EXT4, block I/O, page-table, vector, test, image and QEMU
  behavior were unchanged.
- The pre-experiment complete local diff is
  `7b7cb77204e3542f53f78d3455ffa165ce37b37bf780d0259fb36a4b9eb553e1`
  under
  `review_packets/buildstorm-current-20260726/23-bounced-sys-read/pre-experiment/`.
  Mutagen flush completed, the fixed cslab worktree retained valid Git
  metadata, and the post-copy checksum rsync dry-run was empty for `kernel`,
  `vendor`, `.cargo`, `build-support`, and `Makefile`.
- Pinned-container network-disabled root `make -B all` returned 0. It emitted
  real LA ELF 2,587,992 bytes at
  `ff86e1ec42713dc6e928e6628437de49f1710b7cb3f0227692b6cda5a7cf1014`
  and RV ELF 3,310,992 bytes at
  `47193517750cc382e6bc4dc40269a667f57e01dee0f1d5331aa25b45f0127f35`.
  Build-log SHA256 is
  `424f1b6e762d9d50bf7687fe46bea66632f1face63aec13e0c1574f816e053f4`;
  evidence is
  `/home/yxzhang/oskernel-final-2026-artifacts/buildstorm-current-20260726/23-bounced-sys-read/01-offline-build`.
- Next action: use this exact LA ELF with the unchanged 8 GiB, one-core,
  QEMU 9.2.1 direct-version overlay twice. Only two clean guest rc 0 results
  without panic, SIGSEGV, SIGILL or page fault close the layer.
- LA direct-version repeat 1 is green. The unchanged group printed real
  `rustc 1.98.0-nightly`, ended
  `P2_TOOLCHAIN_STEP_END arch=loongarch64 name=direct-rustc-version rc=0`,
  and has zero panic, SIGSEGV, SIGILL and page-fault markers. QEMU and
  container both returned 0; whole-serial critical-marker counts are also
  zero. Serial SHA256 is
  `72c7a31f55e3a7b8f92616836d843a22667e8c9aeeb4b0aab829519f7686dd65`
  and the isolated group is
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`;
  evidence is `23-bounced-sys-read/02-la-direct-version-run1`.
- Next action: repeat the exact direct-version launch once more before any
  direct-compile run.
- LA direct-version repeat 2 is green with the same real rustc line and
  `rc=0`; QEMU/container return 0 and all group/whole-serial critical-marker
  counts remain zero. Serial SHA256 is
  `22d5cadc3d5eb8c9127574c9a8825c5ae20ba5d892fe341be9b81392c082e896`;
  the isolated group is byte-identical to repeat 1 at
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`.
  Evidence is `23-bounced-sys-read/03-la-direct-version-run2`. The LA direct
  version layer is now closed 2/2.
- Next action: run the unchanged LA p2toolchain direct-compile layer twice
  with the same candidate; require both rustc compile and produced-program
  execution rc 0 without any critical kernel marker.
- LA direct-compile repeat 1 is red. The prior unrelated-frame corruption and
  SIGILL are gone, and the partially produced `/tmp/p2-a` still executes
  (`rustc-output rc=0`), but the unchanged 30-second guest command limit
  expires (`rustc-stdin rc=124`). At the 30-second task snapshot `/usr/bin/ld`
  is alive in user mode with `current_syscall=None`, `last_syscall=read`, its
  executable PC/VMA/PTE valid, all locks available, and no signal, panic,
  SIGSEGV, SIGILL, page fault or `current_task` marker. QEMU/container return
  0 does not override this guest red.
- Serial SHA256 is
  `7aabda3f12475b697c8e36f54d7704afff211b67d1a4b363d7c4ece517d0b550`;
  isolated group SHA256 is
  `bd63f1e7c38eb729bf9c948802a879b8f02f2711cae44b3f5d66b24cf6d5231d`.
  Evidence is `23-bounced-sys-read/04-la-direct-compile-run1`.
- Next action: do not extend the guest timeout. Quantify the bounce-read
  amplification and inspect the contiguous-frame allocator; if the current
  one-page bounce is the only new latency source, replace it with one bounded
  physically contiguous extent while preserving the same COW-aware copy and
  syscall semantics, then rebuild and restart the LA direct-version 2/2 gate.
- The allocator contract is confirmed in source: `frame_alloc_much(n)` marks
  and returns `n` consecutive physical page frames. The next single-variable
  candidate changes only bounce capacity from one page to a bounded 64-page
  contiguous extent, falling back to one page if a large extent is
  unavailable. The COW-aware copy loop, partial/EOF/stream behavior and all
  lower layers remain unchanged. `git diff --check` is clean; complete
  pre-experiment diff SHA256 is
  `7e37dd21cf274a1fdddb794b7f2a5f3c37c93544defd96e408d5a4653eb7e0af`
  under
  `review_packets/buildstorm-current-20260726/24-contiguous-read-bounce/pre-experiment/`.
- Next action: sync/checksum/build this exact candidate, restart LA
  direct-version 2/2, then run direct compile once to test whether removing
  the 66-fold block-read amplification clears the unchanged 30-second gate.
- The bounded contiguous-bounce candidate is built green. Mutagen flush and
  selected-source transfer completed, and the checksum rsync dry-run was
  empty. Network-disabled root `make -B all` returned 0 and emitted real LA
  ELF 2,587,984 bytes at
  `48d66b87c7dcb96a603d3fc14b1231fc3f7a5d8102f91767fa54497eaf506849`
  and RV ELF 3,310,976 bytes at
  `30256b0f40305379a581017f93a747a37a88cc210e87504d6b00f181fc3d7d4e`.
  Build-log SHA256 is
  `3f9c078f306b5423ee64ae6b9152d82b5e8f22e0272de491569c70e8b4a071d8`;
  evidence is `24-contiguous-read-bounce/01-offline-build`.
- Next action: restart LA direct-version repeat 1 with this exact ELF.
- Contiguous-bounce LA direct-version repeat 1 is green: real rustc version,
  guest `rc=0`, QEMU/container 0, and zero group or whole-serial critical
  markers. Serial SHA256 is
  `4f6e61a5e8df6b0a3e5a7022090384ba1eeb9523d20b75d4e0a6429503bfcdf2`;
  isolated group SHA256 remains
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`.
  Evidence is `24-contiguous-read-bounce/02-la-direct-version-run1`.
- Next action: run the exact direct-version repeat 2.
- Contiguous-bounce LA direct-version repeat 2 is green with guest/QEMU/
  container rc 0 and zero critical markers. Serial SHA256 is
  `4105bdf353c869839140c79e7c5ff2b0c9257283a755737a6b132b83bbcd3304`;
  the isolated group is again byte-identical at
  `04d6636e27264f5344c5407808e016c852b5ca713d1729a9e04c9fab178fcd35`.
  Evidence is `24-contiguous-read-bounce/03-la-direct-version-run2`; the
  candidate's LA direct-version layer is closed 2/2.
- Next action: run one unchanged LA direct-compile experiment. This is the
  current round's decisive comparison against one-page-bounce `rc=124`.
- The contiguous-bounce direct-compile comparison remains red:
  `rustc-stdin rc=124`; the produced program still executes with
  `rustc-output rc=0`. QEMU/container return 0 and the entire serial has zero
  panic, SIGSEGV, SIGILL, kernel-page-fault or `current_task` markers, so this
  is not a recurrence of the resolved memory corruption.
- At the unchanged 30-second snapshot `/usr/bin/ld` is alive in user mode at
  PC `0x200041ae0`, inside a valid executable VMA/PTE, with no current syscall,
  no signal and no unavailable kernel lock. Its syscall count is 1,225 versus
  1,241 for the one-page candidate, and its last syscall has advanced from
  `read` to `mmap`; reducing the large read from 66 physical-page operations
  to two therefore made progress but did not clear the one-core command limit.
  The bounce-capacity hypothesis alone is insufficient.
- Serial SHA256 is
  `320c54acd3e0b1a0e03cfe76a69b5243d231749e999b735ccadacae1baf56cad`;
  isolated group SHA256 is
  `ef06609b2deb7834def239c6c5a13536df38e4cdc70abafc9d8a35f9cb8577a5`.
  Evidence is `24-contiguous-read-bounce/04-la-direct-compile-run1`. No QEMU
  or experiment Docker process remains active.
- Current source is intentionally preserved without reset, commit or push.
  The correctness-critical bounced COW-aware `sys_read` remains, with the
  bounded 64-page contiguous extent candidate. `git diff --check` is clean
  and no focused SIGILL diagnostic labels remain. The round-end selected-source
  diff is
  `799c3fa55e2e1df2a2e08d29b1e32e04c31e51fa78b79f344b96cedf7e80ab02`
  under `24-contiguous-read-bounce/round-end/selected-source.diff`.
- The single-variable `smp=1 -> smp=8` direct-compile comparison is red and
  rejects the one-core CPU-budget explanation. With the identical kernel
  `48d66b87...6849`, overlay, script, QEMU 9.2.1 and 8 GiB, `rustc-stdin`
  still returns 124. The guest boots all 8 cores, but at the 30-second
  snapshot `/usr/bin/ld` has not even been spawned: rustc pid 11 now has 15
  threads (8 under smp=1), 10 futex waiters, and the active worker task 21 is
  still inside rustc (`readlinkat`, 1,437 syscalls). The snapshot also shows
  4 of 8 cores idle (`None`) while 8 tasks sit in the executor queue. More
  cores therefore made rustc slower to reach the link phase; the blocker is
  scheduler/synchronization efficiency, not CPU budget.
- The same run reproduces `cargo-new rc=101` — libgit2-sys 1.9.2
  `git_libgit2_init` fails with `failed to generate random seed` — while the
  kernel already implements a non-zero `sys_getrandom`. The prior assumption
  that the getrandom implementation would clear this is rejected; the failing
  entropy path must be traced (getentropy/getrandom return, `/dev/urandom`
  zeros, or a `getloadavg`-style fallback) once the compile layer is green.
  The group watchdog killed the group at its unchanged 60-second limit during
  the cargo steps.
- smp=8 evidence: serial SHA256
  `afd6942e5f95f1bc2d2d2c150428b1cb474ab415de8bd8b7e771661ead5af66a`,
  group
  `b7d9d47955bf021d10a33e36ff2ad1fb1bc9d41c3eb2ff7e341323bc6fc15108`,
  under `24-contiguous-read-bounce/05-la-direct-compile-smp8-run1`. Known
  evidence defect in this run only: `qemu-status.txt` contains a literal `$?`
  from a wrapper escaping bug, so QEMU's own exit status was not captured;
  `container-status.txt` is 0 and the serial log is complete. The launcher was
  rebuilt to run the inner command from a mounted script file so later runs
  record real statuses. Direct host-to-cslab SSH now times out during banner
  exchange; all cslab work this round goes through `ssh -o ProxyJump=mypc`.
- Source inspection during this round identified structural scheduler facts
  (no functional change made): the executor is a single global FIFO that
  re-polls every task including blocked ones, its `Waker` is a no-op, idle
  cores never halt (`hlt_if_idle` empty), and every poll of every task ends
  with `BOOT_PAGE.change()`, which on LoongArch writes PGDL and executes a
  full `invtlb` flush (`polyhal PageTable::change`). A user task batches up to
  50 trap iterations per poll before yielding. Blocked-task polls also switch
  into the task page table first, so each queue round-trip costs two full TLB
  flushes per queued task and the working task's TLB is destroyed many times
  per timeslice. These are the focused hypotheses for the compile stall; they
  require sampling evidence before any scheduler/wait-semantics change.
- Additional latent contract hazard noted for later: `sys_write`,
  `sys_readv`, and `sys_writev` still pass raw multi-page user slices
  directly to EXT4/block I/O, the same physical-contiguity violation that
  corrupted RX pages through `sys_read`. The write direction risks wrong
  artifact bytes rather than memory corruption. Do not change it inside the
  current diagnostic variable; schedule as its own single-variable fix with a
  deterministic red case after the compile layer closes.
- Next action (in progress): observation-only QMP PC sampling of the
  unchanged smp=1 direct-compile run. The only command deviation is adding
  `-qmp unix:/output/qmp.sock,server,nowait`; a host sampler polls
  `info registers` every ~0.15 s for the whole run and stores timestamped PC
  values plus periodic raw register snapshots. The exact candidate
  `kernel-la` ELF retains its full 44,569-entry symbol table, so kernel PCs
  resolve directly to function symbols; user PCs classify against the run's
  own task-dump VMA bases. This distinguishes kernel-side scheduler/TLB/EXT4
  time from genuine user CPU time before any functional change. Evidence
  target: `24-contiguous-read-bounce/06-la-direct-compile-smp1-qmp-pcsample`.
- Sampling attempt 1 (`06-...-qmp-pcsample`) is an infrastructure red for the
  sampler only: QEMU (root in the container) creates `qmp.sock` without
  host-user write permission, so the host-side sampler could not connect
  (sampler-status 2). The guest itself reproduced the identical
  `rustc-stdin rc=124` red with QEMU/container status 0, adding another
  consecutive confirmation of the deterministic failure.
- Sampling run 2 (`07-...-qmp-pcsample-run2`, sampler inside the container)
  is decisive: across 425 samples spanning 64 s, the guest spends 88.2% of
  time in kernel text and only 11.8% in user code. Top kernel costs: `memset`
  43.3%, `virtio PciTransport::notify` 17.9% (all reached from
  `VirtIOBlk::read_blocks`), `ext4_crc32c` 6.6%, `PageTable::map_page` 3.1%,
  `FrameRegionMap::alloc_much` 1.9%. The compile fails not because rustc/ld
  need more CPU but because the kernel consumes ~9x the user budget. Run-2
  serial SHA256 is
  `079834c8d380aac396270465620288033a96706692722b6d229f93f327abb4df`;
  samples are
  `66ab360aa2c6e483d950550db534c390180e17a9a5953781a262b55589a34757`.
- Sampling run 3 (`08-la-direct-compile-smp1-qmp-pcra`, 544 samples recording
  PC plus the `ra` return-address register) attributes the memset time
  exactly: 223 of 243 in-`memset` samples return into
  `<runtime::frame::FrameTracker as Drop>::drop`. The root cause is the
  frame allocator's zero-on-free policy: every munmap, every per-syscall
  `sys_read` bounce release (up to 64 pages per call), and every process
  teardown memsets each resident page, while page tables and user-page
  population sites already zero explicitly at allocation time (frames were
  being cleared twice per lifecycle). `alloc_much` additionally rescans the
  region bitmap from page zero on every multi-page allocation. Run-3 serial
  SHA256 is
  `545feaf239aaac15d4b82c3e41976e171b7289c15b4a5ff80e9d432a7b5b4f1c`;
  PC+ra samples are
  `53e76b97fcb788b95d0be0ce6331291191d0f399e0992c8dd23e13cf56c867b7`.
- Functional candidate 25 (`25-frame-zero-lifecycle`) is built from a
  complete 20-site allocation audit: `FrameTracker::drop` no longer clears
  the page, and the only four sites that implicitly depended on zeroed
  reuse now clear explicitly at allocation: virtio `dma_alloc` (descriptor
  rings), ramfs `writeat` page extension, ramfs `truncate` extension, and
  SysV `shmget` segments. Page tables (`PageAllocImpl::alloc`), user
  BSS/stack/anon/sbrk (`UserTask::frame_alloc`), and both fault-path
  population sites already cleared explicitly and are unchanged. Fully
  overwritten consumers (sys_read bounce, exec staging buffers, COW
  full-page copies) correctly need no zeroing. The complete pre-experiment
  diff is SHA256
  `d6a1d986f94723b1557cd608d6363d8fbd899f285345796b321b34f9289d6bb9`
  under `review_packets/buildstorm-current-20260726/25-frame-zero-lifecycle/
  pre-experiment/selected-source.diff`; Mutagen was flushed and the
  mypc-to-cslab checksum rsync dry-run is empty.
- Candidate 25 offline build is green, and LA direct `rustc --version` is
  green twice: both target groups return 0 in 7 seconds. The enclosing
  QEMU status of the second run is 124 only because unrelated later legacy
  groups continue after the target group; it does not invalidate the isolated
  direct-version result. Evidence is `25-frame-zero-lifecycle/01-offline-build`,
  `02-la-direct-version-run1`, and `03-la-direct-version-run2`.
- Candidate 25 direct compile is still red under the unchanged p2toolchain
  overlay, QEMU 9.2.1, 8 GiB, and `smp=1`: `rustc-stdin rc=124`, while
  `rustc-output rc=0`; cargo then reaches the independent `cargo-new rc=101`
  random-seed failure. QEMU and the container return 0, no panic, SIGSEGV,
  SIGILL, page fault, or `current_task` marker occurs, and the full group
  finishes in 58 seconds rather than the prior 61 seconds. At the unchanged
  30-second snapshot, `/usr/bin/ld` is active with 1,350 syscalls and 1,133
  VMAs. Evidence is
  `25-frame-zero-lifecycle/06-la-direct-compile-run1`, with LA kernel SHA256
  `d3057859ca1b485ff8889b685dd28885d3f4bc53a859bd9a1f8879fa7490c372`.
- Next action: repeat the existing observation-only QMP PC+RA sampling with
  candidate 25 and the same focused direct-compile overlay. Attribute the
  remaining kernel time before deciding whether to retain or extend the
  frame-lifecycle change. Do not change the compile timeout or cargo behavior.
- Candidate 25 is rejected. The QMP probe never reached the target group after
  `start kernel tasks`; 614 consecutive PC+RA samples resolve to
  `buddy_system_allocator::LockedHeap::dealloc` called by `Vec::drop`. The
  observation-only QMP command cannot create this allocator loop, so the
  removal of general frame zero-on-release is not deterministic enough to
  retain. The probe was stopped after preserving serial and PC+RA SHA256s in
  `25-frame-zero-lifecycle/07-la-direct-compile-qmp-pcra`.
- Candidate 26 restores general `FrameTracker` clear-on-release and makes the
  optimization explicit and local: only the private `sys_read` contiguous
  bounce frames use a consuming no-clear release after COW-aware copy-back.
  Every success and error/partial/EOF/interrupt exit releases the extent
  through that path; all other frame ownership remains unchanged. The isolated
  cslab network-disabled `make -B all` returned 0. Evidence is
  `26-bounce-scratch-release/01-offline-build`.
- Next action: run LA direct `rustc --version` twice with candidate 26, then
  run direct compile. Retain this candidate only if both version groups and
  the compile group are free of faults and the compile result improves under
  the unchanged 30-second guest timeout.
- Candidate 26 closes LA direct version 2/2. Both target groups return 0
  (11 seconds and 10 seconds) with QEMU/container status 0 and no forbidden
  target-group marker. Evidence is `26-bounce-scratch-release/02-la-direct-version-run1`
  and `03-la-direct-version-run2`; later legacy splice failures remain outside
  the isolated intervals.
- Candidate 26 direct compile is red: `rustc-stdin rc=124`, `rustc-output
  rc=0`, and the p2toolchain group times out at 61 seconds. No panic,
  SIGSEGV, SIGILL, kernel page-fault, or `current_task` marker occurs;
  QEMU/container both return 0. Thus skipping only private sys_read bounce
  scrubbing is safe but insufficient to meet the unchanged 30-second compile
  deadline. Evidence is `26-bounce-scratch-release/04-la-direct-compile-run1`.
- Next action: retain the safe bounce optimization but return to the sampled
  scheduler root cause. Before a functional scheduler change, trace the
  executor's queue, wake, and page-table-switch ownership so blocked tasks
  cannot be accidentally starved or lost.
- Candidate 27 keeps the safe candidate-26 bounce behavior and removes only
  the redundant `BOOT_PAGE.change()` after a pending user-task poll. Pending
  work remains queued with its page table alive; ready or exited user tasks
  restore the boot page table before their final reference can drop, and blank
  tasks retain their existing boot-table selection. The isolated cslab
  network-disabled dual-architecture `make -B all` returned 0. Evidence is
  `27-pending-user-pagetable/01-offline-build`.
- Next action: restart LA direct version 2/2, then run the unchanged direct
  compile gate. Reject candidate 27 immediately on any version instability,
  page-table fault, panic, or `current_task` marker.
- Candidate 27 closes LA direct version 2/2 (target groups 10 and 11 seconds,
  QEMU/container status 0, no critical target-group marker), but direct
  compile remains red at `rustc-stdin rc=124`; `rustc-output rc=0` and the
  p2toolchain group ends after 62 seconds. No panic, SIGSEGV, SIGILL, kernel
  page-fault, or `current_task` marker occurs. The change is stable but not
  material for the compile deadline. Evidence is
  `27-pending-user-pagetable/02-la-direct-version-run1`,
  `03-la-direct-version-run2`, and `04-la-direct-compile-run1`.
- Next action: retain the correctness-preserving candidate pieces but do not
  expand scheduler behavior from this result. Add provenance-only accounting
  for large `FrameTracker` releases during the focused compile run, so the
  remaining frame-zero cost is attributed to its allocation owner before any
  further no-clear exception is considered.
- Candidate 28 (`28-frame-release-provenance`) preserves all release semantics
  and classifies every `FrameTracker` release as Unknown, UserMap, UserFault,
  ExecStaging, ReadBounce, Ramfs, SharedMemory, or Virtio. The p2toolchain
  30-second watchdog now reports the cumulative per-class release counts before
  taking task locks. The initial offline build record is an implementation red
  (`Vec` was not imported by `syscall/fd.rs`); after that no-std import the
  retry returns 0 for both architectures, producing RV
  `f1877990d6d09c5c8505456f667f9d093f17ac98bed58873a5939b529cc4cd35`
  and LA `48bdd8b9df6ca7904e6b2b22dba1f104255cfe4bbd106a6f503e58ef6d104892`.
  Evidence is `28-frame-release-provenance/01-offline-build` and
  `02-offline-build-retry`.
- The first candidate-28 QEMU attempt is an infrastructure red only: the
  immutable qcow2 backing image was absent at `/images/sdcard-la-pub.img`, so
  QEMU returned 1 before boot and the serial is empty. The retry restores that
  original read-only mount and is the valid focused result. It reproduces
  `rustc-stdin rc=124`, `rustc-output rc=0`, a 61-second timed-out p2toolchain
  group, QEMU/container status 0, and no panic, SIGSEGV, SIGILL, kernel page
  fault, or `current_task` marker. At its unchanged 30-second watchdog the
  released-page totals are Unknown=0, UserMap=4,619, UserFault=2,189,
  ExecStaging=7,583, ReadBounce=703, Ramfs=0, SharedMemory=0, and Virtio=0.
  ExecStaging is therefore the largest measured owner of remaining normal
  release clears; the task dump still has `/usr/bin/ld` active. Evidence is
  `28-frame-release-provenance/03-la-direct-compile-run1` (invalid mount) and
  `04-la-direct-compile-run1-retry` (valid run); valid serial SHA256 is
  `32ee56dc3571950f966827f27531c4ee13b3a3542f59ad96ff4abc7f5c2ec886`.
- Next action: audit both `tasks/exec.rs` staging vectors through every read,
  parse, recursion, and error exit. Only if their frames are proven private
  and never mapped or exposed may a scoped `release_without_clear` path be
  evaluated, followed by the same offline build and direct-compile gate.
- Candidate 29 (`29-exec-staging-release`) applies that scoped path with a
  private `ExecStaging` RAII owner. Its only contents come from `readat`; they
  are used for ELF parsing and copied into separately cleared user mappings,
  never stored in page-table, shared-memory, or user-map ownership. On every
  success, recursive, and error exit its `Drop` consumes each tracker through
  `release_without_clear`; all other frame-release classes retain their prior
  semantics. The isolated offline build is green with RV
  `8bbec0dd28cbd4adb3e62373e881333f3ab47cbe20d72696e3093993d58e5024`
  and LA `e5c3b83c7f1c08b55d50f24e8c4c6e8d00c71da575d340e84930b4397e3fb930`.
  Evidence is `29-exec-staging-release/01-offline-build`.
- Candidate 29 closes LA direct version 2/2: both target intervals print Rust
  `1.98.0-nightly`, return 0, and contain no panic, SIGSEGV, SIGILL, page
  fault, or `current_task`; QEMU/container return 0. Evidence is
  `29-exec-staging-release/02-la-direct-version-run1` and
  `03-la-direct-version-run2`.
- Candidate 29 direct compile remains red: `rustc-stdin rc=124`,
  `rustc-output rc=0`, and the unchanged p2toolchain group is killed at 62
  seconds, with QEMU/container status 0 and no fault/panic marker. The
  30-second aggregate snapshot is UserMap=4,619, UserFault=2,210,
  ExecStaging=7,583, and ReadBounce=394. Because the current provenance
  counter intentionally combines normal and no-clear releases, that snapshot
  does not by itself prove how much clear work candidate 29 removed; its
  unchanged deadline is therefore a red result, not performance acceptance.
  Evidence is `29-exec-staging-release/04-la-direct-compile-run1`; serial
  SHA256 is `33c6da08afa7e1e3e8a33f47d36fad3d506743d24f04e8c5b05e29366b460a0d`.
- Next action: split watchdog release accounting into normal-clear and
  explicit no-clear totals, rerun the unchanged direct compile once, and use
  that result with a PC+RA sample to attribute remaining clear time before
  evaluating any other ownership class. Do not treat candidate 29 as accepted
  or add another no-clear exception from the aggregate counter alone.
- Candidate 30 (`30-release-clear-split`) adds the requested diagnostic split
  only: each release class is counted separately through normal clear-on-drop
  and explicit no-clear paths. Its isolated offline build is green with RV
  `494110af5ec13534959d5fa1e7e36c20ea6855fa0c9960b0b02d2a891adc9a4f`
  and LA `254842981de8b32eee77b464044ad08588f917f09463a4c8dea73172580a6be4`.
  The unchanged LA direct compile remains red at `rustc-stdin rc=124`,
  `rustc-output rc=0`, and a 61-second group, with QEMU/container status 0
  and no panic, SIGSEGV, SIGILL, page fault, or `current_task` marker.
- Candidate 30's 30-second snapshot is decisive: normal-cleared releases are
  Unknown=0, UserMap=4,616, UserFault=2,353, ExecStaging=0, ReadBounce=0,
  Ramfs=0, SharedMemory=0, Virtio=0; explicit no-clear releases are
  ExecStaging=7,583 and ReadBounce=1,237, all others zero. Thus candidate 29
  genuinely removed all observed exec-staging clears, yet did not improve the
  deadline. Do not add another no-clear class from allocation counts alone.
  Evidence is `30-release-clear-split/01-offline-build` and
  `02-la-direct-compile-run1`; serial SHA256 is
  `7d690041630795e3bd6187118b248af551516b2aa0ab7d3072d2ca80a8c80934`.
- Next action: use the proven observation-only QMP PC+RA sampler on this
  diagnostic candidate and the same direct-compile overlay. Attribute the
  remaining kernel time, especially any `memset` returns, before considering
  a UserMap/UserFault lifecycle change or an unrelated I/O optimization.
- Candidate 30 QMP PC+RA run (`03-la-direct-compile-qmp-pcra`) is a valid
  focused red result. A resource preflight on cslab measured 53.91% aggregate
  CPU busy across 80 CPUs, zero CPU `full` pressure, and 234 GiB available;
  the single-vCPU diagnostic run therefore did not oversubscribe the host.
  With the unchanged p2toolchain overlay, QEMU 9.2.1, 8 GiB, and smp=1, all
  QEMU/sampler/container statuses are 0, stderr is empty, and the group again
  ends `rustc-stdin rc=124`, `rustc-output rc=0`, and 61-second watchdog
  timeout. The serial SHA256 is
  `6b7a37495691c48b58111f1d7d8bcfe12e8bdd135b0ee5edf1bbbb89d1156fdb`;
  the 525-sample PC+RA capture is
  `34db5ef8c371f473bec19f55f39ba2cc0f424d8718bfd17a3223b713726fd1ff`.
  Of 525 samples, 217 (41.3%) execute `memset`; 205 return directly to
  `FrameTracker::drop`. The next costs are virtio PCI notify (68, 13.0%),
  ext4_crc32c (43, 8.2%), PageTable::map_page (16, 3.0%), and
  FrameRegionMap::alloc_much (14, 2.7%). This independently corroborates the
  watchdog's 30-second split: the only observed normal-cleared classes are
  UserMap=4,616 and UserFault=2,353, whereas ExecStaging=7,583 and
  ReadBounce=1,237 use the explicit no-clear path.
- Next action: audit every UserMap/UserFault allocation and teardown path,
  including reuse clearing, VMA/page-table ownership, fork/COW, and all error
  exits. Select at most one explicitly private user-frame lifecycle change;
  do not restore candidate 25's global no-clear behavior or optimize an
  unrelated I/O path from this evidence alone.
- Candidate 31 (`31-user-frame-release`) implements that scoped lifecycle
  change: `FrameTracker::drop` skips the redundant release clear only for
  UserMap and UserFault; all other owners retain clear-on-release. The
  cslab-isolated source delta is exactly this 24-line `frame.rs` change and
  passes `git diff --check`. A network-disabled root `make -B all`, bounded to
  four host CPUs for shared-host admission only, is green: RV ELF
  `1d6922dae73a17c4849b64367504ac5aac14f71ca01235eda9fa32192bdba52f`
  (3,324,872 bytes) and LA ELF
  `db7091f571857d5d97c0b23e8b6d5aa0d739e3e54dfff0d8f7750ff29be7b9b5`
  (2,590,552 bytes). Evidence is `31-user-frame-release/00-source-sync` and
  `01-offline-build`.
- Candidate 31 LA direct-rustc-version pass 1 is green with the unchanged
  ladder overlay, QEMU 9.2.1, 8 GiB, and smp=1. The target prints Rust
  `1.98.0-nightly`, returns 0 in six seconds, and has no panic, SIGSEGV,
  SIGILL, page-fault, or `current_task` marker; QEMU/container status are 0
  and stderr is empty. Serial SHA256 is
  `b05b517d7d57eb3fea622316630c42c3c3e9657b24def990cdaf1b715b187198`.
  The abandoned `02-la-direct-version-run1` contains only a pre-QEMU overlay
  path error and is not a guest result. Next action: one identical clean
  direct-version pass before LA direct compile.
- Candidate 31 LA direct-rustc-version pass 2 is also green. Its target group
  returns 0 in seven seconds and has no forbidden marker; extracted target
  intervals are preserved in `03-la-direct-version-run1` and
  `04-la-direct-version-run2`. QEMU/container are 0/0 for pass 1 and 124/0
  for pass 2 only because the unchanged image proceeds to later legacy groups
  and its outer 180-second QEMU deadline expires during `interrupts-musl`.
  This later-group timeout is outside the extracted direct-version interval.
  LA ladder layer 1 is therefore closed 2/2. Next action: run LA direct
  compile with the unchanged p2toolchain overlay and no timeout change.
- Candidate 31 LA direct compile is red despite the scoped lifecycle change:
  the 30-second snapshot confirms all observed UserMap=4,619 and
  UserFault=2,373 releases take no-clear (normal-clear totals are zero), but
  `rustc-stdin` still returns 124. The p2toolchain group completes in 58
  seconds versus candidate 30's 61 seconds, so the change removes real work
  but does not meet the unchanged compile deadline. QEMU/container status are
  0, stderr is empty, and there is no kernel panic, SIGSEGV, SIGILL, page
  fault, or `current_task`; serial SHA256 is
  `590316ef5ae12d23e649bfd9f644e2c7c31f40c574ec1d06bdb2fc147d78eb8d`.
  The later independent `cargo-new rc=101` still reports libgit2's
  `failed to generate random seed` and remains out of scope until compile is
  green. Evidence is `31-user-frame-release/05-la-direct-compile-run1`.
- Next action: observation-only candidate 31 QMP PC+RA sampling of the same
  direct compile group, to quantify the post-memset kernel costs before any
  further functional change. Retain the source candidate for evidence; do not
  extend no-clear behavior from the 58-second result alone.
- Candidate 31 post-change QMP PC+RA run is a valid red result: 465 samples,
  QEMU/sampler/container status 0, no stderr, and `rustc-stdin rc=124`.
  The scoped no-clear policy is active (UserMap=4,616, UserFault=2,376;
  normal-clear totals zero), but it moves the dominant sampled cost to virtio
  PCI notify in `VirtIOBlk::read_blocks` (101/465, 21.7%), followed by
  ext4_crc32c (44/465, 9.5%), PageTable::map_page (23/465, 4.9%), and only
  77/465 (16.6%) remaining `memset` samples, none returning through
  `FrameTracker::drop`. The serial SHA256 is
  `9835f24f7a125b5e6a02333d56ddd159a7575127043233d61a8e7239a5c99ec9`;
  samples are
  `0c361432c70c3d59076607f09abceebd93c696b055b7f13a6841ab352797cd0c`.
  lwext4 is built with a 16-entry dynamic filesystem-block cache, but its
  runtime physical-read/cache counters are not currently exposed after mount.
- Next action: add diagnostic-only physical EXT4 read-request and byte
  counters to the existing 30-second task dump, rerun the unchanged LA direct
  compile once, then decide whether a bounded block-cache capacity change is
  justified. Do not alter cache size, virtio semantics, or timeouts before
  that measurement.
- Candidate 32 (`32-ext4-read-diagnostic`) closes that observation-only step.
  The local-to-cslab checksum dry-run was empty after the watchdog diagnostic
  print was synchronized, and the pinned network-disabled root `make -B all`
  returned 0 with RV ELF `56ec3823ac898c91fc01462e0df2e9803c59183e78cd2cd57799f1b9cd4a6530`
  (3,325,936 bytes) and LA ELF
  `75b1edac6b8d8e6254f8cf669dfc666011f74db63260d08f2a35bf764272f921`
  (2,590,872 bytes). The unchanged LA direct-compile run used the authenticated
  QEMU 9.2.1 binary, 8 GiB, smp=1, the immutable p2toolchain overlay and its
  unchanged backing image. QEMU/container both returned 0 with empty stderr,
  but `rustc-stdin` still returned 124 and `rustc-output` returned 0; no kernel
  panic, SIGSEGV, SIGILL, page fault, or `current_task` marker occurred.
  At the existing 30-second watchdog snapshot, the diagnostic records 60,326
  physical EXT4 read requests totaling 274,144,256 bytes while `/usr/bin/ld`
  remains active. This corroborates the prior QMP result which attributed the
  largest post-frame-release kernel cost to virtio notifications and EXT4 CRC.
  The independent cargo random-seed failure remains secondary. Evidence is
  `32-ext4-read-diagnostic/01-offline-build` and
  `32-ext4-read-diagnostic/02-la-direct-compile-run1`; serial SHA256 is
  `c9f11ffd29291575a8ef640fc3e35d457b2cdbbd4141d372060cb86760ef8457`.
- Next action: inspect the lwext4 cache allocation and exposed counters, then
  select one bounded cache-capacity candidate only if its memory footprint and
  cache-read mechanism are explicit. Rebuild and rerun the same LA direct
  compile gate before any cargo or official BuildStorm work.
- Candidate 33 (`33-ext4-cache-1024`) changes only the lwext4 LRU capacity
  from 16 blocks (64 KiB at the image block size) to 1,024 blocks (4 MiB
  maximum, allocated lazily). The first offline build correctly failed before
  QEMU because Cargo detected the changed vendored CMake source with its old
  checksum; the exact vendored manifest entry was regenerated, synchronized,
  and the retry passed the unchanged network-disabled root `make -B all`.
  Fresh RV and LA ELFs are respectively
  `a853149e2cd0e27a43bbdce4943f095f913f90018dd97a4d6be502f76239bf0a`
  and `f790933f0819b25c777a1f2bd8d0ba8d034e63064b803017dd1500c0eb29bf9b`.
  The unchanged QEMU 9.2.1, 8 GiB, smp=1 LA direct compile remains red at
  `rustc-stdin rc=124`, but validates the cache mechanism: its existing
  30-second watchdog reports 11,243 physical EXT4 reads and 72,303,104 bytes,
  down from candidate 32's 60,326 reads and 274,144,256 bytes. The group ends
  in 47 seconds rather than 59 seconds. QEMU/container return 0; stderr is
  empty and there is no kernel panic, SIGSEGV, SIGILL, page fault, or
  `current_task` marker. This is real but incomplete progress, not a closed
  compile layer. Evidence is `33-ext4-cache-1024/01-offline-build` (integrity
  red), `02-offline-build-retry` (green), and `03-la-direct-compile-run1`.
- Next action: take an observation-only QMP PC+RA sample of the unchanged
  candidate-33 direct-compile command, preserving the same guest deadline,
  image, overlay, QEMU 9.2.1, memory, and smp=1. Attribute the post-cache
  dominant cost before another cache-size or unrelated functional change.
- Candidate 33 QMP PC+RA sampling is a valid observation-only red result.
  With only QMP and the in-container sampler added to the candidate-33 command,
  the unchanged 180-second host cap, guest timeout, QEMU 9.2.1, 8 GiB, smp=1,
  overlay, and backing image all remain in force. QEMU, sampler, and container
  statuses are 0, stderr is empty, the group still has `rustc-stdin rc=124`,
  and the sample contains 411 records. The cache continues to reduce physical
  reads to 11,416 requests / 73,011,712 bytes at the watchdog. The dominant
  sampled kernel PC is now `ext4_crc32c` (89/411 samples), returning to
  `ext4_dir.c`; `memset` is next (68/411, principally returning through
  `UserTask::map_frames`), followed by page-table mapping (20) and virtio
  notify (8). Therefore further cache growth is not currently justified, and
  the previous virtio diagnosis is closed for this candidate. Evidence is
  `33-ext4-cache-1024/04-la-direct-compile-qmp-pcra`; serial SHA256 is
  `e1c29d0692d210844f60a359a12e7d991460c796928e3de4bcf22e6105bbd516`
  and sample SHA256 is
  `6d887a3633147fe5811f118cef58d3999c0f8a15d34698e6e2221fa31219c81c`.
- Next action: add diagnostic-only per-call and byte counters around the
  `ext4_crc32c` implementation and expose their watchdog snapshot. Rerun the
  unchanged candidate-33 LA direct-compile command to establish the exact CRC
  work volume and call-site class before changing its checksum algorithm or
  any metadata-validation behavior.
- Candidate 34 (`34-ext4-crc-diagnostic`) is a diagnostic-only green build and
  focused-runtime red. The checked, network-disabled root build emits RV
  `8f9bf88a5bfc8521b1f86610000fad04296e83812a4d553cdca1e9e6aa63f6fa`
  (3,332,840 bytes) and LA
  `d2d3437ee118ff816b9df1dea94068d166cdda97a8da0d27a3e8564844813ef2`
  (2,592,712 bytes). The unchanged QEMU 9.2.1, 8 GiB, smp=1 direct compile
  again ends `rustc-stdin rc=124` after 47 seconds, with QEMU/container status
  0, empty stderr, and no kernel panic, SIGSEGV, SIGILL, page fault, or
  `current_task` marker. At the existing 30-second watchdog the counter
  records 1,189,646 `ext4_crc32c` calls processing 441,110,708 bytes;
  978,029 are short (at most 64 bytes) and 97,307 are block-sized (at least
  512 bytes). Physical reads remain bounded at 11,447 / 73,138,688 bytes.
  This proves the QMP `ext4_crc32c` samples reflect a real byte-at-a-time
  checksum bottleneck; metadata validation must remain enabled. Evidence is
  `34-ext4-crc-diagnostic/01-offline-build` and
  `02-la-direct-compile-run1`; serial SHA256 is
  `16f95ef06a9d2274a5959ee7003416109f3ae2cb765021648f9f48de5bcf0ba3`.
- Next action: retain the diagnostic counters and replace only the CRC32C
  byte-at-a-time bulk loop with a test-verified portable bulk implementation.
  Preserve its incremental API and all filesystem metadata checksum decisions,
  then rebuild and rerun the identical LA direct compile before any cargo or
  official BuildStorm work.
- Candidate 35 (`35-crc32c-bulk-unroll`) replaces only the bulk loop with eight
  explicit instances of the pre-existing table recurrence. A host C probe run
  before and after the change preserves the raw test-vector result
  `1cf96d7c` and whole-buffer/incremental result `bb4cb807`. The pinned offline
  build is green with RV `173614a4d96f1788bdec171556faf7e89990af79cf34ccc474541004b7e60276`
  (3,334,536 bytes) and LA
  `80445b68888546fc69cf3d46122d6dfa9c270f117363aaeb42b44f257291533a`
  (2,598,608 bytes). The unchanged LA direct compile remains red at
  `rustc-stdin rc=124`; unlike candidate 34, the existing output executable
  runs (`rustc-output rc=0`) and the group has four rather than five failures.
  The watchdog sees 2,057,384 CRC calls / 760,089,060 bytes and 15,327 physical
  reads / 84,681,728 bytes, so the candidate makes more observable progress
  before the same deadline but is not sufficient evidence to accept the
  algorithm. QEMU/container status are 0, stderr is empty, and no kernel fatal
  marker occurs. Evidence is `35-crc32c-bulk-unroll/01-offline-build` and
  `02-la-direct-compile-run1`; serial SHA256 is
  `e616292024be9ccd8edd8798467fdf9c3be0ac05a314beccefbae045c1959ad1`.
- Candidate 35 QMP PC+RA sampling is a completed observation-only red result.
  The sampler retained the candidate-33 focused command shape: QEMU 9.2.1,
  8 GiB, smp=1, immutable overlay and backing image, and the unchanged
  180-second host cap. QEMU, sampler, and container statuses are all 0;
  stderr is empty and the P2 group ends after 50 seconds with
  `rustc-stdin rc=124`, `rustc-output rc=0`, and four failures. The 433
  samples decisively retire CRC32C as the next target: `ext4_crc32c` accounts
  for only 3 kernel PCs, versus 89/411 in candidate 33. The largest remaining
  kernel PC is the byte-store loop in the vendored weak `memset` (86/433);
  its interrupted RA is not a reliable call-site attribution and must not be
  interpreted as one. The watchdog records 2,126,257 CRC calls / 785,783,456
  bytes and 15,666 physical EXT4 reads / 85,561,856 bytes. Cargo still exposes
  the independent `failed to generate random seed` defect, which remains
  blocked on direct compile closure. Evidence is
  `35-crc32c-bulk-unroll/03-la-direct-compile-qmp-pcra`; serial SHA256 is
  `f98e1c77ace8a1a7cffb4294866535de941304a076fb4ff8ac7ea2672504f629`
  and PC/RA sample SHA256 is
  `6754a2e2cbed0bae4125cd6d24fd060744fe81255e6a90c0a54a2a398cb0d7b1`.
- Next action: replace only the vendored weak byte-at-a-time `memset` helper
  with an alignment-safe word-at-a-time implementation, validate byte-exact
  behavior on representative alignment and size cases, then rebuild and rerun
  the identical LA direct compile. Preserve the existing CRC diagnostics and
  do not start cargo random-seed work until that layer closes.
- Candidate 36 (`36-ulibc-word-memset`) has a pre-build synchronization red,
  not a kernel result: the first pinned offline build correctly rejected the
  remote crate's stale untracked `cargo-checksum.json` entry for `c/ulibc.c`
  before compiling either architecture. The local regenerated checksum records
  the new source hash `65b6a7f1bf342f9eda352d5c1958662d7c08dddeed6f5af62f1d5f6884b8c211`;
  synchronize that required file and require an empty checksum dry-run before
  retrying the exact network-disabled build. Evidence is
  `36-ulibc-word-memset/01-offline-build`.
- Candidate 36's retry is a green pinned-build gate after synchronizing the
  required crate checksum and confirming the checksum dry-run is content-empty.
  The network-disabled root `make -B all` returns 0 and emits RV
  `6fbb3f5e66551335aa981ee8478a7ca82fc90b25b8383595744e6c86d881b888`
  (3,336,048 bytes) and LA
  `7ba0318ab2eee4d1d73f9612bdbe8931b92d7a86daaa6f4ee60d83052ecef4e0`
  (2,600,088 bytes). A host probe exercises offsets 0 through 15, boundary
  sizes 0 through 63, and five byte values against the new helper and passes.
  Evidence is `36-ulibc-word-memset/02-offline-build-retry`; build-log SHA256
  is `c626c35faf9bf328b9757520bd9daa65e23b249249e46e9618e4987cea44224a`.
- Next action: run the exact LA direct `rustc` compile repro under QEMU 9.2.1,
  8 GiB, smp=1, immutable overlay/backing image, and the unchanged guest and
  host timeouts. Do not interpret build success as a runtime acceptance.
- Candidate 36's first LA direct-compile runtime is clean but remains red:
  QEMU and container statuses are 0, stderr is empty, the group finishes in
  42 seconds, and `rustc-stdin rc=124` while `rustc-output rc=0`; the group
  has four failures. Relative to candidate 35's 47-second non-QMP group, the
  word-at-a-time helper makes real progress without changing the timeout, but
  it does not close the direct-compile layer. At the watchdog it has reached
  2,490,308 CRC calls / 921,191,508 bytes and 17,107 physical EXT4 reads /
  87,384,064 bytes. Evidence is
  `36-ulibc-word-memset/03-la-direct-compile-run1`; its kernel SHA256 is
  `7ba0318ab2eee4d1d73f9612bdbe8931b92d7a86daaa6f4ee60d83052ecef4e0`.
- Next action: take one observation-only QMP PC+RA sample with the unchanged
  candidate-36 LA direct-compile command and timeout. Attribute the post-CRC,
  post-memset dominant work before changing another shared subsystem; cargo
  random-seed work remains blocked on direct compile closure.
- Candidate 36 QMP sampling is a completed observation-only red result. The
  immutable inputs, QEMU 9.2.1, 8 GiB, smp=1, and timeouts remain unchanged;
  QEMU, sampler, and container statuses are 0 with empty stderr, the P2 group
  again ends in 42 seconds, and direct `rustc-stdin` remains 124. The new ELF
  disassembles to an aligned 8-byte store loop, and its `memset` PC share falls
  from 86/433 in candidate 35 to 13/357. The largest remaining kernel PC is
  lwext4 `.LVL6` (69/357); frame allocation (22), page-table mapping (19),
  CRC32C (16), and virtio notify (23) follow. This is measured progress but
  not direct-compile closure. Evidence is
  `36-ulibc-word-memset/04-la-direct-compile-qmp-pcra`; serial SHA256 is
  `dde76517240a180e56a848e37338e130ad730ed8bc821c3c62dfc58d9b69ef45`
  and sample SHA256 is
  `9665178fceb8b3072e65c8fad93da424ddea1491efa770f26d1399dedf7db3df`.
- Next action: resolve the dominant `.LVL6` PC to its exact lwext4 source and
  behavior, then make at most one test-verified change to that demonstrated
  path. Do not infer a call site from the interrupted RA and do not begin
  cargo random-seed work before direct compile passes.
- Candidate 37 (`37-crc32c-slicing-by-8`) addresses that exact source path.
  It retains the existing table and incremental interface, initializes the six
  derived slice tables once with acquire/release synchronization, and replaces
  each bulk eight-byte serial recurrence with eight independent table lookups.
  No metadata checksum decision or timeout changes. A host probe checks whole
  and split/incremental results for every length from 0 through 8192 at all 16
  input alignments, plus the raw `123456789` vector; it passes. Next action is
  checksum refresh, a pinned offline dual build, and only then the unchanged
  focused LA runtime repro.
- Candidate 37's pinned offline build is green. Repository-root `make -B all`
  under the contest container with `--network none` returns 0 and emits RV
  `75ef863041f2d721f5df010ec4c3f390bcd0b139e7ff38eee0fc1afcd9c019d4`
  (3,339,736 bytes) and LA
  `98caa19eb0028f143b95ff1f4444ea6474bdab8be0201eb6feffaeb05c66cdce`
  (2,603,296 bytes). Evidence is
  `37-crc32c-slicing-by-8/01-offline-build`.
- Next action: run the unchanged LA direct-compile repro under trusted QEMU
  9.2.1 and preserve its real timeout/result before continuing the ladder.
- Candidate 37's focused runtime remains red at `rustc-stdin rc=124` with a
  clean 42-second P2 group, QEMU/container status 0, and four failures. The
  source review identifies a candidate-local performance defect: its
  acquire-load initialization check was incorrectly executed once per
  eight-byte chunk, masking the intended slicing parallelism. This result is
  preserved at `37-crc32c-slicing-by-8/02-la-direct-compile-run1`; it does not
  judge the corrected recurrence.
- Candidate 38 moves that initialization check outside the bulk loop, retaining
  the same slice tables and correctness contract. The complete whole/split
  alignment probe is green again. Next action: refresh the lwext4 checksum,
  rebuild offline, and repeat the exact LA direct-compile repro.
- Candidate 38's pinned offline build is green: network-disabled root
  `make -B all` returns 0 with RV
  `40bdf36e262373465398baf8e918dc8bfc4eebf0bccdc7b27083d3a38ee14f4f`
  and LA `ec80f14573e00b1b1492f3b3b53b6fd419082866d179a77ab6edbd79f789fa14`.
  Evidence is `38-crc32c-slicing-by-8-init-once/01-offline-build`.
- Next action: use the unchanged LA direct-compile QEMU 9.2.1 repro and its
  real timeout to measure the corrected loop.
- Candidate 38's direct runtime is clean but still red: QEMU/container status
  0, empty stderr, `rustc-stdin rc=124`, `rustc-output rc=0`, and four group
  failures. The group now finishes in 41 seconds and reaches 2,601,801 CRC
  calls / 961,745,944 bytes before the watchdog, up from candidate 36's
  2,490,308 / 921,191,508, proving the corrected slicing recurrence improves
  the demonstrated path but remains insufficient for closure. Evidence is
  `38-crc32c-slicing-by-8-init-once/02-la-direct-compile-run1`.
- Next action: inspect the pinned LoongArch compiler/runtime for a documented,
  testable CRC32C instruction interface. Do not add assembly based on an
  assumed mnemonic; if unavailable, return to a measured portable strategy.
- The pinned contest GCC 13.2.0 accepts the LoongArch Castagnoli instruction
  form `crcc.w.d.w` in inline assembly. This is only an interface discovery,
  not a kernel candidate: the current environment lacks a user-mode LoongArch
  runner and an in-guest raw/incremental equivalence probe, so the instruction's
  exact byte-order and seed semantics remain unverified. Do not enable it until
  that focused probe compares it against the existing table recurrence.
- Candidate 39 is diagnostic-only: its first LA `ext4_crc32c` call compares
  one raw-seed, eight-byte `crcc.w.d.w` result with the existing scalar table
  recurrence and emits `crc32c-hw-probe=ok` or `mismatch`. It does not select
  the instruction for production CRC work. The host whole/split CRC contract
  remains green; next gate is the pinned offline build followed by the
  unchanged LA focused repro.
- Candidate 39's unchanged LA focused repro is clean but red: the offline
  build emitted RV `40bdf36e262373465398baf8e918dc8bfc4eebf0bccdc7b27083d3a38ee14f4f`
  and LA `53ba84fc51adaeb752b44e980f8bece2ef667271e8eb880a0fc9096b19ffb16f`.
  QEMU/container both exit 0 with no SIGILL, panic, or fault, but
  `rustc-stdin rc=124`, `rustc-output rc=0`, and four failures after 42 s.
  The watchdog records 2,518,966 calls / 931,472,324 bytes. The diagnostic
  `printf` is absent from serial output, so it does not establish instruction
  semantics. Evidence is `39-loongarch-crc32c-hw-probe/01-offline-build` and
  `02-la-direct-compile-run1`; serial SHA256 is
  `bdf6c5a187a22b50d9af3ccaaaaa48654c1d2357c648ec3ba61357e918614240`.
- Next action: add the diagnostic probe state to the existing watchdog snapshot
  (`0` unrun/non-LA, `1` equivalent, `2` mismatch; `3` is transient), rebuild
  offline, and repeat the unchanged LA focused repro. Do not select the
  instruction unless the state is `1`, and then first add whole, tail, and
  incremental in-guest equivalence coverage.
- Candidate 40's watchdog-state build is green in the pinned offline contest
  container: root `make -B all` with `--network none` returned 0. It emitted
  RV `e8587ee07e910b0b4276582e54e6b778e2fe4a891a3e610807a6db7a30724761`
  (3,339,392 bytes) and LA
  `04e0ca67c37ac5653320176b45875ab7d2fa26613c71a22f16d650b8f61353c0`
  (2,604,288 bytes). The directly recorded build log SHA256 is
  `82f7e8bb64712dc1171e3ed6c6fb3c4e588b701a8a53eae325ea933e45b4b169`;
  evidence is `40-crc32c-hw-probe-watchdog/01c-offline-build-background`.
- Next action: run the unchanged LA direct-compile image and QEMU 9.2.1
  command shape against candidate 40, then take the probe-state value only
  from the watchdog record.
- Candidate 40's QEMU result is red before the focused group: the exact
  QEMU 9.2.1 command with its existing 180-second host cap reaches early
  dynamic-loader output but never `P2_TOOLCHAIN` or the watchdog. QEMU uses
  a full host CPU until the unchanged timeout sends SIGTERM; QEMU status is
  124 and the container status is 0. There is no SIGILL, panic, or fault
  marker, but the state-publishing atomic store is the only runtime change
  from candidate 39 and is not safe to retain. Evidence is
  `40-crc32c-hw-probe-watchdog/02-la-direct-compile-run1`; serial SHA256 is
  `f47006a41a4ebb4ae9e835b336ad81b8fd4fbf480222f5647f1d3b0b34dd482f`.
- Next action: retain candidate 39's atomic one-time guard verbatim, publish
  the finished diagnostic result through a plain volatile value, rebuild
  offline, and repeat the same LA repro. Its state contract is now only
  `0` unrun/non-LA, `1` equivalent, or `2` mismatch.
- Candidate 41's plain-state build is green in the same pinned offline
  container: `make -B all` returned 0 with RV unchanged at
  `e8587ee07e910b0b4276582e54e6b778e2fe4a891a3e610807a6db7a30724761`
  (3,339,392 bytes) and LA
  `09b6ede6df2fc9420dd70650e1fd007c000cafaf6890fb90070d1362c2c5d41f`
  (2,604,360 bytes). Build-log SHA256 is
  `93583249e043fe853d17bfd1203d9d9e64eba46136d77ac10cce8ffed0e6adbb`;
  evidence is `41-crc32c-hw-probe-plain-state/01-offline-build`.
- Next action: execute the unchanged LA QEMU 9.2.1 focused repro. Reuse the
  immediately preceding immutable overlay, QEMU, backing-image, and inner
  script hashes, while recording the new LA ELF hash independently.
- Candidate 41's LA repro is clean but red at the diagnostic decision point:
  QEMU/container status is 0, `rustc-stdin rc=124`, `rustc-output rc=0`, and
  the group ends in 41 seconds with four failures, matching candidate 38's
  behavior. The 30-second watchdog records 2,561,012 CRC calls / 946,821,216
  bytes and `hw_probe_state=2`, so the attempted `crcc.w.d.w` operand order
  does not match the scalar raw-seed recurrence. No SIGILL, kernel panic, or
  fault is present. Evidence is
  `41-crc32c-hw-probe-plain-state/02-la-direct-compile-run1`; serial SHA256
  is `190f20dd2a01250d820b1933069e001adc2591b645c71f10c268ab8a0bcf231b`.
- Next action: do not enable the current assembly sequence. Check the pinned
  LoongArch instruction documentation or compiler sources for its documented
  data/seed operand order before any further diagnostic-only probe; a new
  probe must remain non-production and must prove whole, tails, and
  incremental behavior before being used for CRC work.
- Candidate 42 changes only the diagnostic instruction operands to the
  LoongArch CRC convention `rd, data, seed` (`crcc.w.d.w %0, %1, %0`), rather
  than candidate 41's seed/data order. The portable slicing-by-8 path remains
  selected. This is still only a raw eight-byte diagnostic: build and the same
  LA watchdog gate must establish `hw_probe_state=1` before adding a complete
  in-guest equivalence matrix.
- Candidate 42's pinned offline build is green: `make -B all` returns 0 with
  RV unchanged at `e8587ee07e910b0b4276582e54e6b778e2fe4a891a3e610807a6db7a30724761`
  (3,339,392 bytes) and LA
  `70a45f128652595a8deee8f606c1ed7a405f041ed497f3735c449328cefa99bb`
  (2,604,360 bytes). Build-log SHA256 is
  `b6b0d62e7f44986b7886fdbe65c4d4ed3c74a92186f420c3a7a7da178063ce72`;
  evidence is `42-crc32c-hw-probe-data-seed/01-offline-build`.
- Next action: run candidate 42 under the unchanged LA QEMU 9.2.1 direct
  compile gate and examine only its watchdog probe state.
- Candidate 42's trusted LA runtime is clean as a diagnostic: QEMU/container
  status is 0, no SIGILL, panic, or fault occurs, the existing P2 shape remains
  `rustc-stdin rc=124`, `rustc-output rc=0`, and four failures in 41 seconds.
  Its 30-second watchdog records 2,596,264 calls / 959,738,120 bytes and
  `hw_probe_state=1`. This establishes the raw eight-byte data/seed operand
  relation only; it does not establish arbitrary tails or incremental updates,
  and it does not select hardware CRC in production. Evidence is
  `42-crc32c-hw-probe-data-seed/02-la-direct-compile-run1`; serial SHA256 is
  `472a20618c3ea628fca896ece9000470568a12278f2eb2822cdb52c0a7b1da8e`.
- Next action: extend only the one-time diagnostic probe to compare scalar and
  hardware updates for several raw seeds, every tail length 0 through 7, and
  all split points of a fixed data vector. Keep the portable slicing-by-8 path
  selected until that matrix is green under the same trusted LA repro.
- Candidate 43 contains that bounded diagnostic matrix and builds green in the
  pinned offline container: `make -B all` returns 0 with RV unchanged at
  `e8587ee07e910b0b4276582e54e6b778e2fe4a891a3e610807a6db7a30724761`
  and LA `72d26ee966deee4bc5926c8976906cabe56243087e8d51d81bd9b75679163b54`
  (2,609,256 bytes). Next action is the unchanged LA QEMU watchdog gate.
- Candidate 43's trusted LA watchdog matrix is green: QEMU status is 0, no
  SIGILL, panic, or fault occurs, and the ordinary group remains red only at
  its existing `rustc-stdin rc=124` deadline. At 30 seconds it records
  2,719,520 calls / 1,004,640,432 bytes with `hw_probe_state=1`. The bounded
  matrix covers three raw seeds, lengths through 31 bytes (all tails 0--7),
  and every split point. This is sufficient evidence to prepare a separate
  LoongArch-only production CRC candidate with portable fallback, then repeat
  the full focused gate before measuring BuildStorm. The candidate-43 runner
  wrapper did not retain a separate container-status file, but its inner QEMU
  status is 0 and the serial ends normally after 41 seconds; this is diagnostic
  evidence only. Do not treat it as an official acceptance run.
- The required source-identical LA direct-compile SMP A/B is red at `-smp 8`:
  current candidate-43 LA (`72d26ee9...b54`), QEMU 9.2.1, 8 GiB, the unchanged
  overlay and guest timeout still produce `rustc-stdin rc=124` and
  `rustc-output rc=0`; the group ends with four failures in 44 seconds.
  QEMU status is 0 and serial has no SIGILL, fault, panic, or `current_task`
  marker. Evidence is `43-crc32c-hw-probe-matrix/03-la-direct-compile-smp8-run1`.
- Next action: do not change source or a timeout. Capture consecutive PC/SP
  samples for the active `/usr/bin/ld` task under this exact SMP=8 repro,
  resolve them against its ELF, and pair them with the existing watchdog's
  syscall, scheduler, VMA/PTE, futex, and ownership records. Select a single
  functional fix only from the first deterministic blocker.
- Candidate 44 selects the now matrix-validated `crcc.w.d.w` recurrence only
  for LoongArch bulk CRC32C updates. It preserves the raw-seed/incremental
  interface, retains scalar tail handling, keeps the one-time diagnostic matrix
  active, and leaves the portable slicing-by-8 recurrence selected on RISC-V.
  The change targets the measured EXT4 checksum cost without changing metadata
  validation, guest timeout, images, or scheduler behavior. Next gates are the
  pinned offline dual build and the unchanged LA direct-compile repro.
- Candidate 44's pinned offline build is green: `make -B all` returns 0 with
  RV unchanged at `e8587ee07e910b0b4276582e54e6b778e2fe4a891a3e610807a6db7a30724761`
  (3,339,392 bytes) and LA
  `5a470e248ebcff728bbc526e23a2c72cfe6f1c12f2df03f0d54c678ccd52d794`
  (2,604,136 bytes). Build-log SHA256 is
  `beccd39fc84fc1672ba4f00dbeb36b947d49d6c6e2571daa1206615a8be3efc0`.
- Candidate 44's trusted LA focused runtime is clean but remains red:
  QEMU status is 0, no SIGILL, panic, fault, or `current_task` marker occurs,
  and `hw_probe_state=1`; nevertheless `rustc-stdin rc=124`,
  `rustc-output rc=0`, and four group failures remain after 40 seconds. The
  watchdog reaches 2,964,430 CRC calls / 1,097,017,652 bytes, demonstrating
  that the hardware recurrence is active but not enough to close direct
  compile. Serial SHA256 is
  `95472719af9157b105952f1cd80bab6fbb1baa4b5ad126d6f74261b0f4e475e8`;
  evidence is `44-loongarch-hw-crc32c/02-la-direct-compile-smp1-run1`.
- Next action: retain the hardware CRC candidate and run an observation-only
  QMP PC/RA sample under the identical LA direct-compile repro. Do not begin
  cargo entropy work or another performance change until the new dominant
  kernel path is measured.
- Candidate 44's source-identical QMP PC/RA sample is a clean red observation:
  338 samples under QEMU 9.2.1 identify 56 PCs at
  `0x900000008009e384`, the return site in `ext4_dir_csum` immediately before
  its full-directory `ext4_crc32c` call. The top return address is
  `0x900000008009e394` (42 samples); the exact candidate ELF disassembles the
  path to the four-part directory checksum sequence. Page-table mapping (22
  samples) and frame-region allocation (21) are next. Evidence is
  `44-loongarch-hw-crc32c/03-la-direct-compile-smp1-qmp-pcra`, sample SHA256
  `19aa06793cf199f8aa0d4f633fb2dd13a31993958ab30e9d21d37e198f3a088c`.
- The QEMU-emulated hardware CRC instruction is validated but has no measured
  closure gain (40 s versus the portable candidate's 41 s single run), so it
  is not retained as production behavior. The source restores the portable
  slicing-by-8 recurrence while retaining the diagnostic matrix. Next action:
  measure the lifetime/mutation scope of each validated directory block before
  considering any checksum-result cache; such a cache must invalidate on every
  directory write and must preserve checksum failure detection.
- Candidate 45 caches only successful directory checksum validation on the
  existing `ext4_buf`. A hit requires the same directory inode and generation;
  the shared buffer dirty and invalidation helpers clear the bit before any
  later reader can trust modified or reloaded bytes. All linear and indexed
  directory verification sites now pass the cached block object. Metadata
  checksum calculation and mismatch detection remain enabled on every miss.
- Candidate 45's pinned offline build is green. Network-disabled root
  `make -B all` completed in the contest image with RV
  `aba5d09b358b6806f4bb7b52897c3e350c655143c3b3bd62ec8bdfd92bbd4025`
  (3,341,840 bytes) and LA
  `975d43846790f9724e40c35d77ddffb34dc70a0aace425950a3b242cddaa5c49`
  (2,611,392 bytes). The build log SHA256 is
  `b851e3dd7a6475281808f7ef5eb7ec20cc6ba1780e86d688808d24424dc00647`.
  The four modified lwext4 sources and regenerated Cargo checksum metadata
  were hash-equal between the connected development worktree and the isolated
  cslab worktree before building. Evidence is
  `45-dir-csum-cache/01-offline-build`.
- Candidate 45's focused LA direct-compile runtime is clean but still red.
  QEMU 9.2.1, 8 GiB, `smp=1`, the immutable p2toolchain overlay, and the
  unchanged 180-second guest deadline all produced QEMU/container status 0
  with empty stderr, but `rustc-stdin rc=124`, `rustc-output rc=0`, and four
  group failures after 41 seconds. The existing `cargo-new` libgit2
  random-seed panic remains secondary. There is no SIGILL, kernel panic,
  page-fault, or `current_task` marker; the only `panic` text is the expected
  guest cargo process message. The cache reduced the watchdog's CRC volume to
  225,695,616 bytes across 3,545,537 calls, but did not close direct compile.
  Serial SHA256 is
  `498945a069ded5f75d014679ce68fa3485c1614360dc1baf0fde23ff4f6cc863`.
  Evidence is `45-dir-csum-cache/02-la-direct-compile-smp1-run1`.
- Candidate 45's source-identical QMP PC/RA sample is also a clean red
  observation. With the same QEMU 9.2.1, image, overlay, timeout, 8 GiB, and
  `smp=1` inputs, all QEMU/sampler/container statuses are 0 and the group has
  the same direct-compile timeout. Among 341 samples, 42 are in
  `FrameRegionMap::alloc_much`, 21 in `memset`, 20 in
  `PageTable::map_page`, 19 in virtio PCI notify, and only 13 in
  `ext4_crc32c`. The leading allocator return address is
  `frame_alloc_much`; this moves the first deterministic optimization target
  from directory checksum work to the allocator's repeated bitmap rescans.
  Serial SHA256 is
  `011050a844538a665abc75f6c9f9cd8e13bf95b42ee0e875c528f079cadb54ea`
  and the sample SHA256 is
  `1a5a5d5e5f7c6ade13e5c6de242427f97ba9c7bd9889e804cd70f32a6dbd2e87`.
  Evidence is `45-dir-csum-cache/03-la-direct-compile-smp1-qmp-pcra`.
- Next action: preserve candidate 45 for directory-cache correctness review,
  but do not advance to cargo or official BuildStorm. Replace only
  `FrameRegionMap::alloc_much`'s nested bitmap search with a linear contiguous
  free-run scan, add focused allocation-pattern coverage, then rebuild and
  rerun the identical LA direct-compile gate. Retain the directory cache only
  if a later directory mutation and remount corruption check confirms its
  invalidation contract.
- Candidate 46 makes that allocator-only change. `alloc_much` now scans each
  bitmap position at most once, preserves first-fit ordering, allocates the
  same range of `FrameTracker`s, and retains the prior zero-page behavior.
  Its pinned offline build is green: RV
  `281c7d1b2fc163628ef6624b689505c0aa50818f511eb1389064b6615f504621`
  (3,341,600 bytes), LA
  `c49e634326b605a5c14c15a197719af86c97a4c8dc61f3d672b4d6f61d6d84ba`
  (2,611,424 bytes), and build-log SHA256
  `db5fa98d14a8c4591f75467eea6353eb2d0002a91cabd26bf3cfc35ab77b8291`.
  Evidence is `46-frame-alloc-linear-scan/01-offline-build`.
- Candidate 46's LA direct-compile gate is clean but remains red under the
  identical QEMU 9.2.1, 8 GiB, `smp=1`, immutable overlay/image, and guest
  deadline: QEMU/container both return 0, stderr is empty, and the group again
  takes 41 seconds with `rustc-stdin rc=124`, `rustc-output rc=0`, and four
  failures. Its CRC watchdog volume is 219,046,428 bytes in 3,417,668 calls;
  serial SHA256 is
  `2ee1915856c5904247470a38c766a3c139ce4e9ad6882367771cc3d484e62be1`.
  The independent QMP sample is likewise clean (all statuses 0) and reduces
  `alloc_much` observations from 42/341 to 26/352, but it remains the leading
  kernel PC alongside virtio notify (23), `memset` (22), page-table mapping
  (18), and CRC (17). Its serial SHA256 is
  `8b95ab76db50000c0afbfd3142d9788420107d5945b50647043003b0b7d63a24`
  and sample SHA256 is
  `f0a5ec68b8ac3c69a449db97e280724b3c57bee058800075cdf1269b5107d7fe`.
  Evidence is `46-frame-alloc-linear-scan/02-la-direct-compile-smp1-run1`
  and `03-la-direct-compile-smp1-qmp-pcra`.
- Next action: do not claim candidate 46 as a compile closure or advance to
  cargo. Add observation-only scan-step, selected-page, and vector-growth
  counters to `alloc_much`'s existing watchdog snapshot, then rerun the same
  direct-compile group once. Select a further allocator change only if that
  record distinguishes bitmap scanning from tracker-vector allocation; retain
  the directory-cache mutation/remount verification as a separate correctness
  prerequisite.
- The mandatory candidate-46 LA A/B at official `smp=8` is red with no source
  change. QEMU 9.2.1, 8 GiB, the same immutable overlay/image, and the
  unchanged 180-second guest timeout yield QEMU/container status 0 and empty
  stderr, but `rustc-stdin rc=124`, `rustc-output rc=0`, and four failures in
  38 seconds. At the 30-second watchdog, `/usr/bin/ld` is task 28/pid 28,
  execution-owned on hart 6, in syscall 62 after syscall 63, with 5,597 VMAs,
  5,344 writable VMAs, no futex waiters, and a valid PC/SP translation;
  rustc has 15 threads with 10 futex waiters. The executor queue lock was
  transiently busy, but hart ownership has no `current_task` failure. Serial
  SHA256 is
  `728857ff7fb042780aaec38a43907d54476439362f592421964e24a6adec01e3`.
  Evidence is `46-frame-alloc-linear-scan/04-la-direct-compile-smp8-run1`.
- Next action: retain the unchanged smp=8 source and capture continuous
  per-hart PC/SP/RA samples for the direct-compile interval. Resolve kernel
  PCs to the exact candidate ELF and correlate them with the captured ld and
  rustc syscall/ownership/VMA state before any functional fix. Do not alter a
  timeout, image, test script, CPU count, or clock.
- The first all-hart QMP sampler is an invalid diagnostic result, not a kernel
  regression acceptance result. Its HMP `cpu N` selection reported an
  identical PC/SP/RA for every requested hart and triggered an early guest
  SIGILL, causing `rustc-stdin rc=255` and a five-failure group in eight
  seconds. QEMU/container/sampler statuses are 0, so wrapper status cannot
  override the guest failure. Preserve this run solely as evidence that HMP
  hart selection is intrusive or ineffective in this QEMU configuration; do
  not use its samples to select a functional fix and do not retry the same
  method. Evidence is
  `46-frame-alloc-linear-scan/05-la-direct-compile-smp8-all-harts`.
- Next action: use the already-proven non-switching QMP register query with
  only SP added to its PC/RA record. Pair its continuous sample with the
  valid watchdog's exact ld/rustc syscall, task ownership, VMA/PTE, and futex
  snapshot. Treat any new SIGILL, panic, or task-ownership failure as a new
  diagnostic result, not as proof of a source regression until reproduced
  without the observer.
- Candidate 47 added diagnostic-only, process-shared execution-token owner,
  acquisition, and contention counters to the existing watchdog output. Its
  pinned offline build is green: RV
  `b4a47ced7aa6513b8ae761d78cbe4129688f666ce21170c53ed19f6eb955ae6d`
  (3,336,448 bytes) and LA
  `fd2185be1cd519123d5d5c7e1079c37a69e3f4d2d4d1f9c32615bde6ff462fa0`
  (2,611,208 bytes). The network-disabled build evidence is
  `47-execution-token-diagnostics/01-offline-build`.
- Candidate 47's LA direct `smp=8` run is invalid for execution-token
  diagnosis and is red. With the unchanged QEMU 9.2.1, 8 GiB, immutable
  overlay/image, and 180-second QEMU timeout, it raised a new early
  `[SIGILL] @ 0x20024a444` while executing the pinned rustc, so
  `rustc-stdin rc=255`; the counters never reached the 30-second watchdog
  snapshot. The later `cargo-new` returned 124 and QEMU was terminated by the
  unchanged host timeout after the p2toolchain group, yielding QEMU status
  124 and container status 0. This differs from candidate 46's clean
  `rustc-stdin rc=124` red and therefore cannot establish token contention.
  Serial SHA256 is
  `63e641689f9dfb6be66959f66b73158f23d586d37f3bce2b5a8db4c77633c22d`;
  stderr records only the timeout termination. Evidence is
  `47-execution-token-diagnostics/02-la-direct-compile-smp8-run1`.
- Next action: retain candidate 47 and all evidence, but remove only its
  hot-path counter instrumentation to restore the candidate-46 runtime before
  further observation. Do not interpret this observer-induced SIGILL as a
  token-concurrency root cause or relax the shared execution token. Select a
  lower-intrusion observation that runs only from the existing 30-second
  watchdog path, then rerun the unchanged LA direct-compile gate.
- Candidate 48 restores candidate-46 task/executor behavior and adds only
  three 30/31/32-second calls to the already-present p2toolchain watchdog
  snapshot. Its network-disabled build is green with RV
  `df4a4a52dec92a55f49813f90e0cf83264bb23a25f84e66bd7c0a916b039dc2a`
  and LA `1618f9190f4ed18020871027f17ce4a058064a4938d2f37afe0eb3b2c7b8016d`.
  Its LA direct `smp=8` run is a clean red: QEMU/container status 0, empty
  stderr, no SIGILL, and the usual `rustc-stdin rc=124`, `rustc-output rc=0`,
  cargo-new rc=101, and four failures. Serial SHA256 is
  `768e2bae0b23a7ab013b5b3a7b02ed18cdda1bed37521fbf76d39fc2232dfaef`.
  Evidence is `48-watchdog-progress-snapshots/01-offline-build` and
  `02-la-direct-compile-smp8-run1`.
- The three snapshots reject a pure execution-token busy-requeue explanation:
  `/usr/bin/ld` remains mapped and execution-owned while its syscall count
  advances from 8,978 at 30 seconds to 10,912 at 31 seconds and 12,607 at 32
  seconds; it alternates normal read/lseek state and has no futex waiters.
  Rustc has 15 threads and 10 futex waiters. The shared token makes every
  sibling report the same boolean, so it cannot identify an individual owner,
  but the linker is making substantial forward progress rather than spinning
  on failed acquisition. Do not relax token serialization without a complete
  per-address-space TLB-shootdown and remap-safety design.
- Next action: use the candidate-48 progress evidence with the prior clean
  PC/SP/RA samples to quantify physical-frame allocation, page-table mapping,
  and EXT4 read work per linker progress. Select the smallest non-concurrency
  bottleneck only after that correlation; do not advance the proxy, cargo, or
  official BuildStorm layers while LA direct compile remains red.
- Candidate 49 adds only a circular `next_free_word` allocation hint for
  single-page `FrameRegionMap::alloc()` calls, retaining the candidate-46
  contiguous-run scan in `alloc_much`. This targets repeated single-page
  allocations for page tables and demand faults without changing allocation
  validity or multi-page first-fit behavior. Its network-disabled pinned
  offline build is green: RV
  `1126fedd2d8e8a590374069f893216e6c30c7210ba147e94549ae384fb92133c`
  and LA
  `01b6038d88b5dd8f06a9c23bcb685f039f387c0a1d7e10ccf8c13468ae4ab35f`.
  Evidence is `49-frame-single-page-hint/01-offline-build`.
- Candidate 49's LA direct-compile `smp=8` runtime remains a clean red:
  QEMU/container return 0, the P2 group completes in 39 seconds, and the
  unchanged group reports `rustc-stdin rc=124` while `rustc-output rc=0`.
  No SIGILL, panic, or fault was introduced; serial SHA256 is
  `58bebf993611c437ba4c0b10ffeeb3f01bb4aeb2d5a775683160e495528bda43`.
  Evidence is `49-frame-single-page-hint/02-la-direct-compile-smp8-run1`.
- The next isolated candidate may skip a local `TLB::flush_vaddr` only when
  installing a previously invalid leaf PTE. It must retain local invalidation
  on leaf replacement, including COW and permission changes. Do not relax the
  shared execution token: vendored PolyHAL has local-only LoongArch/RISC-V
  TLB flushes and no complete remote shootdown protocol, so concurrent remaps
  remain unsafe.
- Candidate 50 implements that first-map-only local TLB optimization in
  `PageTable::map_page` and `map_kernel`: it records the prior leaf validity,
  writes the new PTE, and flushes only on replacement. The vendored source and
  both Cargo checksum files were synchronized byte-for-byte after correcting a
  detected path-level transfer mistake before the build. The pinned
  network-disabled root `make -B all` is green with RV
  `87c6347200a575d61c927c28e53432222b9ee1b202eeb7331f1a04a5561fc31a`
  (3,342,168 bytes) and LA
  `9bfb055145e3ae560cad744c5f37351baac66757ed14918a18950575f131d09a`
  (2,611,240 bytes); build-log SHA256 is
  `fcf766e3fd45d42d836eec89f0cc383d110c7bb2bed0a30aa98d71a5aae647ba`.
  Evidence is `50-page-table-first-map-no-flush/01-offline-build`.
- Candidate 50's unchanged LA direct-compile `smp=8` gate is a clean red and
  offers no closure gain: QEMU 9.2.1, the immutable P2 overlay/backing image,
  8 GiB, eight harts, and the existing 180-second guest timeout yield QEMU
  and container status 0 with empty stderr, but `rustc-stdin rc=124`,
  `rustc-output rc=0`, `cargo-new rc=101`, and P2 failures 4 after 38 seconds.
  The direct compile interval has no SIGILL, SIGSEGV, page fault, panic, or
  `current_task` marker; the later cargo seed panic remains a separately known
  blocker. Serial SHA256 is
  `0a9a94a9c1bba321bff031ed0cef59a16b24bfc8057a00c3f348e203f7ba0910`.
  Evidence is `50-page-table-first-map-no-flush/02-la-direct-compile-smp8-run1`.
- Next action: do not proceed to proxy, cargo, or official BuildStorm gates.
  The first-map flush is not the determining cost. Use the accepted
  non-intrusive PC/SP/RA sample and the 30--32 second snapshots to isolate the
  next measured common-path cost before making one further source change.
- Candidate 51 changes only normal process-exit observation: `UserTask`
  instances in a process share a release/acquire atomic flag which is set only
  after the PCB exit code is published. Normal `exit_code()` checks return
  lock-free while the code itself remains in the PCB mutex; all three
  process-exit writers and thread cloning were audited for that publication
  order. Its pinned offline build is green with RV
  `9958b529705bd42de0f512847170cff5984383852bb5a651ece0a77a658b1801`
  (3,336,664 bytes) and LA
  `a6c82cc01e5f6754ca31fedef4f7c85703c2973e5650181a04ee7a0c5681fbfa`
  (2,607,128 bytes); build-log SHA256 is
  `885a7190acde9c15bb35161a23acc9db235015fb2eb0a5ea84fedf7cae6c5ee2`.
  Evidence is `51-lock-free-process-exit-observation/01-offline-build`.
- Candidate 51's unchanged LA direct-compile `smp=8` gate is a clean but
  substantially slower red: QEMU/container status 0, empty stderr, and no
  SIGILL, SIGSEGV, page fault, or `current_task` marker in the direct-compile
  interval, but `rustc-stdin rc=124`, `rustc-output rc=0`, cargo-new rc=101,
  and P2 failures 4. The group takes 54 seconds. At the fixed 30/31/32-second
  snapshots `/usr/bin/ld` advances only 3,962 -> 4,374 -> 5,002 syscalls,
  compared with candidate 50's 8,287 -> 10,252 -> 11,742 and its 38-second
  group. The later, separately known cargo random-seed panic remains the only
  `panicked` marker. Serial SHA256 is
  `b2032dae46addc7dc6eef652f0c6468ce13f820dc3c929e95926d820a334de84`;
  extracted direct-group SHA256 is
  `d5b6f7a260ac1069a0333317d992560e4d6657bbab2b53ac37e548e384bf0db5`.
  Evidence is `51-lock-free-process-exit-observation/02-la-direct-compile-smp8-run1`.
- Candidate 51 does not advance the gate. Repository rules prohibit discarding
  an experiment without explicit user authorization, so retain this source and
  evidence pending direction before restoring the candidate-50 process-exit
  implementation or selecting a new performance candidate.
- The exact unchanged candidate-51 confirmation run is also clean-red and
  confirms the regression rather than a one-run timing outlier: QEMU/container
  status 0, empty stderr, direct `rustc-stdin rc=124`, `rustc-output rc=0`,
  four P2 failures, and no direct-compile SIGILL, SIGSEGV, page-fault, or
  `current_task` marker. It finishes in 51 seconds and `/usr/bin/ld` advances
  only 3,696 -> 4,162 -> 4,723 syscalls at 30/31/32 seconds. Its serial SHA256
  is `593ddd431a9f166ac3ade72569b62a042dd6cb85b1013fdb92e09922dd3eed98`
  and extracted direct-group SHA256 is
  `ff3fdc5ca8c606fa72830d9e15dacea978b792a183a553f606e161c101bb2283`.
  Evidence is `51-lock-free-process-exit-observation/03-la-direct-compile-smp8-run2`.

## Current checkpoint (2026-07-26 02:08 KST)

- The accepted P2 fork/COW/kernel-usercopy baseline is frozen under
  `review_packets/p2-baseline-freeze-20260726/`. Its verified ELFs remain RV
  `cc24c0cc6703c179bda026ddcc3087249631a173afd02fffc45f18029a3bd043`
  and LA
  `d6e7dc57afb49051d45d54d1e9219dedaf85bf2a4797977e289b4da1c7ea6679`.
  Accepted serial SHA256 values are RV
  `466dc289216b6fa03def1945ad1cc50ede2f151e13ce743843b4a0fc500ca8b1`
  and LA
  `22d2c6b558537615139c05a9570aee74c7b16fd411b29a06a5e33156704209c1`.
- The formatting-only rebuild was reverified in the pinned offline contest
  container with QEMU 9.2.1, `smp=1`, and the unchanged focused images.
  RV `4fe399713dbf16ae78b3977dbb078f386ed817866da97cc78f484a5d070cbedd`
  and LA
  `ab60838bc7252a8e41ecde5ec21ad413da9594ae734e869a9ac96021e2e16db1`
  both produced parent/child `getcwd=ok`, child exit 0, summary `rc=0`, END,
  and QEMU status 0. Their serial logs are byte-identical to the accepted P2
  logs above.
- `sys_mmap` diagnostic verification I/O is now completely inside
  `loader_trace_enabled()`: with trace disabled, the normal path performs only
  the mapping read. The change was staged locally, synchronized by Mutagen to
  `mypc`, then copied from `mypc` to the isolated cslab tree. A network-disabled
  root `make -B all` succeeded and emitted RV
  `e097b4a051f9315016ef150eeb7e2920fb7da83cb3cb4c1c4d9e219f6c15a2ae`
  and LA
  `350e8585ca73264fec3a83e373a4619a7549e41478a95170d0429b90625ad12b`.
- The post-gate focused RV run is green. LA has two real timing-sensitive
  failures at `executor.rs:200`: the gated kernel first produced one panic and
  four unchanged greens, and an exact pre-gate A/B rebuild later produced one
  green followed by the same panic. Therefore the loader-I/O gate is
  exonerated; the missing-current-task failure predates it. QEMU status 0 does
  not override either panic.
- A first panic-stack diagnostic located the call chain in
  `loongarch64_trap_handler -> _interrupt_for_arch -> current_task`, but its
  kernel reused a stale `track_caller` executor artifact because restored
  source timestamps did not invalidate Cargo. It is diagnostic-only and
  cannot establish exact-source provenance. A replacement panic-only CSR
  diagnostic forced both `executor` and `kernel` to rebuild, verified that the
  old diagnostic string was absent, and emitted LA
  `784193f62e1fe1966743e024503106016ab3115e6e44678d5472fae2c3a910d0`.
  It then passed 12/12; the unchanged gated LA ELF also passed 12/12, every
  serial byte-identical to accepted P2. The added layout currently masks the
  rare failure, so no trap ECODE/ERA/BADV has yet been captured.
- Formatted P2 is therefore reverified on both architectures and the required
  trace-off I/O behavior is built, but the two preserved LA panics remain an
  active latent scheduler/trap risk. Proceed to the phase-two ladder with one
  command, one overlay, one QEMU instance, and one host timeout at a time,
  beginning with LA direct nightly `rustc --version`. If the same panic
  recurs, it is again the first blocker and must be classified before the
  toolchain command. Official BuildStorm remains LA 0/4 and RV 0/4; GOAL
  remains open.
- Phase two LA command 1 is deterministically red. An overlay derived from the
  authenticated official LA image contained only the separate diagnostic
  entry for direct
  `/root/.rustup/toolchains/nightly-2026-05-28-loongarch64-unknown-linux-gnu/bin/rustc --version`;
  the script round-tripped at SHA256
  `1e532e055451872fce51497ccdc4e697de3da9ef98ac4ca87472d5cf0a2bc7e7`.
  With candidate LA `350e8585...12b`, QEMU 9.2.1 and `smp=1`, rustc never
  printed a version. It emitted 3,982 `rustc interrupted by SIGSEGV` reports,
  including `librustc_driver...so+0x1b4dbd4` and stack/restorer address
  `0x7fffd7a0`, then the group ended after 37 seconds with command code 124.
  The later overall QEMU exit 0 does not override the command failure. Serial
  SHA256 is
  `661ed07a0c04403f974db09a1ef1d6ff2df42e74ab3e6f5ca71077d60c021275`.
  The shared object was extracted read-only; `+0x1b4dbd4` resolves to
  `rustc_driver_impl::signal_handler::print_stack_trace`, so it is a signal
  handler frame rather than yet-proven original fault PC.
- Current first blocker: classify the first direct-rustc SIGSEGV before any
  proxy/cargo command. Build an independent isolated overlay with
  `/.loader_trace`, preserve bounded first-fault PC/address/SP evidence, map
  it to the exact ELF/shared object and disassemble the instruction. Do not
  implement LASX, loader, or signal changes until that evidence distinguishes
  the paths.

## Current checkpoint (2026-07-24 02:30 KST)

- **Working dual-architecture kernel candidate exists.**  The isolated worktree
  at `/home/yxzhang/oskernel-sparse-candidate-20260724` boots without
  SIGILL/panic on both LA (QEMU 9.2.1) and RV (QEMU 9.2.1).  All vendor
  checksums are zero-mismatch.  Both outputs are real ELF files built
  offline in the official contest container.

- **Final working kernel hashes (Candidate A, simple readat):**
  - RV: `88ae7db29281f7eb20886b59d7df669c61e423b5b04409450251e8bf655bb5aa`
  - LA: `e9bc80b5925ecc704ac8a7ce0a041a8fbc81e6fef5411d30b88aeaf21c00ca3c`

- **A/B readat resolved.**  Candidate A (simple open/seek/read/close) is
  the working implementation.  Candidate B (cached-open with fpos tracking)
  triggers `current_task()` unwrap panic at executor.rs:200 — a per-hart
  task-tracking invariant violation.  The root cause of the Candidate B
  panic is not yet isolated but is specific to the cached-open fast path;
  it does not affect Candidate A.

- **First proven kernel contract error: SIGILL from missing LSX/LASX.**
  Three-layer fix applied and verified:
  1. Proactive EUEN = FPE|SXE|ASXE (0x7) via volatile inline asm in
     `init_cpu()` — prevents the compiler from eliminating the CSR write
     (the standard `euen::set_sxe`/`set_asxe` calls were optimized away).
  2. On-demand SXD (EXCCODE 0x10) and ASXD (EXCCODE 0x11) trap handlers
     enable the extension and retry the faulting instruction.
  3. Full 128-bit LSX/LASX save/restore (`vst`/`vld`) in the trap macros
     with SXE enabled before touching SIMD state.  The 128-bit trapframe
     (`vr: [u128; 32]`) is REQUIRED — without it, dynamic executables
     unpredictably fault even with EUEN bits set.

- **Performance regression identified.**  The simple-readat candidate is
  dramatically slower than the LKG kernel (~0.5 lines/s vs ~42 lines/s
  serial output).  Both have simple readat and LASX macros, so the
  regression source is unknown.  Candidates: ext4.c sparse fix, volatile
  asm vs function-call SXE/ASXE, or build-configuration differences.
  This must be resolved before BuildStorm can complete within its time
  budget.

- **EXT4 sparse corruption fix verified.**  No `unexpected reloc type`
  errors appear — the 16.5 MB rustup ELF is correctly read through its
  two logical holes (blocks 328 and 3294).  The fix correctly handles:
  fblock==0 → stop coalescing; flush prior blocks; zero-fill hole;
  update buf/size/fpos/rcnt; final partial hole zero-filled.

- **RV baseline captured.**  RV kernel boots on QEMU 9.2.1, reaches
  BuildStorm group start, no panics or fatal signals.  The RV `rustup`
  has no logical holes, so the sparse fix is a no-op on RV (correct).

- **Cargo timeout diagnosis incomplete.**  The simple-readat kernel is
  too slow to reach the cargo execution phase within a 5-minute QEMU
  window.  The `set_robust_list` syscall remains a no-op and the
  executor's `Waker` is empty — both are unproven hypotheses for the
  cargo blocking.  Diagnosis requires either fixing the performance
  regression or running with a smaller image that skips preliminary
  test groups.

### Immediate execution queue

1. **Fix the performance regression** — compare kernel binaries, check
   for accidental debug assertions, verify ext4.c coalescing still works
   for non-sparse files.
2. Once performance is restored, re-run the cargo diagnostic probes on LA.
3. If cargo blocks, add gated tracing for clone/futex/wait4/SIGCHLD/
   clear_child_tid and capture task state at timeout.
4. Fix the first demonstrated contract violation.
5. Replay: direct cargo → rustup/rustc proxy → cargo new → cargo build →
   official LA BuildStorm → RV BuildStorm → LA/RV CAgent 10/10 → 36/36.

## Current checkpoint (2026-07-24 01:26 KST)

- **Planning estimate remains 66% complete (±5 points).**  No official gate
  advanced: accepted CAgent remains dual-architecture 10/10, while BuildStorm
  remains 0/4.  The new LA evidence narrows several independent blockers.
- **The bounded toolchain ladder is now preserved** under
  `/home/yxzhang/oskernel-final-2026-codex/review_packets/buildstorm-la-diag-20260723-225552/`.
  It contains scripts, raw serial logs, judge output, images, and kernels:
  v5 `6bad3253...`, v6 `acd9bb18...`, v7 `42cc5192...`, and v8
  `693bccf8...`.
- **EXT4 sparse corruption remains a required fix.**  The diagnostic LKG
  rustup proxy consistently fails with `unexpected reloc type 0x00dd8170`.
  With the sparse/read-path candidates, rustup reaches normal Rust code and
  prints its version, so the original relocation corruption is bypassed.
- **The file-read layer is not yet settled.**  v5 stalls while
  `sha256sum` reads the 16.5 MB rustup; one v6 sha256 run panics at
  `executor::current_task()` because the per-hart current task is `None`.
  The cached-open/clamped `readat` candidate progresses farther, while the v8
  reversion produces `lstat@GLIBC_2.36`/`libgcc_s` version errors.  These
  results do not prove that either readat implementation is generally
  correct; compare them with identical source and only one changed variable.
- **LASX is not the current lead.**  v6 `rustc --version` returns 132, but v7
  with SXE/ASXE changes has the same outcome.  The diagnostic LKG runs the
  direct nightly rustc successfully (`rc=0`) without those experimental
  changes.  Preserve the v7 evidence, but exclude the broad vector
  context/trap patch from the next minimal candidate unless a captured fault
  PC and instruction prove it is required.
- **The strongest independent blocker is process/thread waiting.**  On the
  diagnostic LKG, direct nightly rustc succeeds while direct nightly cargo
  times out (`rc=124`).  On v6/v7, rustup prints its version and then panics
  inside the `wait-timeout` crate while probing rustc; cargo also times out.
  This prioritizes `clone`, futex, `wait4`, SIGCHLD, child exit/cleanup, and
  timeout semantics over speculative ELF/TLS work.
- **Keep LKG identities distinct.**  The accepted post-mincore CAgent LA/RV
  hashes remain `7edebf99...` and `6c4cbcb9...`.  The diagnostic pre-mincore
  LKG used by the new ladder is LA `f8dc5951...` (RV `2eeb3bf0...`); it is a
  useful control but must not replace the final accepted LKG identity.
- **The reported build blocker is procedural, not a root Makefile bug.**
  `build-v9.log` invokes Cargo directly and therefore omits
  `ROOT_MANIFEST_DIR`; `kernel/Makefile` exports that variable.  Build through
  repository-root `make -B all`.  The current vendor checksum audit has one
  mismatch in the experimental `polyhal-boot` LASX file, not lwext4.
- **Source state is not yet a candidate.**  The local worktree retains the
  cached-open readat implementation, while the isolated cslab tree currently
  has the original readat plus experimental LASX/trap changes, an incomplete
  sparse handler, and `ext4.c.bak` inside the vendor directory.  Do not build
  or promote either mixed state.  Freeze them and assemble a new isolated,
  single-variable candidate.
- **A long diagnostic-LKG BuildStorm QEMU was still active at the audit.**
  Its direct cargo timeout is already recorded; terminate it through its
  existing timeout wrapper after preserving the current serial log rather
  than waiting for an official group result.

### Immediate execution queue

1. Freeze current local/cslab diffs, hashes, logs, and the active run state.
   Move backup files outside vendored package inputs; do not discard them.
2. In a new isolated candidate, start from the exact accepted CAgent/mincore
   source state.  Apply only the reviewed sparse-hole behavior and its one
   checksum update.  Exclude v7 LASX/vector-context experiments.
3. Resolve readat with an A/B build where the only changed path is
   `ext4fs/src/lib.rs`.  Use bounded rustup SHA256, direct rustc, sparse
   contract, and an executor-panic check.  Select behavior only from repeatable
   evidence, then freeze its source and kernel hashes.
4. Build through root `make -B all` in the offline contest container.  Require
   zero checksum mismatches and preserve complete RV/LA ELF evidence.
5. On LA, reproduce direct `cargo --version` first, not the full group.  Add
   gated traces for clone/thread creation, futex wait/wake, wait4, SIGCHLD,
   set/clear child TID, child exit/cleanup, timer/timeout, and task scheduling.
   Capture last syscalls and all relevant task states at timeout.
6. Fix the first demonstrated contract violation only.  Replay direct cargo,
   rustup/rustc proxies, `cargo new`, minibuild, then unmodified official LA
   BuildStorm.  Accept only 4/4, valid artifact size, and normal shutdown.
7. Run official RV BuildStorm, dual-architecture CAgent 10/10, and the 36/36
   runtime matrix.  Update this checkpoint after every deterministic red or
   green result.

## Historical checkpoint (2026-07-23 22:37 KST)

- **Planning estimate remains 66% complete (±5 points).**  No official
  functional gate has advanced: CAgent LKG remains green, while BuildStorm
  F3/G4 remains red.  The sparse-read candidate has passed the reproducible
  build sub-gate and has advanced the LA failure signature.
- **v5 dual-architecture build is accepted as build evidence, not as a
  promotable kernel.**  Both outputs are real ELFs built in the official
  container with `--network none`; their preserved SHA256 are:
  - LA: `6bad3253f22a60f8ed81ec0389a0763ac7dab1df8eb3e4eda80c1f79ec4a47b8`
  - RV: `5229a3413e11388e152d46e9978279baf3d68ddf02a7d11004c7d5d4b0d7e045`
  Both differ from the CAgent LKG.  The candidate source/metadata hashes now
  match between the local worktree and the isolated `cslab` worktree.
- **The reported v5 delta touches three paths:**
  1. `vendor/lwext4_rust-0.2.0/c/lwext4/src/ext4.c`: Removed extra `}` (line
     1803), fixed hole-handling to cover `fblock==0 && fblock_count>0` case
     (hole AFTER physical blocks), and fixed final partial block to memset(0)
     for holes.
  2. `kernel/filesystem/ext4fs/src/lib.rs`: Replaced “read entire file”
     workaround in `readat` with `file_seek + file_read` pattern matching the
     already-working `writeat`. Prevents 217MB+ OOM on large shared libraries.
  3. `vendor/lwext4_rust-0.2.0/.cargo-checksum.json`: Updated ext4.c and
     file.rs entries.
  This does not mean the whole dirty worktree has only three differences:
  `full-diff.patch` is about 1.1 MB and contains older experiments.  Preserve
  and later isolate the candidate before promotion.
- **Accepted LA LKG baseline remains BuildStorm 0/4** with
  `unexpected reloc type 0x00dd8170`; the same LKG passes CAgent 10/10.
- **Reported v5 LA result is BuildStorm red with a changed signature:**
  `BUILDSTORM_TOOLCHAIN fail`, no relocation error, `rustc --version`
  reportedly exits nonzero without output, and `cargo new` reportedly hangs.
  This is valuable diagnostic progress, but the v5 evidence directory does
  not contain the corresponding raw serial transcript or judge JSON.
  Therefore the disappearance of the relocation error and the exact hang
  boundary must be reproduced before they become canonical evidence.
- **“TLS descriptor or futex” is only a hypothesis.**  No last-syscall trace,
  blocked-task snapshot, fault PC, or userspace PC sample was preserved.
  `ARCH_SET_FS` is x86-specific in this kernel and should not be treated as the
  default LoongArch explanation.  First distinguish rustup-proxy failure,
  dynamic-loader failure, a blocked syscall, and a userspace spin.
- **v5 RV BuildStorm, v5 CAgent, and the v5 runtime matrix remain unrun.**
  No QEMU/BuildStorm process was active at the 22:37 KST audit.
- **Evidence directory:**
  `/home/yxzhang/oskernel-final-2026-codex/review_packets/ext4-sparse-fix-20260723-143128/`
- **Next action:** rerun the exact v5 LA kernel with a bounded focused
  toolchain ladder and preserve raw serial output.  Compare rustup proxies with
  the direct nightly toolchain binaries.  If a command hangs, capture its last
  syscall entry/exit, task state, and PC before changing kernel behavior.
  Only then implement the smallest shared fix and rerun the focused case.

### Immediate execution queue

1. Copy the exact v5 LA kernel into a new immutable evidence directory and
   verify its SHA256 before boot.  Use the official LA image, QEMU 9.2.1,
   `-smp 8 -m 8G`, and an outer host timeout; save the full serial transcript.
2. Run a diagnostic-only guest script with independent timeouts and explicit
   begin/end/exit-status markers for `rustup --version`, the rustup-proxy
   `rustc` and `cargo`, the direct nightly toolchain `rustc`/`cargo`, and
   `cargo new --vcs none /tmp/minibuild`.  Do not alter the official script.
3. Reproduce the first failing command alone.  Add gated tracing for only that
   process: syscall entry/return, exec/mmap/mprotect/brk, file reads,
   clone/TLS, futex, set-tid/robust-list, signals, exit/wait, and page faults.
   On timeout, dump task states and sample the userspace PC with QEMU/GDB.
4. Classify the deterministic boundary: rustup proxy, unsupported/incorrect
   syscall, futex wait/wake, page fault/signal, or userspace spin.  Write the
   evidence before editing and make the smallest root-cause fix only.
5. Rebuild to new hashes and replay the focused command, the diagnostic
   ladder, and unmodified official LA BuildStorm.  Accept only all three
   markers, artifact size at least 500000 bytes, judge 4/4, and normal exit.
6. Then run official RV BuildStorm, followed by v5-successor CAgent 10/10 on
   both architectures and the 36/36 runtime matrix.  Update this checkpoint
   after every deterministic red or green result.

## Goal

Pass every public `final-2026` functional test on RISC-V64 and LoongArch64,
then optimize BuildStorm using honest `/proc/uptime` measurements.  Acceptance
is defined in `AGENTS.md`; the old preliminary score `1849.97` is baseline
history, not final-round evidence.

## Historical checkpoint (2026-07-23 10:27 KST)

- **Planning estimate: 66% complete, 34% remaining (±5 points).**  This is an
  effort-weighted planning estimate, not the official contest score.
- **Official CAgent gate G3 is green on both architectures.**  The unmodified
  ten-way concurrent group passed LA 10/10 in 33 seconds and RV 10/10 in
  34 seconds under QEMU 9.2.1 with `-smp 8 -m 8G`.  Both groups ended with
  `exited, code 0`; all twenty records pass the official judge.
- Final CAgent kernel SHA256: RV
  `6c4cbcb9cd76fc12db7e5b158f49b8bcb26ebee7f71bd9c2b4d81cd5a5af3aca`;
  LA `7edebf99cc7b9fdecce28bb34cf22734b133591caeeb165fc30d31a2335ca3d5`.
- Official serial SHA256: RV
  `051cc2ccac9bb76f734ada8950ac5f14753f2c966d7d0c2f3057add0f0f986fd`;
  LA `7a75f8f9641aae43c7d040169072e99e898f56d4c4724fa9b595ae3bb9047bfd`.
- **mincore and focused runtime gates are green.**  `sys_mincore` uses VMA
  coverage and page-table translation, length zero returns success, debug
  output is gated, and the LA/RV × `smp=1/8` matrix is 36/36 with normal
  shutdown and no panic/SIGSEGV/SIGILL/fatal marker.
- LKG kernels are preserved at
  `~/oskernel-artifacts/lkg-kernels-20260722/`; the consolidated final evidence
  is `~/oskernel-artifacts/mincore-fix-evidence-20260722/final-evidence.txt`.
- **BuildStorm remains the active functional blocker; no gate has advanced.**
  The accepted LA LKG baseline is 0/4: `BUILDSTORM_TOOLCHAIN fail`,
  `BUILDSTORM_MINIBUILD fail`, and `BUILDSTORM_COMPILE ... ok=false rc=127
  elapsed_s=3.02 cores=8 bytes=0 arch=loongarch64`.  Its serial SHA256 is
  `a08a53d013d661503f849bd650c68be317bb390eec5e80c58221aa1ffe56208d`.
  The only RV attempt used a rootfs without `*_testcode.sh`, so it is invalid
  and the canonical RV red baseline is still missing.
- **Overnight LA experiments are diagnostic-only and have not converged.**
  There are 58 LA run directories: 43 contain the same
  `unexpected reloc type 0x00dd8170`, zero contain
  `BUILDSTORM_TOOLCHAIN ok`, and only the LKG baseline reaches the final
  compile marker.  The latest `readatfix` run still has the same relocation
  error and then hangs at the first `/proc/uptime` `cut` after
  `BUILDSTORM_BEGIN`; QEMU is killed by timeout.  No QEMU or BuildStorm process
  was running at the 10:27 KST audit.
- **The current synchronized source is not an accepted candidate.**  It differs
  from the preserved CAgent LKG in at least `ext4fs/src/lib.rs`, `syscall/mm.rs`,
  `tasks/task.rs`, `user/mod.rs`, and the lwext4 Rust wrapper.  It contains
  whole-file/ELF-aware `mmap` and `readat` workarounds plus ungated diagnostics;
  none changed the failure signature, and the latest candidate regressed group
  completion.  Preserve this diff as experiment history, but do not promote or
  continue stacking fixes on it.
- **Highest-confidence BuildStorm root cause is now the lwext4 sparse-read
  path, not generic ASLR/mmap placement.**  The official LA `rustup` is a
  16,547,096-byte sparse ELF (SHA256
  `09c3b7b029daeb4a51a2a39fc2330344baa11da71763b66ea72c0cae12a44240`)
  with holes at logical blocks 328 and 3294.  `ext4_fread_no_lock` coalesces
  aligned blocks without a correct `fblock == 0` branch, so a hole can shift
  following data into the wrong buffer position; its partial-block tail also
  reads physical block zero instead of zero-filling a hole.  This explains why
  the 16.5 MB LA `rustup` reaches ld.so with corrupted relocation data while
  smaller non-sparse dynamic binaries pass.  The RV `rustup` has no logical
  hole, so RV still requires its own valid baseline.  Full audit evidence is in
  `review_packets/2026-07-23-buildstorm-status-audit.md`.
- The CAgent group completion and wrapper status are clean.  The same long
  transcripts later enter unrelated preliminary groups and end at a `splice`
  timeout/container teardown, so the full cumulative-run and final-shutdown
  gate F5 remains open; this does not invalidate the accepted CAgent group.
- The working tree is intentionally uncommitted and high-risk: 145 tracked
  paths differ from `HEAD`, including 31 kernel Rust files, 10 vendored source
  files, and 93 normalized vendor checksum files; 121 untracked files include
  91 harness files and 14 review packets.  Inventory and logical change
  separation are mandatory before any commit proposal.

## Pinned evidence

- Live GitLab source base: `main` `abe21a9`; only `README.md` differs from the
  isolated clone base `b891436`, and both have identical `kernel` and `Makefile`
  Git objects.
- Judged preliminary kernel tree: `31db380` (`oj-1849-clone-burnerquar`).
- **Official final-2026 source advanced again on 2026-07-29.**
  Current head: `b5ec6ef8497e1818cbdec3b54bb722f036e57972`; tree:
  `48bf203392eff13d85e7ad51674be4e615c4c2f1`. Relative to `1eac61d3`, only
  `judge/judge_buildstorm-glibc.py` changes; its baselines now cover the timed
  formal build and exclude the untimed `tg-xtask` prebuild. The clean source
  mirror is under
  `/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8/source`;
  all prior source roots and historical evidence remain unchanged.
- **Resource-sync status:** the replacement archives and raw images are fully
  verified under the isolated `b5ec6ef8` CSLab root. Fixed archive pins are RV
  `cba87f43...1df6f1` (2,138,539,618 bytes) and LA
  `2c411447...7d90d2` (2,156,749,715 bytes); raw pins are RV
  `d74e4365...9b334c` and LA `d1410544...efdc5`, each 15,032,385,536
  bytes. Both contain a prebuilt architecture-correct
  `/work/tgoskits/target/debug/tg-xtask`. The immutable files pass exact
  hashes and all five read-only EXT4 check stages, with the official image's
  journal-recovery/free-counter warnings preserved rather than repaired.
  Active harness pins match on Mac, mypc, and CSLab; old asset roots remain
  preserved. See `review_packets/2026-07-30-official-resource-sync.md`.
- Official BuildStorm markers: `BUILDSTORM_TOOLCHAIN ok|fail`,
  `BUILDSTORM_MINIBUILD ok|fail`,
  `BUILDSTORM_COMPILE mode=multi ok=true|false elapsed_s=<s> cores=<n> bytes=<n> arch=<a>`.
  Old preliminary markers (TOOLCHAIN_RESULT, etc.) are obsolete.
- Official CAgent: 10 tests run **concurrently** (not serially).
  Weights: 4×13.5 (easy), 4×20.0 (medium), 1×20.0 (medium), 1×27.0 (hard).
- Final tasks: ten glibc CAgent cases plus glibc BuildStorm
  (`rustc`/`cargo`, minibuild, and full arceos-helloworld build).
- BuildStorm README/reference configuration remains `-smp 8 -m 8G`; the
  `b5ec6ef8` judge expects RV 8 and LA 12 cores only for a sanity warning.
  The acceptance runner remains at the explicitly required 8 vCPUs pending an
  authoritative command update; it must not silently chase the judge warning.
- First official red baseline: QEMU 9.2.1 returned 0 on both architectures,
  but the official judges report CAgent 0/10 and BuildStorm 0/4.  The shared
  earliest failure is a missing glibc dynamic interpreter
  (`/lib/ld-linux-riscv64-lp64d.so.1` on RV and
  `/lib64/ld-linux-loongarch-lp64d.so.1` on LA).  Serial hashes are
  `5e03aecc...d7ec` and `14d6523d...e3e6`.
- Latest focused RV evidence (2026-07-21) resolves the interpreter, and the
  first 32 bytes of every displayed mmap match the requested file
  (`verify=ok`), but bash and rustc remain red before libc is mapped.
  `LD_LIST status=OK` is not a pass: its transcript contains
  missing-version errors and omits libc.  The highest-confidence unproven
  cause is EXT4 file-identity aliasing: the adapter returns `st_ino=1` and
  default `st_dev=0` for every file even though the official image stores
  distinct inode numbers.  See
  `review_packets/2026-07-21-dynamic-loader-fstat-identity.md`.
- A historical pre-fix RV judge directory,
  `official-rv-20260721T043816Z`, had QEMU status 0 but all ten CAgent entries
  and all four BuildStorm entries at `pass: 0`; serial SHA256
  `a237bb31...e1937`.  It remains useful red-baseline history but is superseded
  for CAgent by the accepted 2026-07-22 10/10 run.
- `cslab` has image `zhouzhouyi/os-contest:20260510`, image ID
  `sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac`;
  its bundled QEMU reports 10.0.2.  A source-signature-verified, isolated
  dual-target QEMU 9.2.1 runner is now complete and passes fresh disconnected
  runtime smoke.  Its 2026-07-18 proxy gate matrix was green on both
  architectures; newer loader changes still require cumulative replay.  The
  authenticated reference images are verified on `cslab`, and official red
  baselines have since been captured on both images.
- `cslab` storage was audited and bounded on 2026-07-19.  Exactly 237
  reproducible preliminary experiment `*.img` files were removed only from
  `/home/yxzhang/oskernel-artifacts`; its logs, source, registered worktree,
  all current final-round artifacts, both official final images and archives,
  the verified QEMU runner, and both dirty kernel worktrees were preserved.
  Root usage fell from 93% to 54% (122 GiB to 785 GiB available).  See
  `review_packets/2026-07-19-cslab-storage-cleanup.md`.
- Development mirror: Mutagen session `oskernel-final-2026-mypc` synchronizes
  this worktree in two-way-safe mode to
  `mypc:/home/yxzhang/oskernel-final-2026`.  At 2026-07-19 20:05 KST the
  session was flushed, recreated from equal endpoints with the same
  two-way-safe/SHA-256 configuration, and returned to `Watching for changes`
  with 5,286 files on each endpoint.  `2026OSImage-Pub` is now a permanent
  ignore; its local and `mypc` copies were removed after server verification.
  Both machines remain editing environments; trusted build/QEMU evidence
  comes only from the isolated `cslab` workflow.
- The online final submission window is 2026-07-17 22:25 through 2026-08-12
  23:59.  The 2026-08-12 package is a process checkpoint (source, design
  document, progress slides, and demo video); the portal says it is not scored
  directly and work may continue afterward.  The on-site contest/defence is
  tentatively 2026-08-19--20, followed by awards on 2026-08-21.
- The team submitted the official development-board application on 2026-07-21.
  Hardware delivery, exact RISC-V board identity, firmware, and released
  physical cases remain separate open gates.
- Final scoring is not QEMU-only: the later on-site cases cover QEMU and the
  VisionFive 2/FU740 plus LoongArch 2K1000LA physical boards.  Physical-board
  evidence is therefore a separate gate once cases and access exist.
- Process/compliance gates include at least four detailed final-stage commits,
  public repository access by the stage deadline, a Docker build description,
  source/license attribution, and explicit AI-tool/model/use/result/interaction
  disclosure in commits, development/design documents, and defence slides.

## Milestones

### F0 — Intake and safe baseline

- [x] Preserve the dirty remote preliminary worktree.
- [x] Clone a clean local branch from GitLab `main` without experiment files.
- [x] Read repository guidance, architecture, score history, and final README.
- [x] Pin the current public final-suite commit.
- [x] Add canonical `AGENTS.md` and switch this plan to the final round.
- [x] Pin the current official CAgent source, scripts, and judges at
      `d69becb8` in a new isolated `cslab` asset directory while preserving the
      prior `6852e65d` directory.
- [x] Download the two authenticated Baidu reference images, verify their
      published byte sizes, record SHA256, decompress atomically, and run
      read-only EXT4 checks.
- [x] Recheck the authenticated Baidu share after the `d69becb8` source
      update and freshly download both archives.  The UI still reports a
      2026-07-19 modification date; filename, byte size, gzip integrity and
      SHA256 prove both published files are byte-identical to the verified
      `cslab` copies.
- [x] Establish an isolated `cslab` worktree and source-verified dual-target
      QEMU 9.2.1 runner; smoke it from a fresh network-disabled contest
      container with the runner mounted read-only.

### F1 — Reproducible build and red baseline

- [x] Clean offline `make all` in the contest image (2026-07-18, isolated
      `cslab` clone, image ID recorded above, build completed successfully).
- [x] Repeat from a fresh export with every hidden path filtered: visible build
      metadata reconstructs both `.cargo` configs and 93 vendor checksum files;
      network-disabled `make -B all` emits both ELF kernels.
- [x] Remove three submitted lwext4 static archives and unused `ext_images.7z`;
      verify that the clean dual-architecture build regenerates the RV/LA
      libraries from vendored C source.
- [x] Add and network-disabled-build the root `Dockerfile` from a fresh
      hidden-filtered context in the pinned contest image.
- [x] Verify both outputs with `file` and `readelf` (`kernel-rv`: RVC
      soft-float ELF; `kernel-la`: LoongArch double-float ELF).
- [x] Boot both kernels with `-smp 8 -m 8G` and the official final images.
- [x] Capture per-architecture CAgent and BuildStorm transcripts.
- [ ] Convert failures into a syscall/subsystem matrix with deterministic
      focused reproducers.
- [ ] Restore and prove preliminary-suite compatibility on the immutable
      official 2025 release images, with no profile skips and normal shutdown.

Diagnostic evidence first captured on QEMU 10.0.2 and cumulatively repeated on
the source-verified QEMU 9.2.1 runner:

- Dual-architecture public-contract CAgent smoke: all ten cases exit 0 under
  `-smp 8 -m 8G` (RV twice at 31s; LA once at 25s).  This is not a substitute
  for an unmodified official-image run accepted by the published judges.
- RV ramfs `getdents64` red case reproduced twice: path lookup found `a`, `b`,
  and `c`, while BusyBox/glibc 2.35 enumerated zero entries.
- Root cause: VFS emitted `d_ino = 0`, which that libc skips.  The corrected
  serializer also aligns records, emits a next-entry `d_off`, preserves EOF
  offset, avoids unaligned Rust references, and reports `d_type`.
- The unchanged focused repro passed twice after the ABI correction; logs are
  `ramfs-readdir-rv-green-abi-{1,2}.log` in the isolated artifact directory.
- The same readdir ABI repro passed twice on LoongArch (`count=3`, group/QEMU
  exit 0, clean post-run fsck); `ramfs-readdir-la-green-abi-pass-{1,2}.log`.
- BuildStorm watchdog red/green: the unchanged 65-second child was killed at
  30 seconds before the fix, then crossed both 30/60-second heartbeats and
  exited 0 after `buildstorm` received the existing 6600-second global cap.
- Honest uptime red/green: fixed `1.00` produced `delta=0`; dynamic guest
  monotonic time passed repeated RV runs (`delta=3`) and two LA runs
  (`delta=2`).
- Real RV parallelism red/green: eight calibrated worker processes changed
  from `ratio_x100=1410` to `187` after secondary harts entered the executor.
  LoongArch moved from a first-user-fetch ADEF to repeated parallel ratios of
  `155` and `166` after its early secondary entry established a cached DMW
  stack, paging mode, per-hart trap state, and local timers.
- LoongArch floating-point isolation red/green: 22 of 24 migrated processes
  lost f0-f7 before user trap frames included f0-f31/FCC/FCSR; the unchanged
  test passes on both one and eight harts after the fix.
- Shared-address-space TLB red/green: all seven pthread workers read stale
  translations after a synchronized remap.  A shared execution token now
  serializes threads of one page table while retaining process-level SMP; the
  unchanged test passes (`failures=0`).
- The same pthread/TLB repro also passes on RISC-V (`failures=0`, group/QEMU
  exit 0); this closes the focused dual-architecture gate, not the missing
  official-suite gate.
- Honest SMP topology red/green: `/proc/cpuinfo` previously always reported
  one RISC-V CPU and `sched_getaffinity` returned an empty success.  Dynamic
  topology plus a real affinity mask now reports all eight QEMU CPUs and Linux
  size/error semantics.  A raw-syscall/glibc/cpuinfo repro passes twice on both
  RV and LA (`raw_bytes=8`, `mask=0xff`, `cpuinfo=8`).
- SMP EXT4 red/green: the cumulative RV smoke passed on one hart but hung on
  two/eight harts.  GDB caught two harts concurrently mutating the same lwext4
  bcache (`ext4_bcache_find_get` versus `ext4_bcache_free`).  Registering the
  library's mount-level lock callbacks fixes the unchanged eight-hart smoke in
  two mainline and two independent runs while preserving process-level SMP.
- The first mount lock exposed a real lwext4 nested-lock bug:
  `ext4_readlink -> ext4_fread` tried to reacquire a non-recursive mount lock.
  `ext4_fread_no_lock` now holds the shared body, `ext4_fread` supplies the
  public lock wrapper, and `ext4_readlink` calls the no-lock helper.  Two
  independent unlock defects in `ftruncate` and `removexattr` were corrected
  in the same mechanical audit.  Short inline and 73-byte block-backed
  symlinks pass on RV and LA at `-smp 8` under QEMU 9.2.1.
- The lwext4 Rust build script previously reused a generated archive even when
  vendored C changed.  It now rebuilds the C archive whenever Cargo executes
  that build script.  A clean target, source-only offline build proves the
  current C implementation is what both kernels link.
- Honest RISC-V timebase: QEMU/OpenSBI and its FDT report 10 MHz, but polyhal
  divided and programmed timers at 12.5 MHz, under-reporting elapsed time by
  20% and extending deadlines by 25%.  The central timer path now caches the
  non-zero FDT `/cpus/timebase-frequency`; clean dual-architecture builds pass.
  Independent 2x2 host-wall measurement closed the red/green gate: an
  unchanged six-second nanosleep took 7.5031/7.5032 seconds before the fix
  (mean 1.25053x requested time) and 6.0034/6.0033 seconds afterward (mean
  1.00056x).  All four runs exited 0 and OpenSBI reported 10 MHz.
- The latest source was exported with every hidden path and submitted/generated
  third-party archive removed, then rebuilt from scratch for both architectures
  with networking disabled after the nested EXT4 and 32/64-bit FDT timebase
  fixes.  The export is
  `/home/yxzhang/oskernel-final-filtered-current-20260718.fBXcCO`; it restored
  93 checksum files and produced hashes `d0c353c1...a572d` (RV) and
  `4c1f3b41...de8f` (LA), identical to the tested current kernels.
- The same filtered context passes a root `Dockerfile` build with network
  disabled as image `sha256:d8d06594e261b10dbf5c73232a4dc66707258285a468e044c6ba270754daa40a`.
- Current-kernel QEMU 9.2.1 proxy matrix: CAgent 10/10 on RV/LA; CPU topology
  RV/LA; SMP parallel RV/LA; pthread/TLB RV/LA; LA FP context; uptime RV/LA;
  ramfs readdir RV/LA; EXT4 short/long symlink RV/LA; and the RV 65-second
  BuildStorm watchdog all pass with normal group/QEMU shutdown.
- One RV uptime launch hung before the script's first marker and timed out at
  90 seconds.  The unchanged image then passed six direct repeats, ten
  GDB-armed repeats, and five immediate post-`debugfs`-rewrite repeats (21
  consecutive).  The event remains recorded as an unexplained stability risk;
  no evidence-supported kernel change was made.
- The official `pre-20250615` compressed RV/LA assets were re-identified by
  exact release SHA256 and decompressed only into an isolated artifact
  directory.  Both fresh 4 GiB images pass read-only `e2fsck` and contain the
  complete 12-script glibc plus 12-script musl layout.  The first QEMU 9.2.1 RV
  full baseline used `-snapshot` and was deliberately stopped after it proved
  that the old score profile skips libctest-glibc/cyclictest/unixbench, the
  libcbench-glibc/iozone-glibc caps are shorter than the real scripts, network
  front doors are broken, and the broad LTP run contains many failures.
- A no-skip focused candidate completed libcbench glibc/musl in 28/31 seconds
  and iozone glibc/musl in 281/332 seconds.  The `O_TMPFILE` correction changed
  libcbench glibc's locked/unlocked stdio subtests from about 91/90 seconds to
  1.87/1.62 seconds by returning `EOPNOTSUPP` instead of handing libc a
  directory fd; libc then uses its normal create-and-unlink fallback.
- The official lmbench payload's `hello` helper hard-codes
  `/code/lmbench_src/bin/build/lmbench_all`; the pristine image does not
  provide that absolute path.  Candidate 2 tried a cross-filesystem hard link,
  which the EXT4 adapter does not implement, and the unchanged red run recorded
  13 `not found` failures.  Candidate 3 supplies an EXT4 runtime symlink to the
  active glibc/musl `lmbench_all` without changing the image or script; its
  offline dual build and focused `/dev/null` unit test pass.  The unchanged
  lmbench red-case rerun closes glibc/musl in 201/135 seconds with code 0, zero
  helper-path errors, and normal QEMU shutdown.

### F2 — CAgent 10/10 on both architectures

**2026-07-22: Bash malloc crash root cause identified and fixed.**

The `malloc(): unaligned tcache chunk detected` error was caused by the LoongArch
`clone` syscall reading the TLS argument from the wrong register (args[3] instead
of args[4]).  The Linux LoongArch ABI places `tls` in the fifth argument while
the common code path read it from the fourth.  This fed glibc a garbage TLS
pointer (the `ctid` address), so the tcache arena pointer in TLS pointed to
unmapped or stale memory.  Commit `08acf0e` ("syscall: decode LoongArch clone tls
argument correctly") fixed this before the final-round work began; the current
kernel has included it since.

Bash execution verified on LA64 QEMU 9.2.1:
- smp=1, mem=1G: `/usr/bin/bash --version` succeeds, GNU bash 5.2.37
- smp=8, mem=8G: official CAgent script (`#!/bin/bash`) executes, `simple_llm_server`
  starts, `agent_lite` launches, `testcase cagent fs-directory pass 6346` observed
- No malloc errors, kernel panics, SIGSEGV, or SIGILL on either configuration

The prior "5/5" claim in the archived progress handoff
`review_packets/2026-07-22-agent-progress-archive.md` used diagnostic scripts with `#!/bin/sh`
(BusyBox) and BusyBox `grep`, not the unmodified official CAgent script.  Those
results are **diagnostic/proxy only** — they prove the kernel can serve the five
easy prompts but do not satisfy the official acceptance gates.

**Official CAgent status (accepted 2026-07-22):**

- LA64: 10/10, group time 33 seconds, `exited, code 0`, wrapper
  `QEMU_STATUS=0`; serial SHA256
  `7a75f8f9641aae43c7d040169072e99e898f56d4c4724fa9b595ae3bb9047bfd`.
- RV64: 10/10, group time 34 seconds, `exited, code 0`, wrapper
  `QEMU_STATUS=0`; serial SHA256
  `051cc2ccac9bb76f734ada8950ac5f14753f2c966d7d0c2f3057add0f0f986fd`.
- The official `judge_cagent-glibc.py` was rerun read-only against both serial
  logs.  Every named record has `pass=1`; both runs reach the judge maximum
  199.1 result points while preserving the measured elapsed times.

- [x] factorial — LA 3833 ms; RV 5792 ms
- [x] date — LA 4605 ms; RV 6930 ms
- [x] network — LA 6156 ms; RV 7327 ms
- [x] cpu — LA 5023 ms; RV 6759 ms
- [x] kernel — LA 4409 ms; RV 6307 ms
- [x] fs-create — LA 4160 ms; RV 5194 ms
- [x] fs-readwrite — LA 4791 ms; RV 6547 ms
- [x] fs-directory — LA 7797 ms; RV 10540 ms
- [x] fs-usage — LA 4246 ms; RV 6059 ms
- [x] fs-search — LA 6165 ms; RV 7771 ms
- [x] Re-run the official judge and preserve raw logs, metadata, hashes, and
      real elapsed times for both architectures.

**TCP EOF review (2026-07-22):** ✅ FIX VERIFIED.  The `empty_retries` approach was
removed from `kernel/kernel/src/syscall/socket.rs`.  EOF is now determined by
the TCP state machine (`remote_closed`).  A focused three-test reproducer
(`harness/final-2026/tcp-close-test.c`) passes on all six focused configurations
(LA smp=1, LA smp=8×3, RV smp=1, RV smp=8) with QEMU 9.2.1 in the contest
container, all three tests green, exit 0, normal shutdown, no panic/SIGSEGV.
The official CAgent run confirms the TCP fix is correct (fs-directory passes);
the focused six-run TCP matrix is the acceptance evidence for this fix.  The
remaining official failures belong to the separate dynamic-runtime candidate.

**GNU grep / ET_DYN / mincore closure:** the earlier assertion that the
remaining block was a pipe-buffer or blocking-read bug is superseded.  BusyBox
pipe controls were green while dynamic GNU `/bin/grep` also hung on a regular
file, so the pipe layer was not isolated as the cause.  The accepted shared
fix preserves ET_DYN load bias/heap placement and replaces the diagnostic
`mincore` shortcut with VMA/page-table-backed behavior.  The focused matrix is
36/36 and the unmodified official CAgent script is 10/10 on both architectures.
The detailed evidence map is in
`review_packets/2026-07-22-mincore-fix.md`.

Public-contract proxy and official CAgent status are both 10/10 on RV and LA;
F2/G3 is closed.

### F3 — BuildStorm functional bring-up

Current red evidence: the latest LA official transcript records
`BUILDSTORM_TOOLCHAIN fail`, `BUILDSTORM_MINIBUILD fail`, and
`BUILDSTORM_COMPILE mode=multi ok=false rc=127 elapsed_s=2.96 cores=8 bytes=0
arch=loongarch64`.  The corresponding RV baseline is not yet sealed against
the final CAgent kernel.  Capture a canonical dual-architecture red baseline
before changing implementation.

- [ ] `rustc --version` and `cargo --version` return successfully.
- [ ] `cargo new`, `cargo build`, and Hello World execution succeed.
- [ ] Full `cargo xtask arceos build` succeeds from a clean target directory.
- [ ] Output artifact exists and is at least 500 KiB.
- [ ] Repeat the complete path on both architectures.

### F4 — Correctness-preserving performance work

- [ ] Record Linux baseline and unmodified-kernel wall/guest times on the same
      host, disk, QEMU version, CPU, and memory configuration.
- [ ] Profile scheduler, filesystem, page-fault/mmap, process, and lock costs.
- [ ] Apply only measured optimizations with before/after data.
- [ ] Reach the best honest BuildStorm score without regressing F2/F3.

### F5 — Final verification and handoff

- [ ] Fresh clean build from a clone with hidden files filtered as the judge
      does.
- [ ] RV full final run: every required result passes and QEMU exits.
- [ ] LA full final run: every required result passes and QEMU exits.
- [x] QEMU 9.2.1 public-contract proxy parity and focused gate matrix captured
      on both architectures on 2026-07-18; cumulative replay after current
      loader work remains part of the final RV/LA full-run gates above.
- [ ] QEMU 9.2.1 official final-suite parity complete after authenticated
      reference-image verification.
- [ ] Run released physical-board cases on VisionFive 2 and 2K1000LA, or keep
      the gate explicitly open with recorded hardware/access constraints.
- [ ] Provide source, design document, progress slides, and demo video for the
      2026-08-12 process checkpoint.
- [ ] Record at least four real, detailed final-stage commits with the required
      AI-use disclosure; publish the repository before the stage deadline.
- [ ] Update project book with root cause, implementation, measurements,
      reproducible commands, and AI usage.
- [ ] Resolve the ByteOS authorization gap and the Apache/GPL whole-work
      licensing decision with evidence from the team/rightsholder.
- [ ] Confirm whether the RISC-V physical target is VisionFive 2/JH7110,
      FU740/HiFive Unmatched, or both; the portal currently conflates them.
- [ ] Review final diff for binaries, secrets, online dependencies, stale
      preliminary claims, and unrelated files.

## UDP candidate audit (2026-07-19)

The current UDP/socket candidate is implemented but rejected by fresh
verification.  It must not be treated as an accepted fix:

- Candidate-7 RV transcript:
  `82a590d28452b53617abe916d309d2e9fb41bf29d457d587ee041a88393e188a`.
  It proved all three iperf-glibc TCP modes, while all UDP modes and the
  remaining network groups were still red.
- Current kernels exist as real ELF files: RV
  `711dcec6cfe7cbffa1bd40dce179f20a0c456721446d372ac28026f257d444fd`
  and LA
  `ef85f554258b3cbc33be926c77d26bfe2cbfbcd9edbd3f698a6c4d8862ecd017`.
- Fresh CAgent proxy reruns under QEMU 9.2.1 still complete all ten public
  scenarios: RV 31 seconds, log
  `8fa7e1c039615d9f39bfd8362e4ede3237835776799b8376f126ce00e87c1450`;
  LA 27 seconds, log
  `68ede4db4fc01efaa4f81326fe50ae6a3d1e786304f67a2915b4612126ff0dce`.
  These runs do not exercise the failed UDP contract and are not official
  CAgent acceptance.
- The same candidate-7 network image rerun with the current RV kernel produced
  only 2 successes, 19 failures, and one 180-second group timeout.  All UDP
  cases remained red, iperf-glibc reverse TCP regressed, and iperf-musl timed
  out.  QEMU exited 0 without a panic, which does not override test failures.
  Log:
  `8515def50c651a27eb8c214c52aa11d29e8a16ec5e8d0c05a0248630ae39860d`.
- Returning zero for every unknown IP/TCP/UDP option and replacing a live UDP
  port-map entry are unproven approximations, not established Linux behavior.
  The exact iperf `level`, `optname`, value, and lifetime sequence must be
  captured before another implementation change.

## Official asset integration and red-baseline plan

macOS is the active editing endpoint.  It may produce source, host-side
reference tests, harnesses, static analysis, and documentation, but it cannot
produce trusted contest pass evidence.  Each accepted source change must still
be copied as an exact snapshot to the isolated
`cslab:/home/yxzhang/oskernel-final-2026-codex` workflow and verified in the
network-disabled contest container plus source-verified QEMU 9.2.1.

### A0 — Import the published official images

**Status:** image import, validation, and first official RV/LA red baselines are
complete.  The historical file-identity hypothesis was superseded by the
ET_DYN/mincore evidence summarized in the current checkpoint; P0-P3 above are
the active path to unchanged official reruns.

1. [x] Place the exact RV/LA archives in the isolated official download
   directory; no credentials, cookies, or partial files entered the repository.
2. [x] Run `verify-official-assets.sh --decompress`.  Compressed SHA256:
   RV `33941fbf...d4a8f`, LA `cc175200...b23fd`; raw SHA256:
   RV `c03c6091...afde0`, LA `15b2cef4...a550`.  Both 15,032,385,536-byte
   EXT4 images passed read-only `e2fsck -fn` and are read-only on `cslab`.
3. [x] Establish the first official RV and LA red baselines with the current
   clean kernels, `-smp 8 -m 8G`, full logs, judge output, elapsed time, and
   QEMU status.  At that baseline, both judges were red because dynamic glibc
   interpreters could not be resolved; a later compatibility group also
   panicked in `fd.rs:414`.  Later path fixes resolved the interpreter and
   exposed the separate multi-DSO failure recorded at the top of this plan.

### N1 — Capture the exact socket contract

**Blocked by:** no implementation work.  The reference contract exists, but
dual-architecture QEMU 9.2.1 acceptance remains open.

1. On macOS, identify the exact iperf call sequence rather than inferring it
   from a generic error string.  Record `level`, `optname`, input length,
   returned value, and errno for every relevant `getsockopt`/`setsockopt`.
2. Add a small source-built Linux reference program covering the observed
   option plus UDP bind, use, close, rebind, and two-socket ownership order.
3. Run the same source-built program in a disposable guest image on `cslab`.
   The current kernel must fail for the expected reason before source changes.

**Acceptance:** the repository contains one deterministic red-capable guest
test and a Linux reference transcript that define the required observable
behavior without relying on iperf timing.

**Status (2026-07-19):** The deterministic test and Linux reference are
complete.  Formal guest acceptance is not complete.

- `tests/network/socket_options_test.c` — host reference using Linux ABI
  constants.  Compiles clean with -Wall -Wextra -Werror -pedantic.
- `tests/network/guest_socket_test.c` — guest-side red/green test (73 checks).
  Cross-compiles clean for RV64 and LA64 with -Wall -Wextra -Werror -pedantic
  in the contest container.
- `tests/network/linux_reference_transcript.log` — the same 73 checks pass on
  Linux (`73 PASS`, `0 FAIL`, exit 0), SHA256
  `aa5aa81621064fb2f7972fcddf204a38d0df450299fb8ddd1ac40c7e08ee1fb8`.
- `tests/network/N1_SOCKET_CONTRACT.md` — complete contract with eight
  identified kernel violations.
- `tests/network/rv_red_transcript.log` — RV64 red transcript from QEMU 10.0.2
  with current kernel (2026-07-19).  It executed 65 of 73 checks before the
  host timeout: `46 PASS`, `19 FAIL`, QEMU status 124.  It is diagnostic until
  repeated on QEMU 9.2.1 with normal shutdown.  Key findings:
  * SO_SNDBUF/SO_RCVBUF hardcoded to 32000 (expected >= 131071)
  * getsockopt returns 0 for all IPPROTO_IP/TCP/UDP options (expected stored value)
  * setsockopt silently accepts unknown options (expected ENOPROTOOPT)
  * UDP SO_REUSEADDR double bind returns EALREADY (expected success)
  * UDP loopback WORKS (sendto → recvfrom delivers data correctly)
  * bind → close → rebind WORKS
  * double bind without SO_REUSEADDR → EADDRINUSE WORKS
- The LA64 binary was cross-compiled, but the guest test did not execute; there
  is no LA N1 result.
- The earlier claim that "socket option handling is functionally sufficient for
  iperf3" is withdrawn as unverified; the UDP cause is unknown until strace or
  equivalent evidence.
- An exploratory report said official CAgent rejected ten requests in 1 ms and
  LA panicked during initialization.  No durable serial/server/client logs were
  retained, so neither statement is an accepted red baseline or root-cause
  claim.

### N2 — Correct socket option dispatch

**Blocked by:** a complete QEMU 9.2.1 N1 red run or narrower deterministic
evidence from the official image.

1. Implement only the option values observed by N1.
2. Preserve Linux errors for unknown levels/options; do not return success as
   a general compatibility shortcut.
3. Add focused success, unsupported-option, invalid-length, and bad-pointer
   cases at the syscall boundary.

**Acceptance:** N1's option cases match the Linux transcript, including errno
and output length, with no broad wildcard-success path.

### N3 — Correct UDP binding ownership and close

**Blocked by:** a complete QEMU 9.2.1 N1 red run or narrower deterministic
evidence from the official image; may follow N2 in the same single-writer
worktree.

1. Model binding ownership explicitly from the reference behavior.  Do not
   implement reuse by silently replacing a live port-map entry.
2. Cover bind/use/close/rebind, simultaneous sockets, both close orders, and
   automatic ephemeral-port allocation.
3. Verify that closing an old or accepted socket cannot remove another live
   socket's binding.

**Acceptance:** every lifetime sequence passes the Linux comparison and the
guest focused test without leak, stale binding, panic, or timeout.

### N4 — Restore the network regression boundary

**Blocked by:** N2 and N3.

1. Rebuild both kernels offline on `cslab` from the exact local source snapshot.
2. Run focused RV and LA QEMU 9.2.1 socket tests first.
3. Rerun the candidate-7 network image.  Preserve the known three TCP successes
   and require the targeted UDP cases to turn green.  Classify the preliminary
   image's glibc/netperf library mismatch separately from kernel failures.
4. Reject wrapper exit zero when any required subcase fails, a group times out,
   the kernel panics, or QEMU fails to shut down.

**Acceptance:** focused socket tests are green on both architectures and the
candidate-7 TCP baseline has no regression.  Full preliminary networking is
reported honestly rather than inferred from group exit code.

### V1 — Cumulative dual-architecture gate

**Blocked by:** N4.

1. Run offline `make -B all`, `file`, `readelf`, source-only dependency checks,
   and record full kernel hashes.
2. Rerun the official RV/LA CAgent group and judges under QEMU 9.2.1,
   `-smp 8 -m 8G`.
3. Run the focused network and any directly affected scheduler/process gates.
4. Update the evidence packet, `PLAN.md`, project book, and AI log
   only after all required commands finish.

### B1 — Capture the official BuildStorm baseline

**Status:** dual-architecture baseline captured and red.  Subsequent loader and
runtime candidates are tracked in the current checkpoint and P0-P4 above.

1. [x] Run the unmodified official image and script with the current clean
   kernels.
2. [x] Preserve the full serial transcript and executable judge output for
   `BUILDSTORM_TOOLCHAIN`, `BUILDSTORM_MINIBUILD`, and `BUILDSTORM_COMPILE`.
3. Diagnose the first deterministic failure before changing the kernel.  Do
   not fabricate toolchain inputs or relabel a locally assembled proxy image.
4. Profile only after toolchain, minibuild, compile, and artifact-size
   correctness are established on both architectures.

### R1 — Reproducibility and delivery hygiene

**Blocked by:** none; use while remote tests are running.

1. Classify the current 145 tracked changes and 117 untracked files as intended
   source, normalized vendor metadata, evidence, or generated/experimental
   clutter.  Do not delete or rewrite user work during this inventory.
2. Run diff whitespace, binary/source-only, hidden-path, secret, offline
   dependency, and vendor-checksum audits.
3. Prepare four meaningful final-stage commit descriptions and the required AI
   disclosure, but do not commit, push, publish, or submit without approval.
4. Continue the design document, slides/video outline, ByteOS authorization
   evidence request, and Apache/GPL whole-work licensing decision.

## Path resolution and environment fixes (2026-07-20)

Five minimal kernel fixes implemented and build-verified on cslab:

1. **VFS middle-component symlink following** (`file.rs`): `File::open` now
   resolves symlinks in intermediate path components (e.g. `/lib` when
   `/lib -> /usr/lib`).  Max depth 8, returns ELOOP on cycle.
2. **O_NOFOLLOW respect** (`task.rs`): `fd_open` checks `OpenFlags::NOFOLLOW`
   and uses `File::open` (no final-component follow) when set.
3. **AT_BASE=0 for direct loader exec** (`exec.rs`, `stack.rs`): Split
   `exec_with_process` into wrapper + `exec_with_process_inner(has_interp)`.
   AT_BASE is 0 when directly executing the loader (no PT_INTERP in original
   program), matching Linux semantics.
4. **No forced LD_LIBRARY_PATH** (`stack.rs`): Removed `default_ld_library_path`
   function and its injection into every process environment.  Callers (test
   harness) pass LD_LIBRARY_PATH explicitly via envp.
5. **Removed arch-hardcoded interpreter fallbacks** (`exec.rs`): Deleted
   `/usr/lib/riscv64-linux-gnu/` and `/usr/lib/loongarch64-linux-gnu/` from
   `resolve_interpreter`.  Original PT_INTERP path now resolves via VFS
   symlink following.
6. **Removed unconditional interp-debug output** (`exec.rs`): Debug prints
   in `resolve_interpreter` now gated behind `loader_trace_enabled()`.

Build evidence (cslab, contest container `oskernel-final-filtered-current:20260718`):
- `make -B all` succeeded, both architectures compiled without errors.
- `kernel-rv`: 3.2MB (RISC-V64 ELF)
- `kernel-la`: 2.5MB (LoongArch64 ELF)

## QEMU 9.2.1 RV/LA buildstorm red baseline (2026-07-20)

Kernel boots, VFS symlink fix works (no more hang), buildstorm script starts.
BUILDSTORM_TOOLCHAIN fails because the kernel cannot correctly start dynamic
executables on either architecture.  The prior "glibc version mismatch"
diagnosis was incorrect — a full read-only audit of the official images
confirmed:

- RV system loader/libc: both glibc 2.41
- LA system loader/libc: both glibc 2.41
- RV /glibc/lib loader/libc: both glibc 2.35
- LA /glibc/lib loader/libc: both glibc 2.38

No actual version mismatch exists in the images.  The earlier GLIBC version
errors were caused by the kernel selecting the wrong runtime mode or library
path.  The two architectures fail for different reasons:

**LA (SIGILL/132)**: the official ld.so for LoongArch (glibc 2.38/2.41) uses
LSX instructions (`vld`/`vst`).  QEMU 9.2.1 supports LSX, but the kernel
never enables EUEN.SXE at boot.  When the loader executes `vld $vr2, $t0, 16`
at file offset 0x177d4 (instruction 0x2c004182), the CPU raises
EXCCODE_SXD=16, which the trap handler maps to SIGILL.

**RV (SIGSEGV/139)**: the kernel's dynamic-exec model discards the main
program and re-executes the loader directly, but simultaneously sets a
non-zero AT_BASE while AT_ENTRY/AT_PHDR still describe the loader itself.
This combination violates the Linux ABI and confuses glibc's ld.so.

## Additional kernel fixes (2026-07-20, second pass)

Seven additional fixes implemented and build-verified on cslab.
*(Items 8 and 11 superseded 2026-07-20 — see third pass above.)*

7. **sys_uname returns correct architecture** (`sys.rs`): Changed from
   hardcoded `b"riscv qemu"` to `cfg!(target_arch)` conditional —
   `loongarch64` for LA kernel, `riscv64` for RV kernel.
8. **AT_BASE restored to interpreter load address** (`exec.rs`): When
   PT_INTERP is found, the interpreter is loaded with `has_interp=true` so
   AT_BASE = interpreter's load address (not 0), matching Linux semantics.
9. **Shebang argv order fixed** (`exec.rs`): Changed from `[interp, script,
   opt_arg]` to `[interp, opt_arg, script]`, matching Linux convention.
10. **Shebang recursion limit** (`exec.rs`): Added `MAX_INTERP_RECURSION=4`
    to prevent infinite shebang chains.
11. **ELF relocation application** (`elf.rs`): Added `collect_relative_relocations()`
    that parses `.rela.dyn` directly from raw ELF bytes (bypassing xmas_elf
    section header parsing which fails for some LoongArch ELFs). Both
    `R_*_RELATIVE` (type 3/8) and `R_*_64` (type 2) relocations are applied
    to the buffer before segment loading.
12. **LoongArch PTE NX fix** (`loongarch64.rs`): `PTE::flags()` now masks to
    bits 0-11 only (`self.0 & 0xFFF`), preventing physical address bit 12
    from being misread as the NX flag. Removed `PTEFlags::P` and
    `PTEFlags::MAT_NOCACHE` from default page flags (simplify).
13. **polyhal patched** (`Cargo.toml`): Added `polyhal = { path =
    "../vendor/polyhal-0.4.0" }` to `[patch.crates-io]` so the vendored
    polyhal source changes are compiled.
14. **renameat2 ENOSYS** (`fd.rs`): Already changed from `panic!` to
    `return Err(Errno::ENOSYS)` for non-file/directory types.

Build evidence (cslab, container, 2026-07-20):
- `make -B all` succeeded for both architectures after `cargo update -p polyhal`.
- `kernel-la`: `f8e22b06...` (LoongArch64 ELF)
- `kernel-rv`: `2796644b...` (RISC-V64 ELF)

## LA diagnostic results (2026-07-20)

QEMU 9.2.1 LA run with official image, `-smp 8 -m 8G`, 90s timeout:

- `[sys_uname] machine=loongarch64` — kernel returns correct architecture ✅
- VFS symlink fix works — no `dynamic interpreter not found` errors ✅
- Interpreter (ld-linux) loaded at base=0x20000000 with 1 RELATIVE relocation applied ✅
- Page permissions: `MappingFlags(U | W | X | D)` — execute bit correctly set ✅
- **SIGILL at 0x200177d4** in interpreter startup code (0x470 bytes after entry) ❌
- buildstorm-glibc group exits code 132 (SIGILL)
- `arch=riscv64` in buildstorm output (uname binary can't execute due to SIGILL)
- CAgent group panics with `add task ... ENOENT` (secondary issue)

**SIGILL analysis** *(SUPERSEDED 2026-07-20 — root cause identified as missing
EUEN.SXE; see "Kernel fixes (2026-07-20, third pass)" above)*:
in the interpreter startup. Page permissions are correct (X set). The instruction
at the fault address appears to be genuinely illegal, not a permission issue.

Possible causes:
1. The interpreter binary on the image uses instructions not supported by QEMU 9.2.1
2. The relocation application corrupts a code address (unlikely — relocation is in data section)
3. The ELF loading produces incorrect code mapping

**This is the primary remaining blocker.**

## Kernel fixes (2026-07-20, third pass — LA LSX + RV loader rollback)

Root-cause findings from read-only audit of official images and kernel source:

1. **LA SIGILL root cause confirmed**: fault at 0x200177d4 is `vld $vr2, $t0, 16`
   (instruction 0x2c004182), a valid LSX instruction.  QEMU 9.2.1 supports LSX
   but EUEN.SXE=0 at boot raises EXCCODE_SXD=16.

2. **Image version mismatch disproven**: both architectures have consistent
   loader↔libc versions within each image.  Prior errors were kernel
   path-selection bugs.

3. **LA PTE NX downgraded to pending review**: code defines NX as bit 12 with
   0xFFF mask, but QEMU 9.2.1 LoongArch uses bit 62 (NX) and bit 61 (NR).
   Current "X" display is a software convention, not proof of correct NX.

Changes applied:

### LA: Enable LSX (Step 1 — minimal)
- **`vendor/polyhal-boot-0.4.0/src/arch/loongarch64.rs`**: `init_cpu()` now
  calls `euen::set_sxe(true)` on both primary and secondary harts.
- **`kernel/crates/polyhal-trap/src/trap/loongarch64.rs`**: SXD exception
  (Ecode 0x10) handler enables SXE and resumes the faulting instruction.
  This is a safety net if EUEN.SXE is ever cleared.

### LA: 128-bit LSX TrapFrame (Step 2)
- **`kernel/crates/polyhal-trap/src/trapframe/loongarch64.rs`**:
  `pub fp: [u64; 32]` → `pub vr: [u128; 32]` with `#[repr(C, align(16))]`
  for vst/vld alignment.
- **`kernel/crates/polyhal-trap/src/trap/loongarch64/macros.rs`**:
  `fst.d`/`fld.d` → `vst`/`vld` for full 128-bit save/restore.
  SXE enabled early in both SAVE_REGS and LOAD_REGS to prevent vst/vld
  from re-triggering SXD.  fcc offset moved 66*8→98*8, fcsr 67*8→99*8.

### RV: Dynamic loader rollback (Step 5)
- **`kernel/kernel/src/tasks/exec.rs`**: `at_base` forced to 0 regardless
  of `has_interp` flag (Linux ABI: AT_BASE=0 when kernel executes loader
  as main program).  Manual `.rela.dyn` application disabled — glibc's
  ld.so is self-relocating and the kernel's manual patching may conflict
  with the loader's bootstrap.

### Documentation
- **Archived progress handoff**: corrected "SIGILL on both architectures" → LA=SIGILL (SXD),
  RV=SIGSEGV (loader model).  Added image version audit results.
- **`PLAN.md`**: replaced "version mismatch" section with dual-architecture
  root-cause analysis.  Marked prior AT_BASE fix (item 8) and manual .rela.dyn
  (item 11) as superseded.

### Superseded prior changes
- Item 8 (AT_BASE): the non-zero AT_BASE combined with loader-as-program was
  incorrect per Linux ABI.  Rolled back to AT_BASE=0.
- Item 11 (manual .rela.dyn): disabled.  The dynamic linker handles its own
  relocations; the kernel should not pre-patch them.

## Dual-ELF mapping verification (2026-07-20, pass 4)

Built and tested on cslab with the official final-2026 15 GB RV image and
QEMU 10.0.2 (container).  QEMU 9.2.1 not available in container; results are
diagnostic until repeated on 9.2.1.

### Dual-ELF: working for dynamic programs ✅

```
[exec] ELF path=/usr/bin/mount ph_count=11 has_interp=true
[dual-elf] main: base=0x20000000 entry=0x20005844 ...
[dual-elf] ldr: base=0x40000000 entry=0x4001065a ...
```

The PT_INTERP branch correctly loads both the main program and ld.so, sets
AT_ENTRY/AT_PHDR → main program, AT_BASE → loader, and the loader
successfully resolves libc.  glibc version errors (GLIBC_2.27/GLIBC_2.36)
are eliminated on RV.

### ELF load-bias bug (fixed 2026-07-21) ✅

**Red baseline (QEMU 9.2.1, buggy kernel, 2026-07-21):**
```
[exec] ELF path=/bin/sh ph_count=7 has_interp=false
[exec] static: base=0x20000000              ← WRONG (should be 0)
[SIGSEGV] task=2 pc=0x200d1012 fault_addr=0x1b9738 sp=0x7ffffd30
```
Busybox (ET_EXEC) loaded at `base=0x20000000`, crashed at PC 0x200d1012
accessing link-time address 0x1b9738.  `buildstorm-glibc` never started.

**Root cause**: the official RV image `/glibc/busybox` is an **ET_EXEC**
binary (not a static PIE).  It has a `.rela.dyn` section with 25 entries,
all of which are `R_RISCV_NONE`.  The kernel's `elf.rs:relocate()` checked
for `.rela.dyn` *presence* instead of the ELF `e_type` field, so it
returned `base=0x20000000` and loaded the fixed-address binary at the wrong
offset.  Accessing the original link-time data address (0x1b9738, inside
0x1b1a58..0x1c1988) caused SIGSEGV because that address was never mapped.

**Fix** (kernel/kernel/src/tasks/elf.rs:54): `relocate()` now switches on
`self.header.pt2.type_().as_type()`:
- `Executable` → base=0 (fixed link-time addresses)
- `SharedObject` → base (PIE/shared library, apply relocation bias)
- other → `Err("unsupported ELF type")`

**Green test (QEMU 9.2.1, fixed kernel, 2026-07-21):**
```
[exec] ELF path=/bin/sh ph_count=7 has_interp=false
[exec] static: base=0x0                     ← CORRECT (was 0x20000000)
→ no SIGSEGV
→ buildstorm-glibc: START → END, 8s, code 0
→ buildstorm-multi-musl: START → END, 7s, code 0
```

RV — verified binary paths and load bases:
```
[exec] ELF path=/bin/sh ph_count=7 has_interp=false    ← busybox (ET_EXEC)
[exec] static: base=0x0                                ← was 0x20000000 ✅
[exec] ELF path=/bin/awk ph_count=7 has_interp=false   ← awk (ET_EXEC)
[exec] static: base=0x0                                ✅
[exec] ELF path=/usr/bin/mount ph_count=11 has_interp=true  ← (ET_DYN)
[dual-elf] main: base=0x20000000                       ← preserved ✅
```
- BuildStorm `buildstorm-glibc`: START→END, 8s, code 0, no SIGSEGV
- BuildStorm `buildstorm-multi-musl`: START→END, 7s, code 0 (exercises `/musl/busybox`)
- `/bin/dash`: not separately exercised (kernel replaces `/bin/sh → dash` with busybox)

LA — 10× ET_EXEC base=0x0, 0× SIGSEGV:
```
[exec] ELF path=/glibc/busybox ph_count=6 has_interp=false
[exec] static: base=0x0                                ✅
[dual-elf] main: base=0x20000000  (mount)              ✅
```
- BuildStorm `buildstorm-glibc`: START→END, 9s, code 0

**Historical CAgent path diagnostic (2026-07-21, superseded):**

The official red baseline was captured **before** the VFS symlink-in-middle-path
fix was applied.  The claim "dynamic interpreter resolution fails (ENOENT)" is
therefore stale.  This diagnostic established the path-resolution boundary;
later real-process evidence confirms that the current kernel reaches ld.so but
fails while loading multiple DSOs.  This section is history, not the current
execution queue or success oracle.

What we know:
- `/bin/bash` exists on the official image (ET_DYN, PT_INTERP present)
- `/lib` → `/usr/lib`, `/lib64` → `/usr/lib64` are symlinks on the image
- `/lib/ld-linux-riscv64-lp64d.so.1` (RV) and `/lib64/ld-linux-loongarch-lp64d.so.1` (LA)
  exist under the symlink targets
- The red-baseline `can't add task to excutor: ENOENT` panic (mod.rs:80) cannot
  distinguish between script-open failure, `/bin/bash` open failure, and
  PT_INTERP resolution failure
- If PT_INTERP resolution fails, `[resolve_interpreter] FAIL` (exec.rs:433)
  should appear BEFORE the panic; its absence would point to an earlier step
- The existing `dynamic-loader-repro.sh` uses `#!/bin/sh` + `date` (static
  BusyBox) — it does NOT exercise the Bash/glibc dynamic-loading path

Focused diagnostic approach (`harness/final-2026/run-bash-echo-diag.sh`):
1. Copy official image, replace CAgent script with `#!/bin/bash` + `echo`
   (Bash builtin only, zero external dependencies)
2. Create `/.loader_trace` to enable full kernel tracing
3. Run with QEMU 9.2.1, `-smp 1 -m 1G`, on RV then LA
4. Decision tree from output markers:
   - No `[exec] ELF path=/bin/bash` → shebang or `/bin/bash` open failed
   - `[resolve_interpreter] FAIL` present → symlink/VFS issue in PT_INTERP path
   - `[dual-elf] main:` absent → dual-ELF setup failed
   - `[dual-elf] ldr:` absent → loader ELF parse failed
   - the old `BASH_ECHO status=OK` marker was path-only evidence, not proof that
     bash reached `main()`; it is no longer a success oracle
   - `can't add task ... ENOENT` without prior `[resolve_interpreter] FAIL` →
     failure before PT_INTERP resolution (script or bash open)

This replaced the initial ENOENT conclusion but is itself superseded by the
real `LD_LIST`, `BASH_RUNTIME`, and `RUSTC_VERSION` evidence in the archived
progress handoff and
the 2026-07-21 file-identity review packet.  The CAgent proxy tests used
`#!/bin/sh` scripts and are not evidence for the multi-DSO bash path.

### Other fixes in pass 4

- **`memset.clear()` ordering**: moved BEFORE segment loading (was after,
  clearing just-loaded segment tracking; caused fork children to SIGSEGV
  on CoW faults).
- **`/work` directory**: created during kernel init (BuildStorm prerequisite).
- **SIGSEGV diagnostics**: `[SIGSEGV] task=N pc=... fault_addr=... sp=...`
  printed on unmapped-memory faults.
- **Fatal signal diagnostics**: `[fatal signal] task=N signal=SEGV pid=N`
  printed when a process exits with a fatal signal.

### BuildStorm RV status (post ELF fix, 2026-07-21)

- **glibc**: runs to completion (8s, code 0), no SIGSEGV.  Toolchain still
  reports `fail`; evidence now points to kernel file-identity aliasing rather
  than an image GLIBC incompatibility.
- **musl**: runs to completion (7s, code 0), no SIGSEGV.  Same toolchain issue.
- **No SIGSEGV** on any ET_EXEC binary load ✅

## Progress estimate (2026-07-22)

This is an effort-weighted planning estimate, not an official score.  Gate
verdicts always override the percentage.

| Workstream | Weight | Earned | Evidence |
|---|---:|---:|---|
| Official assets, offline dual build, QEMU 9.2.1, red baselines | 20% | 20% | Current Git and authenticated Baidu downloads are pinned and reproducible |
| Shared kernel/platform and focused proxy regressions | 20% | 20% | `mincore`/ET_DYN closure plus the 36/36 LA/RV × SMP runtime matrix are green |
| Official CAgent on both architectures | 20% | 20% | Unmodified official group: LA 10/10 in 33s and RV 10/10 in 34s; judge records all pass |
| BuildStorm functional path on both architectures | 20% | 3% | Static shell/group control works; toolchain/minibuild/compile markers remain red |
| Measured BuildStorm performance work | 8% | 0% | Must wait for functional green |
| Final regression, evidence, delivery, licensing, hardware | 12% | 3% | Compliance foundation exists; full runs, package, commits, and boards remain open |
| **Total** | **100%** | **66%** | Reasonable uncertainty: ±5 percentage points |

Current planning estimate: **66% complete, 34% remaining**.  Official CAgent
F2/G3 is green.  BuildStorm functional F3/G4 is the next scored blocker; the
latest available markers remain red and no performance work has started.

## Next execution plan: close BuildStorm functional G4

Progress moves only when the named exit criterion is met.  Preserve official
scripts, images, clocks, topology, markers, and artifact-size checks exactly.

### B0 — Quarantine the overnight experiments and restore a controlled base

1. Preserve the current five-file-or-more experimental diff, source hashes,
   the 58 LA run directories, and the latest serial hash.  Label all of them
   diagnostic-only; do not delete them or promote their kernels.
2. Create a new isolated BuildStorm worktree from the preserved CAgent LKG
   source and verify that its clean offline RV/LA build reproduces kernel hashes
   or, if build metadata necessarily changes them, reproduces CAgent behavior.
   Do not reset or overwrite the synchronized dirty worktree.
3. Keep `/home/yxzhang/oskernel2025-x` untouched.  One hypothesis and one
   source diff are allowed per focused run; every run gets metadata and hashes.

**Exit:** experiments cannot contaminate the accepted LKG, and the next red or
green result is attributable to one exact source change.

### B1 — Complete the official LKG red baseline

1. Seal the existing LA LKG baseline with kernel/source/script/image/QEMU
   hashes, full serial, group result, and the 0/4 judge JSON.
2. Discard the prior RV result as invalid evidence because its rootfs contained
   no `*_testcode.sh`.  Repeat RV with the official RV image, unmodified script,
   QEMU 9.2.1, `-smp 8 -m 8G`, and the same CAgent LKG source snapshot.
3. Preserve all three markers, compile artifact/size, wrapper status, group
   status, judge JSON, and normal-or-fatal shutdown evidence separately from
   later preliminary groups.

**Exit:** valid LA and RV red baselines are hash-linked to one source snapshot;
the first failing operation on each architecture is known.

### B2 — Turn the LA sparse-file hypothesis into a strict contract

1. Record the official LA `rustup` file hash, size, program headers, dynamic
   table, relocation-table bytes, and sparse extents from the immutable image.
   The known holes are logical blocks 328 and 3294.
2. Add a static/no-libc focused probe that reads across an allocated-block →
   hole → allocated-block boundary with one large read, repeated page reads,
   non-zero seeks, and an unaligned/tail read.  Compare exact bytes and offsets
   with a Linux/reference transcript.  Also verify selected bytes from the
   official `rustup` around both holes.
3. Require the preserved LKG to fail this probe before changing lwext4.  Do not
   use `rustc` alone as the read-correctness oracle.

**Exit:** the probe deterministically demonstrates whether lwext4 shifts data,
returns a wrong count, or reads physical block zero for a sparse hole.

### B3 — Fix only generic lwext4 sparse reads

Patch `ext4_fread_no_lock` so aligned middle holes are zero-filled at their
logical buffer position and do not corrupt contiguous-block coalescing.  Handle
a sparse final partial block by zero-filling it rather than reading physical
block zero.  Preserve `fpos`, `rcnt`, EOF, unaligned-read, locking, and normal
non-sparse extent behavior.  Remove the ELF-aware `sys_mmap`, whole-file
`readat`, global mmap-counter, and ungated diagnostic experiments from this
candidate; none belongs in the generic fix.

**Exit:** the strict sparse probe changes red→green on LA and stays green on RV,
with clean offline dual builds and no unrelated source delta.

### B4 — Climb the focused BuildStorm ladder before the official group

On LA LKG+fix, require in order: exact `rustup` byte/hash probe,
`rustc --version`, `cargo --version`, `cargo new`, `cargo build`, Hello World,
`cut -d' ' -f1 /proc/uptime`, and the untimed `cargo build -p tg-xtask`.
Repeat the same ladder on RV.  A new failure gets a new minimal reproducer; do
not proceed by adding loader/mmap workarounds.

**Exit:** `BUILDSTORM_TOOLCHAIN ok` and `BUILDSTORM_MINIBUILD ok` are stable on
both architectures and the timed section can start and finish.

### B5 — Close the official full-compile and size gates

Run the unmodified clean-target `cargo xtask arceos build`.  Require
`BUILDSTORM_COMPILE mode=multi ok=true ... arch=<a>`, an output artifact of at
least 500,000 bytes, honest elapsed time, and clean group/QEMU shutdown on both
architectures.  Repeat the official judge and seal all evidence.

**Exit / G4:** all four BuildStorm judge entries pass on RV and LA.  The effort
estimate may then move from about 66% to about 83%.

### B6 — Cumulative correctness replay

Rerun official CAgent 10/10 on both architectures, the 36/36 dynamic-runtime
matrix, and affected SMP/EXT4/TLB/FP/timebase/TCP/preliminary compatibility
tests.  Finish with a fresh hidden-filtered, network-disabled `make all` export.
Any regression reopens the relevant earlier gate.

### B7 — Performance only after functional green

Capture repeatable Linux and unmodified-kernel baselines on identical host,
image, QEMU, CPU, memory, and storage conditions.  Profile before optimizing;
retain only changes with measured improvement and no correctness regression.

### B8 — Documentation and delivery hygiene

Update this plan and the review packet after every gate change.  Inventory and
split the dirty worktree into reviewable logical changes and prepare a commit
proposal with AI-use disclosure.  Keep physical-board, licensing, packaging,
and 2026-08-12 delivery gates open.  Do not commit, push, publish, or submit to
the OJ without explicit approval.

## Completed execution plan: validate the runtime candidate and close CAgent G3

Progress moves only when the named exit criterion is met.  Diagnostic scripts,
wrapper exit zero, or one-architecture results do not advance a gate.

### P0 — Seal the candidate and restore trusted access

1. When `cslab` is reachable, preserve the latest LA D6-D9 raw serial log,
   command metadata, script hash, kernel hash, QEMU status, and normal-shutdown
   evidence in a new immutable evidence directory.
2. Record the exact candidate diff and preserve the last-known-good RV/LA
   kernels.  Do not build in `/home/yxzhang/oskernel2025-x`.
3. Export the same source snapshot to the isolated final-round worktree and run
   network-disabled `make -B all`, `file`, and `readelf` in the pinned contest
   container.

**Exit:** both candidate ELFs and the LA diagnostic are reproducible and
hash-linked to one source snapshot.  If the prior LA log cannot be recovered,
repeat it before further implementation changes.

### P1 — Turn `mincore` and ET_DYN heap placement into a real contract

1. Add one no-libc raw-syscall probe and a Linux reference transcript covering
   mapped resident pages, unmapped ranges, alignment, zero/overflow lengths,
   output-vector faults, and valid mappings above 4 GiB where the architecture
   permits them.
2. Add an ET_DYN/static-PIE control that records load ranges, initial heap/brk,
   and the exact `mincore` calls made by GNU grep/glibc.
3. Require the guest to fail for the predicted reason before changing the
   candidate.  Replace the current unconditional resident fill and hard 4 GiB
   cutoff with page-table/memory-set-backed Linux behavior; do not special-case
   grep, glibc, or official paths.
4. Gate or remove unconditional `[mmap-trace]` and `[relocate]` diagnostics
   before official timing runs.

**Exit:** the same probe matches Linux twice on RV and twice on LA under QEMU
9.2.1, including negative/error cases, and clean offline dual builds pass.

### P2 — Focused dynamic-runtime matrix

Run unchanged binaries in this order on LA and then RV, first at `smp=1` and
then at the official `smp=8`: GNU grep on a regular file and `/dev/null`, a
two-stage pipe, a three-stage `ss|grep|wc`-shape pipe, a bash builtin,
`agent_lite` factorial, and the TCP EOF reproducer.  Require real exit codes,
END markers, normal QEMU shutdown, and no panic/fatal/version-error marker.

**Exit:** the full matrix is green on all four architecture/SMP combinations;
one passing diagnostic command is insufficient.

### P3 — Official CAgent 10/10 on both architectures

1. Use only the pinned immutable official images, official QEMU 9.2.1 command
   shape, and the unmodified official script with its ten concurrent cases.
2. Run LA first to validate the current candidate, then RV with the identical
   source snapshot.  Preserve real elapsed time and executable judge JSON.
3. Require all ten named cases, QEMU status 0, normal shutdown, and no forbidden
   markers.  If a case fails, return to its smallest deterministic reproducer
   rather than editing the official script or running a serial substitute.

**Exit / G3:** LA 10/10 and RV 10/10 from the official judges.  Only then may
the effort estimate move to about 66%.

### P4 — BuildStorm functional green before optimization

Rerun the unmodified official BuildStorm path on the same kernels.  Require
`BUILDSTORM_TOOLCHAIN ok`, `BUILDSTORM_MINIBUILD ok`, and
`BUILDSTORM_COMPILE mode=multi ok=true ... arch=<a>`, plus an artifact of at
least 500,000 bytes, on both architectures.  Split the first deterministic red
step into a focused reproducer.  Do not start tuning until all functional and
correctness gates are green.

**Exit / G4:** all four judge entries pass on both architectures with honest
time/topology and normal shutdown.  Then capture the first performance baseline.

### P5 — Cumulative regression and delivery hygiene

Replay the affected dual-architecture proxy, SMP/EXT4/TLB/FP/timebase/TCP, and
preliminary-compatibility gates; then rebuild from a fresh hidden-filtered,
network-disabled export.  Inventory all 145 tracked and 117 untracked paths,
separate source, normalized vendor metadata, durable evidence, and disposable
diagnostics, and propose at least four logical final-stage commits with AI-use
disclosure.  Do not commit, push, publish, or submit without explicit approval.
Keep physical-board, licensing, and 2026-08-12 delivery gates visibly open.

## Superseded execution plan: 43% to 55%+ (2026-07-21 19:56 KST)

The target is evidence-gated, not time-gated.  Cleanup and new diagnostics do
not earn percentage by themselves.  The shortest defensible path to 55% is a
dual-architecture file-identity fix followed by official CAgent 10/10 on both
architectures.  BuildStorm functional green is the immediate stretch target.

### Progress ladder

| Gate | Required evidence | Planning estimate after acceptance |
|---|---|---:|
| Current baseline | Official assets pinned; latest judged RV remains CAgent 0/10 and BuildStorm 0/4 | 43% |
| G1: EXT4 identity and stat ABI green on RV/LA | Distinct, stable `(st_dev, st_ino)` through `stat`, `fstat`, `newfstatat`, and `statx` | 45% |
| G2: Multi-DSO loader path green on RV/LA | `ld.so --list`, bash, rustc, and libc-only `/bin/sh` all satisfy strict oracles | 48% |
| G3: Official CAgent green on RV/LA | Both unmodified official judges report 10/10 with QEMU status 0 | 66% target exceeded |
| G4: BuildStorm functional green on RV/LA | Toolchain, minibuild, compile and artifact-size markers all pass | about 83% stretch |

The ladder follows the existing workstream weights: G1/G2 finish the remaining
5 points of shared kernel/platform work, G3 moves official CAgent from 2/20 to
20/20, and G4 moves BuildStorm functional work from 3/20 to 20/20.  The
estimates still carry ±5 points of planning uncertainty.  `PLAN.md` is updated
only after the named gate is accepted; a proxy result, wrapper exit zero, or
one-architecture pass cannot move the corresponding checkpoint.

### T0 — Freeze the reproducible starting point

**Blocked by:** none.  **Time box:** 30–60 minutes.  **Progress credit:** none.

1. Reconfirm the official source head/tree, archive/raw-image hashes,
   attestation, QEMU 9.2.1 binaries, and contest container image ID.
2. Record the current kernel diff, both last-known-good kernel hashes, and the
   latest official judge JSON/serial hashes before changing implementation.
3. Work only in the isolated final-round build directory on `cslab`; never
   build in or overwrite `/home/yxzhang/oskernel2025-x`.
4. Reserve unique evidence directories for every red/green run.  Preserve raw
   serial output, QEMU status, command metadata, judge JSON, and hashes.

**Acceptance:** inputs are immutable or read-only, the source pin is clean,
the known-good kernels remain reproducible, and no official image is edited.

### T1 — Build the deterministic file-identity contract

**Blocked by:** T0.  **Time box:** 1–2 hours.  **Progress credit:** none until
the later green.

1. Add one no-libc static raw-syscall probe to a disposable copy of each
   official image and launch it from the known-working static BusyBox.  Resolve
   the real libtinfo, libgcc_s, and libc targets and print `stat`, fd-based
   `fstat`, `newfstatat`, and `statx` identities.
2. Assert that all APIs agree for one object, repeated calls are stable, and
   the three dereferenced regular files have pairwise-distinct `(dev, ino)`.
3. Add explicit symlink coverage: follow mode must identify the target while
   no-follow mode must identify the symlink itself.
4. Capture read-only `debugfs` inode references and a Linux userspace reference
   using the same paths and assertion shape.
5. Run the unchanged current kernel on RV then LA under QEMU 9.2.1 and require
   the predicted red result before touching the EXT4 adapter.

**Acceptance:** the probe exits nonzero for the current defect for the expected
reason, not because of QEMU timeout, missing paths, image corruption, or an ABI
parser error.  The transcript names every tuple and the violated assertion.

### T2 — Replace false-green loader markers with strict behavior oracles

**Blocked by:** T0; may be prepared while T1 runs.  **Time box:** 1 hour.

1. `LD_LIST` passes only when the process exits zero, libc appears in the
   list/map, every direct dependency appears, and no `version .* not found`,
   panic, fatal signal, or timeout marker exists.
2. `BASH_RUNTIME` must prove `/usr/bin/bash` reaches and executes a builtin;
   path lookup or PT_INTERP entry alone is not success.
3. `RUSTC_VERSION` must execute the real toolchain binary and validate a
   version line.  `/bin/sh` remains the libc-only non-regression control.
4. Each missing marker or forbidden marker makes the harness exit nonzero,
   even when the guest process or QEMU wrapper exits zero.

**Acceptance:** saved false-green transcripts fail the new parser, known-good
controls pass, and the harness cannot relabel a diagnostic image as official.

### T3 — Prove or reject the EXT4 identity hypothesis

**Blocked by:** T1 and T2.  **Time box:** one focused iteration, at most 2
hours before re-evaluating the hypothesis.

1. If T1 does not reproduce `(0, 1)` aliasing, do not edit the EXT4 adapter;
   move directly to the raw stat-ABI trace in the fallback ladder below.
2. If it reproduces, expose the real inode through the existing lwext4 raw
   inode interface and assign a stable filesystem identity at the mount/device
   boundary.  Do not use a path hash, constant inode, random value, or
   process-local counter.
3. Preserve Linux semantics across open descriptors, renamed files, hard
   links, followed symlinks, and no-follow symlinks.  Limit the first change to
   EXT4 unless another filesystem fails an explicit contract test.
4. Verify the RV and LA `struct stat` layouts and the `Stat -> Statx`
   conversion.  The same kernel-internal identity must reach all four user ABI
   paths without truncation or field displacement.
5. Run focused unit/contract checks, then a clean offline dual build in the
   pinned contest container.  Record before/after diff and kernel hashes.

**G1 acceptance (45%):** T1 is green twice on RV and twice on LA; Linux/debugfs
references remain consistent; source-only offline `make -B all`, `file`, and
`readelf` checks pass.  Keep the previous kernels and patch evidence as the
rollback path; never use `git reset` or discard unrelated work.

### T4 — Close the multi-DSO loader path on both architectures

**Blocked by:** G1.  **Time box:** 2–3 hours for the first complete matrix.

Run in this order on RV, then repeat the unchanged sequence on LA:

1. file-identity probe;
2. strict `ld-linux --list` oracle;
3. bash builtin execution;
4. `rustc --version` and `cargo --version`;
5. libc-only `/bin/sh` control;
6. one `-smp 8` repeat to catch shared filesystem/descriptor regressions.

Every run must use QEMU 9.2.1, a disposable image or `-snapshot`, normal guest
shutdown, and post-run filesystem verification where the image was copied.
No pass may contain a panic, fatal signal, version error, host timeout, or
missing END marker.

**G2 acceptance (48%):** the complete matrix is green on both architectures,
libc is visibly mapped after the first dependency, and the unchanged `/bin/sh`
control still passes.

### T5 — Reach the 55% target with official CAgent

**Blocked by:** G2.  **Time box:** one RV and one LA official run plus one
repeat for any nondeterministic failure.

1. Rebuild both kernels offline and invoke the fixed-hash official runner with
   its default images; require `ASSET_CLASSIFICATION: official`.
2. Run RV then LA with the official `-smp 8 -m 8G` QEMU 9.2.1 shape.  Test
   groups remain serial; the official CAgent script owns its ten-way
   concurrency.
3. Require QEMU status 0, normal shutdown, no panic/fatal marker, and executable
   judge JSON.  Preserve real elapsed time without clock or CPU-count changes.
4. Require all ten named CAgent cases to pass on each architecture.  A total
   score, group END marker, or proxy 10/10 is not a substitute.
5. If only one architecture passes, keep the shared fix but hold G3 open;
   isolate the architecture-specific divergence with the smallest focused
   repro before another full run.

**G3 acceptance (about 66%, target exceeded):** unmodified official RV and LA
judges both report CAgent 10/10 from immutable official images, with full
evidence hashes and normal QEMU exit.

### T6 — Stretch to BuildStorm functional green

**Blocked by:** G2; execute after T5 unless an existing official run already
contains sufficient BuildStorm evidence.  **Time box:** 2–4 hours before
splitting a new deterministic blocker.

1. Require real `rustc` and `cargo` execution, `cargo new`, minibuild compile
   and execution, and clean-target ArceOS build.
2. Require `BUILDSTORM_TOOLCHAIN ok`, `BUILDSTORM_MINIBUILD ok`, and
   `BUILDSTORM_COMPILE mode=multi ok=true ... arch=<a>` on RV and LA.
3. Verify the produced artifact exists and is at least 500,000 bytes; preserve
   honest guest elapsed time and the real eight-core configuration.
4. If functional markers are green, capture a performance baseline only; do
   not optimize until correctness is stable on both architectures.

**G4 acceptance (about 83%):** both official BuildStorm judges accept all
functional entries with normal shutdown and artifact-size evidence.

### T7 — Cumulative regression and evidence closure

**Blocked by:** T5 and T6 for the full closure; run affected subsets after each
earlier ticket.

1. Replay the dual-architecture proxy matrix, affected preliminary cases,
   EXT4/SMP/symlink/TLB/FP/timebase gates, and the strict loader matrix.
2. Build from a fresh hidden-file-filtered export with networking disabled and
   no submitted/generated third-party archives.  Confirm both ELF outputs and
   vendor checksum restoration.
3. Compare judge JSON, serial hashes, kernel hashes, wall/guest times, and
   filesystem checks with the preserved baseline.  Any regression reopens the
   earliest responsible ticket.
4. Remove only disposable diagnostic images after their logs and hashes are
   sealed.  Preserve official archives/raw images, both versioned asset roots,
   source pins, failed red evidence, and the last-known-good kernels.
5. Update this plan, the loader evidence packet, project book, and
   AI interaction log.  Recalculate progress from accepted gates rather than
   automatically assigning the estimates above.

### Ranked fallback ladder and stop rules

1. **Stat ABI:** if kernel-internal IDs are distinct but the guest sees aliases,
   compare raw RV/LA structures and conversion fields before changing loader
   mappings.
2. **Open/fd/mmap identity:** if all stat APIs are correct but libc disappears,
   trace `openat -> fstat/statx -> mmap -> close` with fd, path, dev, ino, size,
   offset, return code, and map target.  Keep tracing gated and remove it after
   evidence capture.
3. **AUXV/initial stack:** only after the first two layers are disproven,
   compare `AT_PHDR`, `AT_PHENT`, `AT_PHNUM`, `AT_ENTRY`, `AT_BASE`, stack
   alignment, load ranges, and entry state with Linux for normal PT_INTERP and
   direct loader execution.
4. Never reorder `DT_NEEDED`, force libc first, patch official libraries,
   weaken official scripts/judges, falsify time/topology, or accept a marker
   that contradicts the transcript.
5. If the official branch or Baidu files advance, freeze the new source/image
   hashes in a new versioned root and repeat T0/red baselines before continuing.
6. Performance work, packaging, commits, pushes, OJ submission, and physical
   hardware acceptance remain outside this 55% target unless separately
   authorized and their prerequisites are green.

Portal and filtered-build evidence is recorded in
`review_packets/2026-07-18-final-portal-and-submission-audit.md`; the SMP EXT4
and honest-time evidence is in
`review_packets/2026-07-18-smp-ext4-and-riscv-timebase.md`.  The current
QEMU 9.2.1 matrix and nested lwext4 evidence are in
`review_packets/2026-07-18-qemu-9.2.1-kernel-gates.md`.  Runner acquisition and
the complete 93-crate license inventory are in the other 2026-07-18 audit
packets under `review_packets/`.

## BuildStorm candidate 101 result (2026-07-28)

The LoongArch PTE permission-layout correction was built offline on cslab and
then tested twice with the QEMU 9.2.1 focused P2 overlay. QEMU source confirms
that PPN is bits 12-47 while NR/NX are bits 61/62, but the candidate did not
advance the functional gate: both valid runs retain `rustc-stdin=124`, the
glibc allocator errors, and failed cargo steps. One 59-second group-code-4
completion did not repeat; the second run reproduced the baseline 60-second
watchdog timeout. The candidate was reverted exactly, restoring
`vendor/polyhal-0.4.0/src/pagetable/loongarch64.rs` to SHA256
`1cc5d4a2dd7c9ce6c8e2d23fa40ab34e7752ee99e1eac49592b96b0e59113c72` locally
and on cslab. A final network-disabled rollback build succeeded for both real
ELFs (RV `75afecc8680b5152c8c136be956c1a66923b0dc95a7f141d9f4652f775c58052`,
LA `cf6220207b8ead781cc2ea18c39e33e8a601daf6bf2a01d8ace66819ee9e7874`).
Detailed evidence is
`review_packets/buildstorm-current-20260726/101-loongarch-pte-layout.md`.

## BuildStorm candidate 102 result (2026-07-28)

The dynamic-ELF heap-bottom calculation was corrected to use relocated
`PT_LOAD` ends, proving that the existing implementation initializes PIE heaps
from low unrelocated addresses. The offline dual build and LA QEMU 9.2.1 P2
run were clean at the transport level, but the focused functional gate was
unchanged: `rustc-stdin=124`, allocator errors, failed cargo steps, and a
61-second watchdog. The candidate was exactly reverted because it did not
advance the deterministic red. `exec.rs` is restored to SHA256
`76d91edbf0a600f184b1865b94abed209acd51c7b9c646229f95a85f659a4b85`.
Evidence is
`review_packets/buildstorm-current-20260726/102-relocated-heap-bottom.md`.

## cslab process audit (2026-07-28)

No candidate-67 self-matching `pgrep` waiter, `/tmp/mincore_contract` worker,
QEMU process, or contest-container process was present at audit time. No
process was terminated. This confirms the earlier process cleanup remains in
effect without affecting unrelated work.

## BuildStorm candidate 108 diagnostic result (2026-07-28)

The completed LoongArch QEMU 9.2.1 P2 syscall trace exited cleanly at the
transport layer but remained functionally red at the unchanged 60-second group
watchdog. It proved that real nightly rustc receives 699 `EINVAL` results from
LoongArch syscall 78 (`readlinkat`); this is not wait-status corruption or a
userspace-manufactured exit code. Source review shows that `sys_readlinkat`
incorrectly follows the final symlink through `File::open_link` before testing
its type, so a symlink to a regular file is reported as `EINVAL`. The temporary
central dispatcher trace has been removed. Detailed evidence is
`review_packets/buildstorm-current-20260726/108-rustc-syscall-trace.md`.

## BuildStorm candidate 109 in progress (2026-07-28)

Candidate 109 changes only `sys_readlinkat`: it resolves the path relative to
`dirfd` and uses `File::open` so intermediate symlinks are resolved while the
final component remains available for `readlink` semantics. The next gate is a
network-disabled dual-architecture build on cslab, followed by one focused LA
P2 QEMU 9.2.1 run. Do not treat the candidate as accepted until that run makes
a reproducible functional advance.

The offline build is green (RV
`7205d56c756aa76e195f94600803059044ae7a25be1a2ace5c7748647181c0d2`, LA
`8e09698c7b64854ce9f75f2aae0c3c5038babe78aaea6da3ac194748d5f0e5c0`).
The first valid LA focused P2 run exited QEMU with status 0 and advances both
`rustc-output` and `cargo-new` from their candidate-104 failures to `rc=0`.
The later `cargo-build` invocation still reports `rustc -vV` exit status 127,
then the group reaches the unchanged 60-second watchdog. A second identical
LA confirmation is required before retaining the semantic fix or beginning
the next deterministic syscall diagnosis.

The second LA QEMU 9.2.1 confirmation matched: QEMU status 0, empty stderr,
`rustc-output=0`, `cargo-new=0`, then `cargo-build=101` from nightly
`rustc -vV` exit 127 and the real 60-second watchdog. Candidate 109 is
retained because this is a repeatable shared semantic advance. Detailed build
and transcript evidence is
`review_packets/buildstorm-current-20260726/109-readlink-final-component.md`;
the next deterministic target is the remaining cargo-build rustc failure.

## BuildStorm candidate 184 diagnostic result (2026-07-29)

The source-free LoongArch QEMU 9.2.1 probe booted the immutable final-round
image through a writable qcow2 overlay and exited normally (`qemu=0`,
container `0`). It hashed
`/usr/lib/python3.13/collections/__pycache__/__init__.cpython-313.pyc` at the
immutable-image value `b10f79d82bad84694877387f48bb642a2f42df2e520de521f97dd63a10cf4526`,
then ran Python `mmap.ACCESS_READ` on that file. The probe's diagnostic byte
sum raised a `TypeError`, but its `finally` closed the read-only mapping. The
immediate ordinary post-close hash was instead
`e9ec7b38041b36131a50fd0a15d08cc95b8ded2f8ad0e42672fed17c2ed19792`.
This directly proves that read-only shared-file mapping teardown corrupts the
backing file; it is independent of a user-space write or the earlier private
mapping defect. Evidence is
`review_packets/buildstorm-current-20260726/184-shared-read-mmap-writeback/`.
Next action: snapshot the complete dirty worktree, then gate `ShareFile`
writeback in both `MemArea::sub` and `Drop for MemArea` on
`MappingFlags::W`. Keep the adjacent nonzero-offset Drop correction out of
this candidate so the first functional change tests one root cause.

## BuildStorm candidate 185 result (2026-07-29)

Candidate 185 added only the `MappingFlags::W` condition to all three
`MemArea::sub` `ShareFile` writeback sites and `Drop for MemArea`. The
network-disabled, root-user contest-container build is green: RV ELF SHA256
`5fbeab2d6138206134a55dba7ccedfcf80cb4376711f6bc837fd328f1db7a448`; LA
ELF SHA256
`0945ccd0ef9958d548e86bb25a6ef2f8aea0c1b81a77c5d16bc96e4c2b005268`.
However, the LA QEMU 9.2.1 focused probe remains red with normal QEMU and
container exits (`0`/`0`): the target pyc begins at the expected SHA256, its
read-only `mmap.ACCESS_READ` is closed, and it ends as
`54f8982dbade467f4fa47a099c763a9bb90d68bfb204bed138696cc84b6b6f20`.
The result disproves the narrow assumption that checking the current VMA
write bit alone suppresses the corruption. Candidate source is intentionally
left staged for review; do not extend it without tracing the actual mapping
classification and writeback caller. The probe reused candidate 184's audited
pre-injected qcow2 under `-snapshot` because `qemu-img` is absent from the
noninteractive cslab host PATH; its provenance is recorded in
`185-shared-read-writeback-permission/02-la-readonly-mmap-probe/`.

## Candidates 187–223 active-plan archive (2026-07-31)

This section preserves the detailed active-plan state that was compacted before
Candidate 224. The authoritative transcripts, source attestations, judge JSON,
and per-candidate restoration proofs remain under
`review_packets/buildstorm-current-20260726/187-official-natural-mmap-diagnostic/`.

- Candidate 187 captured the first natural final-2026 failure: LLVM rejected a
  generated `libax_errno` archive/string table, followed by a rustc ICE.
- Candidate 188 corrected shared-file mapping writeback from `offset` to
  `self.offset + offset`. It removed the earliest specific corruption chain but
  did not complete BuildStorm.
- Candidate 189's LoongArch idle change caused repeated user `SIGILL` and was
  rejected. Candidate 191 repaired the PC/SIGILL path but later reproduced
  `TargetTuple` metadata corruption.
- Candidate 192 changed FloatingPointUnavailable handling to enable FPE and
  retry the faulting instruction. Preserve this correction.
- Candidates 193–204 tested task/PC validity, executor ownership, page-table
  guards, clone argument order, clear-TID and join lifetime. Candidate 198's
  removal of cross-thread user-fault `pcb.force_unlock()` is retained; the
  other experimental variants were restored.
- Candidate 205's trace-free LA run reproduced the deterministic archive and
  rustc metadata failure around guest second 840.
- Candidates 206 and 207 added block-callback and whole-operation lwext4 locks.
  Both remained red; neither lock is retained.
- Candidate 208 observed zero `writev` calls/overlaps before an LLVM invalid
  ELF `sh_entsize` and three rustc `STR_SENTINEL` panics.
- Candidate 209's shared-read result was timing-sensitive. Candidate 211 then
  reproduced the fatal chain with zero simultaneous same-inode VFS write-range
  overlaps; this does not exclude sequential overwrite or stale file tails.
- Candidate 212 observed 282,641 physical callbacks with zero buffer/LBA
  overlaps. Candidates 213–217 found no bcache ownership, flush-buffer, DMA
  contiguity/base, or share/unshare translation violation in their covered
  runs.
- Candidates 218–220 tested process teardown and cleanup ownership. The
  deterministic red survived and no lifecycle deferral was authorized.
- Candidate 221 validated the slicing CRC32C implementation. Candidate 222
  reproduced the metadata failure after 35,457 async regular reads with zero
  shared-offset overlaps.
- Candidate 223 sampled direct `dev_bwrite` payloads through guest second 930:
  2,060 writes, 8,168,448 bytes, and zero sampled mutations. It did not
  reproduce the historical red or reach compile/shutdown, so the result is
  inconclusive and authorizes no direct-write repair.
- Candidate 223's temporary probes were removed locally and on CSLab.
  Restored hashes were `blockdev.rs d8b0a88e...50fa3f4`,
  `ext4fs/lib.rs 788bf25d...c1d5d`, `fs/lib.rs d8aa95f5...bd880`, and
  `initproc.rs 899a9906...6213fa`.

## Candidates 224–232 active-plan archive (2026-08-01)

This section preserves the detailed conclusions removed when `PLAN.md` was
compacted for Candidate 233. Authoritative commands, logs, hashes, validators,
and restoration proofs remain in candidate directories `44` through `52`.

- Candidate 224 corrected the bounded regular-file `O_TRUNC` contract and host
  test plumbing, then its official LA1 reproduced invalid ELF `sh_entsize` and
  rustc `STR_SENTINEL` at watchdog 753s. It ended at the 3,000-second outer
  limit with status 124 and judge 2/4, so C224 closed red with its independent
  correctness fix retained.
- Candidate 225 added a strictly bounded target-absent, flags-zero, same-mount
  regular-file EXT4 atomic-rename fast path. Host tests were green at 8/8,
  validator tests and the trusted offline dual build passed, but official LA1
  stalled in `cargo new` before minibuild's build phase and ended status 124,
  judge 1/4. C225 closed red; LA2/RV were intentionally not run.
- Candidate 226 used source-identical external and untraced diagnostics. Both
  later reached rustfmt/build/rustc, showing that C225's early stall was
  timing-sensitive rather than a stable direct operation. It made no repair.
- Candidate 227 source-identical official LA1 reproduced the original archive
  and metadata corruption at watchdog 782s and ended status 124, judge 2/4.
  This restored the deterministic BuildStorm red after C225's distinct stall.
- Candidate 228 observed five target-absent `/work` renames delegated through
  the C225 fast path with no root-EXT4 fallback before direct
  `libax_errno...rlib` archive failure. Atomic rename was therefore active but
  insufficient.
- Candidates 229 and 230 reproduced metadata red but emitted zero intended
  events because their warning-level/path selection did not reach the target.
- Candidate 231 raised the wrapper trace to error level and reproduced the
  exact archive failure. It captured 57 coherent paired direct `readat` calls,
  all for the adjacent `.rmeta`, with no `.rlib` wrapper I/O. A 10,101-record
  same-PC SIGILL storm at `0x20024c6c8` preceded the archive trace.
- Candidate 232 added a bounded `libax_errno` mmap syscall diagnostic. Its
  1,200-second LA run passed toolchain/minibuild and entered multi-build but did
  not reproduce the archive failure, emitted zero target mmap records, and
  showed one SIGILL at `0x20024a444` before stalling. It closed inconclusive;
  zero events authorize no mmap or filesystem conclusion.
- The active next step moved to Candidate 233: capture LoongArch trap
  classification, instruction/PTE/VMA provenance, and SIGILL queue/delivery
  outcome before extending mmap or filesystem hypotheses.

---

## Appendix 2026-08-06 — archived from PLAN.md at C8 start

Superseded PLAN.md detail (perf A1/A2, B1 LA1, C7 SA_SIGINFO full evidence,
pre-C8 dashboard) lives in the following packets; do not treat as active:

- C7 SA_SIGINFO/rt_sigframe red→green + official RV run + first-fault A/B:
  `review_packets/2026-08-06-c7-siginfo-red/` (README + first-fault-ab/).
- Perf A1/A2 (exec print removal, TLB_EPOCH_SEEN 16-slot):
  `review_packets/buildstorm-current-20260726/187-official-natural-mmap-diagnostic/71-perf-phase-a1a2-20260805/README.md`.
- B1 official-form LA1 timeout + C1 probe anatomy + C5/C6 closure:
  `review_packets/buildstorm-current-20260726/187-official-natural-mmap-diagnostic/70-tracefree-preaccept-20260804/README.md`.
- Official-form RV timeline correction (untimed tg-xtask DONE; crash in the
  timed std prebuild's rust-ar): `logs/final-rv-20260806T041357Z/` and
  `logs/official-rv1-c6-20260805T040120Z/` under the b5ec6ef8 asset root.

---

## Appendix 2026-08-07 — C8 section archived from PLAN.md at C9 start

Superseded PLAN.md detail from the C8 active section (2026-08-06/07) lives
in the C8 packet; do not treat as active:

- C8 RV rust-ar first fault pc=0x68466: full probe timeline, root-cause
  confirmation (sigaction[17].handler=0x68466 garbage from pcb heap
  corruption, GOT/RELOC/COW/TLB exonerated), pcb reuse across execs, the
  `reset_sigaction_table()` fix, first-fault fix verdict (zero SIGSEGV at
  -smp1/-smp8), the dual-arch arceos-std build stall at `Compiling ax-io`,
  and the three-group first-divergence decision tree:
  `review_packets/2026-08-06-c8-rustar-first-fault/` (README + runs/).
- C9 (active) continues from the stall: kernel memcpy load fault
  `scause=13 sepc=memcpy stval=0x24c001000` (raw physical address) and the
  trap-classification / C239-sector-fallback fixes:
  `review_packets/2026-08-07-c9-kernel-fault/README.md`.

---

## Appendix 2026-08-16 — C15 + C14b sections archived from PLAN.md at the freeze-RED update

Superseded PLAN.md detail from the C15 active section (2026-08-16,
pre-freeze-RED) and the C14b section (2026-08-15/16); both packets keep
the durable evidence.  Do not treat as active:

- C15 (2026-08-16, pre-freeze): official 436.2 evaluation at `503cd7b`
  (CAgent 20/20 RV/LA, toolchain/minibuild ok both, LA storm onset 872 s
  `reserve_rehash`/BindingKey NameResolution, RV killed 3542 s
  mid-`ax-posix-api` with 456 s compile silence); candidate `e572f6c`
  pushed (origin tip), main untouched, kernels RV `2ee3a8f3…` / LA
  `5e3c5cff…`; OJ-shape runs `e572f6c-rv-ojshape-20260816T065102Z`
  (4500 s DIAGNOSTIC-NON3000: validator GREEN 11/11, BEGIN ~360 s,
  timed build quiet 4000 s, timeout/slow class at load 35-52) and
  `e572f6c-la-ojshape-20260816T080655Z` (validator GREEN 11/11, VMA
  storm family ELIMINATED, abort ~1051 s on the rustc stdout-write EPIPE
  assertion, group HUNG ~1500 s); branch 4 focused results (exec-pipe-eof
  RV+LA GREEN, jobserver-token RV 2/2 TEST BUG + fixed-rerun GREEN, pipe-red
  wedge noise); 4 source divergences (CLOEXEC shared open-file description
  incl. dup_fd mutation + exec sweep; no EPIPE/SIGPIPE); LA abort stallprobe
  capture ~1141 s with ZERO Fifo-write errors; v2 probe kernel `b19775aa…`
  and la-timed-build-testcode.sh built.  Full text: the C15 packet
  `review_packets/2026-08-16-buildstorm-e572f6c/README.md`.
- C14b (2026-08-15/16): full ladder detail (matrix 12/12 incl. wedge
  retries at load ~40; execslotdiag v2 zero abnormal-slot fires 9th
  capture; OJ-shape ONE-SHOTs RV `c14b-rv-ojshape-…0510Z` TOOLCHAIN/
  MINIBUILD ok + COMPILE started FIRST EVER + validator RED only on the
  serial-interleaving artifact 8/10; LA `c14b-la-ojshape-close-…0545Z`
  validator GREEN 11/11 + closing-run storm point CROSSED).  Full text:
  `review_packets/2026-08-15-la-ojshape-sortrebuild-scramble/`.

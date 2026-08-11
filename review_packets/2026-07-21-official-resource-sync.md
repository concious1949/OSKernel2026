# Official final-2026 resource synchronization

Date: 2026-07-21 (Asia/Seoul)

## Scope and verdict

The current public Git source and authenticated RV/LA image bytes are
synchronized into a new isolated `cslab` asset root.  Source, known-byte, and
fresh authenticated-download verification are complete.  The runner can now
classify the fixed default images as `official`; judge results remain red and
are a separate acceptance gate.

No official test, judge, archive, or raw image was modified.  No commit, push,
OJ submission, or board-status change was performed.

## Public source pin

- Repository: `https://github.com/oscomp/testsuits-for-oskernel`
- Branch: `final-2026`
- Commit: `d69becb811573aa789a788e2940fa5ed8f9388f3`
- Tree: `5c237314229ba4810eb2b04714b26d79110be92b`
- Isolated root:
  `/home/yxzhang/oskernel-final-2026-official-assets/d69becb8`
- Source status: clean, detached at the exact commit above

A fresh `git ls-remote` on 2026-07-21 still returned `d69becb8` for
`refs/heads/final-2026`.  Relative to `6852e65d`, only two files changed:

| File | Effective change |
|---|---|
| `scripts/cagent_testcode.sh` | Track ten test PIDs, wait only for them, then stop the server |
| `scripts/buildstorm_testcode.sh` | Add `arch=$AXARCH` to every compile result |

The old verifier was run against the new source first and failed with the
expected pin mismatch.  Its log is
`d69becb8/logs/pre-update-verifier-red.log`, SHA256
`8f1584d3cc6c076bd96ccca1dad26c8d2569153efd6814933a6ee3a369f9ba70`.

## Known image bytes

The archives were copied from the preserved `6852e65d` root into the new root
without hard links.  The old and new inode numbers differ, and both roots
remain present.

| Architecture | Archive bytes | Archive SHA256 | Raw bytes | Raw SHA256 |
|---|---:|---|---:|---|
| RV64 | 1,360,145,887 | `33941fbfd53e11a1c9e9f72dfafcc27641c9db445c9b48020a9e56e1539d4a8f` | 15,032,385,536 | `c03c6091eb1c400d4c1f400130d11810b00e18811d4e5c201e7f75802dfafde0` |
| LA64 | 1,346,224,600 | `cc175200c62f1c6a8b5084c02bf1de6d2b40431ce5c0138fddfe4c71714b23fd` | 15,032,385,536 | `15b2cef4af8fcb0ba9ec44fdbe41973ee180b699454b57c630fdcfb5e6dfa550` |

At `2026-07-21T09:02:29Z`, the strengthened verifier completed with exit 0.
Both gzip streams passed integrity checks; both raw images passed fixed size,
SHA256, file-type, and all five read-only `e2fsck -fn` phases.  Archives are
mode `0400`, raw images are mode `0444`.

- Manifest: `d69becb8/manifests/known-assets-verified.txt`, SHA256
  `e56dc140b33b11b67fd83d92127e3d8625f7fedf311adf8450e1143fa9b10848`
- Log: `d69becb8/logs/known-assets-verifier-20260721T0908Z.log`, SHA256
  `d756c706f47c0df9dd96ff55680372e4d8d6ad63f279ef5677629c6fc41ebb14`

## Image/source mismatch

Read-only `debugfs` inspection produced the same result on RV and LA:

- Embedded CAgent script SHA256:
  `3850738142db1478fda6c8cfe38d09828e0f6c5bea76ed46483b9be8ba989a26`
- Embedded CAgent `TEST_PIDS` occurrences: `0`
- Embedded BuildStorm script SHA256:
  `5bfbaa5bd99bec595ccd980fff0ebc002d42c0ce0a7e28af266f0ddad69b7189`
- Embedded BuildStorm `arch=$AXARCH` occurrences: `4`

Therefore the known images already contain the new BuildStorm result field but
not the new CAgent targeted-wait fix.  The repository must not inject or
rewrite scripts in official raw images to manufacture parity.

## Acceptance boundary

`verify-official-assets.sh` now writes `known-assets-verified.txt` atomically
and states that it proves known bytes, not current-share freshness.  Missing
raw images are verified before the final name is installed.

`run-official-final.sh` now directly checks the architecture-specific raw-image
SHA256, confines evidence paths, and requires a separate
`current-share-attested.txt`.  Without it, the run metadata says
`OFFICIAL_RUN_KIND=provisional`.  Custom roots or images require the diagnostic
flag and can never inherit the official classification.

The final review also closed a symlink escape in `LOG_ROOT`: its existing
directory and the asset log root are now resolved with `realpath` before any
evidence directory is created.  The regression probe
`test-run-official-final-paths.sh` failed against the old check and passes with
the hardened boundary.  This protects against stale or accidental symlink
configuration under the repository's single-writer `cslab` model.  It does not
claim to resist a malicious process running concurrently as the same Unix user,
which could replace owner-writable paths after validation.

The finalized runner is byte-identical locally and at
`d69becb8/work/harness/run-official-final.sh`, SHA256
`1844b9a63949502dd5caadeb490952c4e7ff9431958919099ba1d1020fe4f413`.
It passes `bash -n`; a final default-RV classification probe printed
`ASSET_CLASSIFICATION: official` and then exited 1 at an intentionally missing
QEMU path, so no QEMU process started.

The superseded `official-assets-verified.txt` remains in the isolated root as
historical evidence, but the runner no longer reads it.

A default-RV red probe used the real fixed-hash image plus an honest candidate
attestation and failed before QEMU with
`current-share attestation lacks RV fs_id`.  This proved the former schema
required metadata that had not been freshly observed.

The corrected schema validates the authenticated UI observation, exact share
URL/folder, complete fresh-download archive hashes, the byte-identical raw
hash basis, and labels the older API file IDs as previous inventory.  The
unchanged green probe then printed `ASSET_CLASSIFICATION: official` and stopped
at the intentionally missing QEMU path with status 1.  No QEMU run occurred.

## Authenticated share parity

The last successful Baidu inventory, captured on 2026-07-19, reported:

| File | Bytes | fs_id |
|---|---:|---:|
| `sdcard-rv-pub.img.gz` | 1,360,145,887 | 922498973463434 |
| `sdcard-la-pub.img.gz` | 1,346,224,600 | 194573041106573 |

On 2026-07-21 the user opened the same repository-linked share in an
authenticated Baidu session and observed the latest modification date as
2026-07-19.  Fresh downloads landed under local `2026OSImage-Pub/`.  Both
filenames and sizes matched, both passed `gzip -t`, and full SHA256 matched the
verified `cslab` archives exactly:

| File | Fresh-download SHA256 |
|---|---|
| `sdcard-rv-pub.img.gz` | `33941fbfd53e11a1c9e9f72dfafcc27641c9db445c9b48020a9e56e1539d4a8f` |
| `sdcard-la-pub.img.gz` | `cc175200c62f1c6a8b5084c02bf1de6d2b40431ce5c0138fddfe4c71714b23fd` |

Because the compressed byte streams are identical, the previously verified
decompression and raw-image hashes apply without creating another 30 GiB
local copy.  The resulting read-only `cslab` attestation is:

```text
attestation_status=current-share-byte-parity-confirmed
attested_utc=2026-07-21T09:45:03Z
source_head=d69becb811573aa789a788e2940fa5ed8f9388f3
share_url=https://pan.baidu.com/s/1zTb2NPCp9HE_l_M-3-oczg?pwd=kyva
share_folder=2026OSImage-Pub
share_modified_date_observed=2026-07-19
share_observation_source=user-authenticated-baidu-pan-ui
evidence_method=fresh-authenticated-download-sha256
raw_hash_basis=verified-cslab-decompression-of-byte-identical-archive
rv_filename=sdcard-rv-pub.img.gz
la_filename=sdcard-la-pub.img.gz
rv_size=1360145887
la_size=1346224600
rv_archive_sha256=33941fbfd53e11a1c9e9f72dfafcc27641c9db445c9b48020a9e56e1539d4a8f
la_archive_sha256=cc175200c62f1c6a8b5084c02bf1de6d2b40431ce5c0138fddfe4c71714b23fd
rv_raw_sha256=c03c6091eb1c400d4c1f400130d11810b00e18811d4e5c201e7f75802dfafde0
la_raw_sha256=15b2cef4af8fcb0ba9ec44fdbe41973ee180b699454b57c630fdcfb5e6dfa550
previous_inventory_date=2026-07-19
rv_previous_fs_id=922498973463434
la_previous_fs_id=194573041106573
```

Attestation path:
`d69becb8/manifests/current-share-attested.txt`; SHA256
`0d741f8309fbe94ef37b966f808270304cd9f2028dc203d46726220d40bf4d17`.
After the remote attestation and final preservation checks passed, the two
byte-identical local downloads were unlinked and the empty local
`2026OSImage-Pub/` directory was removed.  A fresh read-only `mypc` SSH check
timed out; its last verified state remains the 2026-07-19 absence recorded in
`PLAN.md`, and the directory remains excluded from Mutagen synchronization.

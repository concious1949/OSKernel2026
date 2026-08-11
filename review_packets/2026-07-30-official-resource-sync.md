# final-2026 official resource refresh — 2026-07-30

## Outcome

The official source and both replacement reference images were refreshed into
a new isolated asset generation without overwriting the prior `1eac61d3`,
`d69becb8`, or `6852e65d` roots.

- Official source HEAD:
  `b5ec6ef8497e1818cbdec3b54bb722f036e57972`
- Official source tree:
  `48bf203392eff13d85e7ad51674be4e615c4c2f1`
- CSLab asset root:
  `/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8`
- Clean source mirrors:
  - `mypc:/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8/source`
  - `cslab:/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8/source`

Relative to `1eac61d3`, the source changes only
`judge/judge_buildstorm-glibc.py`. The new judge SHA256 is
`f9bc3c5c640217947775759b5b02aa4ceedfa76728d25d4f06d94ef5bc9d64dd`;
it uses timed-build-only Linux baselines of 1616.09 seconds for RV and 1985.21
seconds for LA. The official BuildStorm and CAgent guest scripts remain
byte-identical to the previous pin.

## Replacement image identity

The user downloaded the two files displayed by the official public share on
2026-07-29 at 18:47/18:48 CST. The browser listing exposed names, rounded
sizes, and modification times but not public `fs_id` values. Exact identity is
therefore based on the user-provided downloads, complete archive hashes, and
independently repeated decompression checks; no unavailable `fs_id` was
invented.

| Arch | Archive bytes | Archive SHA256 | Raw bytes | Raw SHA256 |
| --- | ---: | --- | ---: | --- |
| RV | 2,138,539,618 | `cba87f43ae569bcf2b8e4614f75cec1bf51bedb2804626fe466fcce3861df6f1` | 15,032,385,536 | `d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c` |
| LA | 2,156,749,715 | `2c411447274fbd83505d2fac505a5d9e8ed8ff3bdfc3d2d6cbdb8f61ff7d90d2` | 15,032,385,536 | `d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5` |

Both archives passed `gzip -t` on the Mac, mypc relay, and CSLab. The Mac
also streamed each decompression without creating a raw local image and
obtained the raw sizes and hashes above. CSLab then generated each raw image
through a `.partial` path, repeated exact size and SHA256 checks, and renamed
it atomically only after verification.

The final CSLab archives are mode `0400`; raw images and manifests are mode
`0444`. No `.partial` or temporary `tg-xtask` extraction remains. The
generation occupies 33 GiB and left 139 GiB free on the CSLab filesystem at
the final audit.

## Prebuilt tg-xtask proof

Read-only `debugfs` extraction proves that the announced prebuilt helper is
present in both immutable images at:

`/work/tgoskits/target/debug/tg-xtask`

| Arch | Bytes | SHA256 | File identity |
| --- | ---: | --- | --- |
| RV | 277,827,240 | `83a258aaf650a53af87c3755ec2dda55789c5320d9809ef8463878ab2a51b063` | RISC-V ELF, interpreter `/lib/ld-linux-riscv64-lp64d.so.1` |
| LA | 280,919,472 | `bbb78e8c453224c2966714f2bfbc412da9dd814d7121da7b539cb75b1cca0140` | LoongArch ELF, interpreter `/lib64/ld-linux-loongarch-lp64d.so.1` |

`verify-official-assets.sh --decompress` now enforces these sizes and hashes
in addition to source, archive, raw-image, and EXT4 checks.

## Read-only EXT4 result

Both images completed all five `e2fsck -fn` stages. Both also carry the
official package's `needs journal recovery` state and report free-block and
free-inode counter differences when journal replay is deliberately skipped by
the read-only check. No repair or writable mount was performed. QEMU runs
must continue to use the immutable raw image read-only through `-snapshot`.

## Endpoint and harness state

- Mac and mypc working-tree copies of the updated harness, guidance, plan, and
  evidence are byte-identical through Mutagen Two Way Safe.
- The selected files were checksum-copied from mypc to
  `cslab:/home/yxzhang/oskernel-buildstorm-current`; the post-copy checksum
  dry-run is empty.
- mypc keeps the clean official source and small manifests, not raw images or
  long-lived archive copies.
- The archives and raw images live only in the isolated CSLab asset root.
- After the CSLab end-to-end verification passed, the two Mac downloads were
  deleted as requested, Mutagen removed their incidental mypc working-tree
  copies, and the explicit mypc relay directory was removed. All three
  locations were checked for absence afterward.
- The pinned contest image remains
  `sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac`.
- Both QEMU binaries report version 9.2.1 inside that network-disabled image.
- Manifest SHA256 values:
  - `known-assets-verified.txt`:
    `c65909e7154aa45b228e41612e9cff878dca72ac010dab443910c62de4bb3b60`
  - `current-share-attested.txt`:
    `970b70c1df5b43351059db2422cb670885efe5c8dd9863fe42943f6edd5663c1`

This operation did not build or run a candidate kernel and makes no new
BuildStorm or CAgent pass claim. The replacement images are a new source-free
test variable; the current candidate-185 mmap/writeback red remains separate.

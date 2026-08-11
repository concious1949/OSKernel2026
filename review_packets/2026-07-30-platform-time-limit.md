# final-2026 evaluation-platform rule audit — 2026-07-30

## Organizer notice

The user provided a screenshot of the final-round organizer group at
approximately 2026-07-30 12:16 KST. The notice says:

1. the evaluation baseline has been adjusted;
2. the evaluation total time has been changed to 3,000 seconds;
3. questions may be reported to the organizers.

This is treated as an authoritative evaluation-platform rule update. It is not
treated as proof of a new Git commit or another reference-image replacement.

## Repository and resource audit

A fresh read-only query on 2026-07-30 12:38 KST returned:

```text
b5ec6ef8497e1818cbdec3b54bb722f036e57972 refs/heads/final-2026
```

The isolated CSLab source at
`/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8/source` is clean at
that exact commit. No build or QEMU process was active during the audit.

The repository already contains the adjusted timed-build-only BuildStorm
baselines:

- RISC-V64: 1,616.09 seconds
- LoongArch64: 1,985.21 seconds

No repository file states a 3,000-second total evaluation limit. The unchanged
official guest script still wraps its long `cargo xtask` command with a
14,400-second timeout. That is an inner guest-side safety bound, not the
evaluation platform's newly announced outer total limit. The shorter
3,000-second platform limit is controlling.

There is no new source revision after `b5ec6ef8` and no evidence of a second
image generation after the replacement archives verified on 2026-07-30.
Therefore the already pinned source, archive, raw-image, and prebuilt
`tg-xtask` hashes remain current. No duplicate resource copy was made.

## Runner correction

`harness/final-2026/run-official-final.sh` now:

- defaults its outer host timeout to exactly 3,000 seconds;
- records `OFFICIAL_PLATFORM_TOTAL_TIMEOUT_SECONDS=3000`;
- records the actual `OFFICIAL_HOST_TIMEOUT_SECONDS`;
- rejects non-positive or non-integer timeout values;
- rejects any non-3,000-second timeout unless
  `ALLOW_DIAGNOSTIC_TIMEOUT=1` is explicitly set;
- classifies an allowed custom-timeout run as diagnostic, never official.

This update changes only the harness classification and outer bound. It does
not alter the official guest scripts, judges, images, QEMU topology, kernel
source, clocks, result markers, or measured benchmark time.

## Validation and endpoint state

- `bash -n harness/final-2026/run-official-final.sh` passes on the Mac and
  CSLab copies.
- With a deliberately missing kernel, the default path advances to the normal
  kernel-existence check, proving that the 3,000-second default is accepted.
- A 3,001-second value without `ALLOW_DIAGNOSTIC_TIMEOUT=1` stops immediately
  at the custom-timeout guard.
- The same 3,001-second value with the diagnostic opt-in advances to the
  normal kernel-existence check.
- Mac, mypc, and CSLab copies of the runner are byte-identical at SHA256
  `1010f1f5211769f8de25f37c4762a567b8b957a8f01f27549892b664935bfdfe`.
- The selected Mac-to-mypc Mutagen synchronization completed, the four
  selected files were checksum-copied to the isolated CSLab worktree, and the
  post-copy checksum dry-run was empty.
- The two downloaded archives and all raw images remain absent from the Mac
  worktree and mypc. The immutable archives and raw images remain only in the
  isolated CSLab `b5ec6ef8` asset root.

No candidate kernel was built or run as part of this audit.

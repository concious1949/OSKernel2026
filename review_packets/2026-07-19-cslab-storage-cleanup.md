# cslab storage audit and bounded cleanup

Date: 2026-07-19 (Asia/Seoul)

## Scope

This packet records a user-authorized cleanup of reproducible remote test
images.  It does not change kernel source, official tests, judges, result
markers, clocks, or accepted test status.

The deletion boundary was exactly:

```text
/home/yxzhang/oskernel-artifacts/**/*.img
```

The command did not follow symlinks or cross filesystems.  It required the
resolved root to equal `/home/yxzhang/oskernel-artifacts`, required exactly
237 matching regular files before deletion, and required zero afterward.
The sorted pre-deletion path/size/mtime stream had SHA256:

```text
08839defb221743c921edc6b59807597515c2102ba43412f5635a365ffb6cd94
```

All non-image files under the old artifact root were retained, including
logs, summaries, source snapshots, and its registered Git worktree.  Ten
stopped `oskernel-prelim-*` containers with 0-byte writable layers were also
removed.  The superseded Docker image
`oskernel-final-filtered-check:20260718` (`e56140872932`) was removed; the
pinned contest image and the accepted current filtered-build image remain.

## Capacity result

| Metric | Before | After |
|---|---:|---:|
| Root filesystem used | 93% | 54% |
| Root filesystem available | 122 GiB | 785 GiB |
| `/home/yxzhang` allocated size | 859 GiB | 197 GiB |
| Old `oskernel-artifacts` allocated size | 665 GiB | 1.5 GiB |
| Old artifact `*.img` count | 237 | 0 |

The 237 files had 910,516,289,536 logical bytes; sparse allocation explains
why the logical total exceeds the allocated space reclaimed.

## Preserved authoritative assets

Fresh post-cleanup SHA256 checks matched the pinned records:

| Asset | SHA256 |
|---|---|
| Official RV archive | `33941fbfd53e11a1c9e9f72dfafcc27641c9db445c9b48020a9e56e1539d4a8f` |
| Official LA archive | `cc175200c62f1c6a8b5084c02bf1de6d2b40431ce5c0138fddfe4c71714b23fd` |
| Official RV raw image | `c03c6091eb1c400d4c1f400130d11810b00e18811d4e5c201e7f75802dfafde0` |
| Official LA raw image | `15b2cef4af8fcb0ba9ec44fdbe41973ee180b699454b57c630fdcfb5e6dfa550` |
| Preliminary RV release archive | `2b59aee4d26681b2d78a8faa615ac216f723a8ea157544e7867bbc8c77aac087` |
| Preliminary LA release archive | `3cbeae1095d788cd8255e4929bcc6dace96dbe4999b6eaec003ae6fe2cdba42b` |

The official source clone remained clean at commit `6852e65d1cb570d9d98a3a6511e81f1e3999f7b8`
and tree `72da9088c2a804792515b9dce5d5b5c043cb762d`.  Both QEMU binaries still
reported 9.2.1 inside the network-disabled contest container.  The current
kernel hashes remained:

```text
RV 711dcec6cfe7cbffa1bd40dce179f20a0c456721446d372ac28026f257d444fd
LA ef85f554258b3cbc33be926c77d26bfe2cbfbcd9edbd3f698a6c4d8862ecd017
```

The final-round worktree and preserved preliminary worktree remained at
`b891436`; their existing dirty changes were not edited or discarded.  No
containers were running before or after cleanup.

## Acceptance status

Environment preparation remains complete, but final-round acceptance remains
red.  The unchanged official judges still report CAgent 0/10 and BuildStorm
0/4 on both architectures.  The earliest shared failure is the documented
glibc dynamic-interpreter lookup boundary; storage cleanup does not change
that gate.

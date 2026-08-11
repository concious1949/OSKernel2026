# Official final-2026 asset preparation

Date: 2026-07-19 (Asia/Seoul)

## Scope

This packet records preparation for the first reproducible official CAgent and
BuildStorm runs. It does not claim that either test passes. No kernel source,
official script, judge, or disk image was modified.

## Pinned public source

- Repository: `https://github.com/oscomp/testsuits-for-oskernel`
- Branch: `final-2026`
- Commit: `6852e65d1cb570d9d98a3a6511e81f1e3999f7b8`
- Tree: `72da9088c2a804792515b9dce5d5b5c043cb762d`
- Isolated clone:
  `/home/yxzhang/oskernel-final-2026-official-assets/6852e65d/source`
- Required published content:
  `cagent-test/`, `scripts/cagent_testcode.sh`,
  `scripts/buildstorm_testcode.sh`, and both glibc judges.

The executable BuildStorm script and judge use:

```text
BUILDSTORM_TOOLCHAIN ok|fail
BUILDSTORM_MINIBUILD ok|fail
BUILDSTORM_COMPILE mode=multi ok=true|false elapsed_s=... cores=... bytes=...
```

The README retains an obsolete `*_RESULT` sample in one section. Validation
must follow the executable judge, not the stale prose sample.

## Reference image inventory

The official README links to Baidu Pan folder `2026OSImage-Pub`, extraction
code `kyva`. The authenticated share-list API reports:

| File | Bytes | Baidu fs_id |
|---|---:|---:|
| `sdcard-rv-pub.img.gz` | 1,360,145,887 | 922498973463434 |
| `sdcard-la-pub.img.gz` | 1,346,224,600 | 194573041106573 |

These values come from a fresh successful public `share/list` response after
the publisher replaced the initial files.  The local downloads match the new
sizes exactly; the older sizes and file IDs are obsolete.

The files are not mirrored by the GitHub release page. Anonymous browser/API
download returns Baidu `errno=118`; the web page requires an authenticated
Baidu account/client for these large files. No partial file was accepted as an
official asset.

After authorized download, originals belong in:

```text
/home/yxzhang/oskernel-final-2026-official-assets/6852e65d/downloads/original/
```

Run:

```bash
harness/final-2026/verify-official-assets.sh --decompress
```

This checks the pinned Git commit/tree, exact compressed byte sizes, `gzip -t`,
SHA256, atomic decompression, and read-only EXT4 consistency. It never
overwrites an existing raw image.

## CAgent source build

The unmodified official CAgent source was cross-compiled inside
`zhouzhouyi/os-contest:20260510` with container networking disabled.

| Architecture | File | SHA256 |
|---|---|---|
| RV64 | `agent_lite` | `d76d658c49e9e8e16ae2a8bcad7777f26b859ecf47e34bbedd538f801850a901` |
| RV64 | `simple_llm_server` | `ce4ddf5d290c4929c6adb2f45f5af4339a356b7cf7ef54916947a313df425df7` |
| LA64 | `agent_lite` | `2eb0ecd10ff63776260f7b22734b69a6a0bcea22dd8c2d2122cb6ede3902a8d8` |
| LA64 | `simple_llm_server` | `539333bd3596770d8043c48b993499f3dca2663f0cfce257fee35f565dac30d4` |

Outputs and build logs are under the isolated official asset root, not in the
submission repository.

## Reproducible runner

`harness/final-2026/run-official-final.sh`:

- requires the pinned official source and raw image;
- verifies the immutable contest image ID;
- runs the source-verified QEMU 9.2.1 installation;
- fixes the scored configuration at `-smp 8 -m 8G`;
- mounts the original image read-only and uses `-snapshot`;
- disables container networking;
- saves full serial output, QEMU exit status, kernel/image hashes, command
  metadata, CAgent judge JSON, and BuildStorm judge JSON;
- fails on nonzero QEMU status or a kernel panic even if a wrapper exits zero.

The runner deliberately does not equate QEMU exit zero with test success.
Acceptance comes from the official judge outputs and complete result markers.

Both architecture paths were exercised end to end with existing proxy images
explicitly marked `OFFICIAL_RUN_KIND=diagnostic`. RV reached its complete
ten-case proxy group and shut down; LA booted all eight harts and exposed an
old diagnostic-script shell incompatibility before shutting down. In both
cases the runner created metadata, serial log, QEMU status, serial SHA256, and
valid JSON from both official judges. These runs validate the capture
infrastructure only and are not official-suite results.

## Fresh preparation verification

The final local and isolated `cslab` harness copies are byte-identical:

| File | SHA256 |
|---|---|
| `verify-official-assets.sh` | `0f8b298a478a04a2fe789de97df0d15b9e1c58236e3c00775179e03ae4038cc6` |
| `run-official-final.sh` | `9d1665bae99e248be5506876018b76ce3815095b16e9da9937de00e5e2aae76e` |

Fresh checks on `cslab` confirmed:

- both scripts pass `bash -n` and the runner's help path;
- the contest image has the pinned immutable ID;
- both QEMU binaries report 9.2.1 inside the network-disabled contest
  container;
- the official source clone is clean at the pinned commit and tree;
- the N1 Linux reference runs 73 checks with 73 PASS, 0 FAIL, and exit 0;
- the same N1 source cross-compiles with `-Werror -pedantic` to static RV64 and
  LA64 ELF binaries.

The regenerated Linux transcript has SHA256
`aa5aa81621064fb2f7972fcddf204a38d0df450299fb8ddd1ac40c7e08ee1fb8`.
Generated N1 guest ELF files are test artifacts and must not be committed or
submitted.

## Imported image verification

At 2026-07-19 10:48 UTC, `verify-official-assets.sh --decompress` completed on
`cslab` with exit status 0:

| Architecture | Compressed bytes | Compressed SHA256 | Raw bytes | Raw SHA256 |
|---|---:|---|---:|---|
| RV64 | 1,360,145,887 | `33941fbfd53e11a1c9e9f72dfafcc27641c9db445c9b48020a9e56e1539d4a8f` | 15,032,385,536 | `c03c6091eb1c400d4c1f400130d11810b00e18811d4e5c201e7f75802dfafde0` |
| LA64 | 1,346,224,600 | `cc175200c62f1c6a8b5084c02bf1de6d2b40431ce5c0138fddfe4c71714b23fd` | 15,032,385,536 | `15b2cef4af8fcb0ba9ec44fdbe41973ee180b699454b57c630fdcfb5e6dfa550` |

Both gzip streams passed integrity checks.  Both raw images are EXT4
`starry-rootfs` filesystems, passed all five `e2fsck -fn` phases, and are
read-only together with the compressed originals.  The authoritative copies
and manifest remain under the isolated `cslab` asset root.  Local macOS and
`mypc` copies were deleted afterward, and the Mutagen session now ignores
`2026OSImage-Pub`.

## Open gate

Preparation and image import are complete.  The first unchanged RV/LA official
run is now captured in
`review_packets/2026-07-19-official-final-red-baseline.md`; both architectures
are red at the shared glibc dynamic-interpreter lookup boundary.

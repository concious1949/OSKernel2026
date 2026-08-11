# final-2026 official resource refresh — 2026-07-29

## Outcome

The official `final-2026` source and both public reference-image byte sets were
refreshed without changing kernel/vendor source, overwriting any LKG, or
modifying historical evidence.

- Official source HEAD:
  `1eac61d3becaa592c8ef12a7535f0ec6bb9e3e36`
- Official source tree:
  `7f5d4d548387450f04041ab4ee29217531a17a64`
- Clean detached CSLab source:
  `/home/yxzhang/oskernel-final-2026-official-assets/1eac61d3/source`
- New isolated CSLab asset root:
  `/home/yxzhang/oskernel-final-2026-official-assets/1eac61d3`
- Previous `d69becb8` and `6852e65d` roots were preserved.

The GitHub branch history showed no commit after `1eac61d3` at the final
2026-07-29 audit. The two commits after the previous pin were:

1. `2f6ea561`: vendor iproute2 6.1.0 inputs and cross-build/install static `ss`.
2. `1eac61d3`: change BuildStorm self-check time baselines and expected-core
   sanity values.

The official CAgent and BuildStorm guest scripts are byte-identical to the
previous pin. The BuildStorm judge now uses RV/LA baselines
4655.23/6223 seconds and expected cores RV 8 / LA 12. The official README and
the explicit acceptance command still use 8 vCPUs. Therefore the runner remains
at `-smp 8`; the LA expected-12 message is recorded as a non-scoring warning,
not treated as authority to alter the test command.

## Current-share image evidence

The files were downloaded by the user from the current official public share.
The public-share API observation matched their names and sizes. This is
recorded accurately and is not described as an independently authenticated
download.

| Arch | Public fs_id | Archive bytes | Archive SHA256 | Raw bytes | Raw SHA256 |
| --- | ---: | ---: | --- | ---: | --- |
| RV | `361531403957641` | 1,360,535,220 | `2fedfe125dbf8c90ce9bc24a5a0848e4f7ecb2cdfd4419dac501f6f1d5121022` | 15,032,385,536 | `c43d184dc8eda5dfcd6a07eda3d2468c4bda8076a25004ae91d4724b5251f8bb` |
| LA | `1000525771929616` | 1,346,732,139 | `08552386f4ee73430aba15d92b796a5793de203ef0ca128d7f9487bbed093ac8` | 15,032,385,536 | `a17587fdaeb247b8b1418527af6e6f1f318d55f1f90f5ed1d403d82ed1e847cc` |

Both local archives passed `gzip -t`. Their streamed raw sizes/hashes were
computed locally before transfer. The archives were relayed through an
explicit temporary mypc cache because direct Mac-to-CSLab transfer was much
slower, then verified again on CSLab by byte count, SHA256, and `gzip -t`.
The temporary directory
`/home/yxzhang/.cache/oskernel-official-transfer-1eac61d3` was removed only
after CSLab raw verification succeeded.

On CSLab, `verify-official-assets.sh --decompress` performed:

- exact clean source HEAD/tree and fixed source-file hashes;
- archive byte count, SHA256, and full gzip verification;
- atomic raw decompression via `.partial`;
- exact raw byte count and SHA256;
- read-only `e2fsck -fn` passes 1 through 5 for both EXT4 files;
- removal of all `.partial` names by successful atomic rename.

The final archives are mode `0400`; raw images and manifests are mode `0444`.
Manifest hashes:

- `known-assets-verified.txt`:
  `702be2cd2b4d2aea31f3bee9d11ebbd316d1bffdba7864eceae804b5c5ec5d38`
- `current-share-attested.txt`:
  `94f77c92a25e9addcf0d2e177ed3c78b600796eb1d16a2e3709fcbc61a2ce2ea`

Read-only `debugfs` inspection confirmed `/glibc/ss` in both images:

- RV: 735,352-byte stripped static RISC-V ELF.
- LA: 1,400,216-byte stripped static LoongArch ELF (ELF machine `0x102`).

## Harness and environment verification

Active final-round defaults were updated in:

- `harness/final-2026/verify-official-assets.sh`
- `harness/final-2026/run-official-final.sh`
- `harness/final-2026/run-bash-echo-diag.sh`
- `harness/final-2026/buildstorm-sparse-fix.sh`
- `AGENTS.md`
- `PLAN.md`

`/2026OSImage-Pub/` was added to `.gitignore`; it was already excluded from
the Mutagen session and remains a local/CSLab asset rather than a Git input.

Validation:

- `bash -n harness/final-2026/*.sh`: pass.
- `git diff --check`: pass.
- `shellcheck`: unavailable on the local host; no install was attempted.
- Contest image ID:
  `sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac`.
- Inside that network-disabled contest image, both pinned QEMU binaries report
  `QEMU emulator version 9.2.1`.
- Synthetic, non-kernel judge self-checks produced all four passing
  BuildStorm JSON entries for RV and LA. LA at eight cores additionally
  produced the expected non-scoring 12-core warning. These checks validate
  judge parsing only and are not recorded as a kernel BuildStorm pass.

The Mutagen session `oskernel-final-2026-mypc` was connected in Two Way Safe
mode with no conflict. Local and mypc hashes were checked after synchronization.
The CSLab runner/verifier hashes are:

- `run-official-final.sh`:
  `738de4311cada4f8ff00ea92f3960860dfd5c4e6058c448098656d40444611b0`
- `verify-official-assets.sh`:
  `446d1f1df5e6bf935d210e4a070ff20e0c847f8c6b85e762a0428b77d62cfb3c`

## Score/state boundary

This refresh did not run the candidate kernel under QEMU and does not improve
or replace the last trusted BuildStorm result. The current development
baseline remains candidate 117 retained, candidate 128 rejected/restored, LA
focused P2 reaching `cargo-build` at the watchdog, and official BuildStorm
LA/RV still 0/4 until fresh candidate runs use these new assets and judge.

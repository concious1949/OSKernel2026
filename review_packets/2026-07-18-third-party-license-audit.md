# 2026-07-18 third-party license audit

## Scope and method

This is an evidence inventory, not a legal conclusion.  It covers every
first-level directory under `vendor/` and cross-checks its package name and
version against `kernel/Cargo.lock`.  No network source was consulted and no
license was inferred from project popularity, authorship, or a similar
package.

The audit used these rules:

- the `license` value below is copied exactly from the package section of the
  vendored `Cargo.toml`; legacy slash expressions such as
  `MIT/Apache-2.0` have deliberately not been normalized;
- a bundled license text means that a non-empty file whose name starts with
  `LICENSE`, `COPYING`, `COPYRIGHT`, or `UNLICENSE` exists somewhere below
  that crate directory;
- manifest metadata and the presence of a text file are evidence, but neither
  proves authorship, provenance, or that every source file is covered;
- source-file headers were not exhaustively classified.  The separate
  lwext4 observations below record the material facts relevant to the current
  static build.

## Count reconciliation

- Vendored crate directories: **93**.
- Package entries in `kernel/Cargo.lock`: **111**.
- The remaining 18 lock entries are this repository's workspace/path
  packages.  Every one of the 93 vendored name/version pairs has an exact lock
  match, and there is no vendored package absent from the lock.
- Lock provenance for the 93 vendored pairs: 86 registry entries, five git
  entries, and two entries with no `source` field because the active
  `polyhal-boot` and `polyhal-trap` packages are local overrides.
- Crates with a manifest `license` field: **91**.
- Crates with no manifest license declaration: **2**.
- Crates with at least one bundled license-like text: **78**.
- Crates with no bundled license-like text: **15**.
- No discovered license-like file was zero bytes.

## Complete vendored inventory

`missing` in the last column means no `LICENSE*`, `COPYING*`, `COPYRIGHT*`,
or `UNLICENSE*` file was found anywhere inside that exact crate directory.

| Dependency | Exact `Cargo.toml` license field | Bundled license text(s) |
|---|---|---|
| `aarch64-cpu@9.4.0` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `acpi@5.2.0` | `MIT/Apache-2.0` | **missing** |
| `ahash@0.8.11` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `allocator-api2@0.2.16` | `MIT OR Apache-2.0` | `COPYING` |
| `arm_gicv2@0.1.0` | `GPL-3.0-or-later OR Apache-2.0 OR MulanPSL-2.0` | **missing** |
| `arm_pl011@0.1.0` | `GPL-3.0-or-later OR Apache-2.0 OR MulanPSL-2.0` | **missing** |
| `arrayvec@0.7.6` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `async-recursion@1.1.1` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `autocfg@1.4.0` | `Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `bit@0.1.1` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `bit_field@0.10.2` | `Apache-2.0/MIT` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `bitflags@1.3.2` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `bitflags@2.9.0` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `buddy_system_allocator@0.9.0` | `MIT` | `LICENSE` |
| `cfg-if@1.0.0` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `critical-section@1.2.0` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `downcast-rs@2.0.1` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `embedded-hal@1.0.0` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `embedded-io@0.6.1` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `enumn@0.1.14` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `equivalent@1.0.2` | `Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `ext4_rs@1.3.1` | `MIT` | `LICENSE` |
| `fatfs@0.4.0` | `MIT` | `LICENSE.txt` |
| `fdt-parser@0.4.12` | `MPL-2.0` | `LICENSE` |
| `futures-core@0.3.28` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `futures-lite@1.13.0` | `Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-MIT`; `LICENSE-THIRD-PARTY` |
| `hashbrown@0.14.5` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `hashbrown@0.15.3` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `indexmap@2.9.0` | `Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `lazyinit@0.2.1` | `GPL-3.0-or-later OR Apache-2.0 OR MulanPSL-2.0` | **missing** |
| `linkme@0.3.22` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `linkme-impl@0.3.22` | `MIT OR Apache-2.0` | **missing** |
| `lock_api@0.4.9` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `log@0.4.27` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `loongArch64@0.2.4` | `MIT` | **missing** |
| `lose-net-stack@0.1.0` | **missing** | **missing** |
| `lwext4_rust@0.2.0` | `GPL-2.0` | `LICENSE.GPLv2`; `c/lwext4/LICENSE` |
| `memchr@2.7.4` | `Unlicense OR MIT` | `COPYING`; `LICENSE-MIT`; `UNLICENSE` |
| `multiboot@0.8.0` | `MIT` | `LICENSE.md` |
| `ns16550a@0.2.0` | `MIT` | `LICENSE` |
| `ns16550a@0.5.0` | `MIT` | `LICENSE` |
| `num_enum@0.6.1` | `BSD-3-Clause OR MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-BSD`; `LICENSE-MIT` |
| `num_enum@0.7.3` | `BSD-3-Clause OR MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-BSD`; `LICENSE-MIT` |
| `num_enum_derive@0.6.1` | `BSD-3-Clause OR MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-BSD`; `LICENSE-MIT` |
| `num_enum_derive@0.7.3` | `BSD-3-Clause OR MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-BSD`; `LICENSE-MIT` |
| `once_cell@1.21.0` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `paste@1.0.15` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `pin-project-lite@0.2.9` | `Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `polyhal@0.4.0` | `MIT` | **missing** |
| `polyhal-boot@0.4.0` | `MIT` | **missing** |
| `polyhal-macro@0.4.0` | `MIT` | `LICENSE` |
| `polyhal-trap@0.4.0` | `MIT` | **missing** |
| `proc-macro-crate@3.3.0` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `proc-macro2@1.0.95` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `quote@1.0.35` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `raw-cpuid@10.7.0` | `MIT` | `LICENSE.md` |
| `raw-cpuid@11.0.1` | `MIT` | `LICENSE.md` |
| `riscv@0.13.0` | `ISC` | **missing** |
| `riscv-macros@0.2.0` | `MIT OR Apache-2.0` | **missing** |
| `riscv-pac@0.2.0` | `ISC` | **missing** |
| `rustversion@1.0.12` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `sbi-rt@0.0.2` | `MulanPSL-2.0 OR MIT` | `LICENSE-MIT`; `LICENSE-MULAN` |
| `sbi-spec@0.0.4` | `MulanPSL-2.0 OR MIT` | `LICENSE-MIT`; `LICENSE-MULAN` |
| `scopeguard@1.1.0` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `serde@1.0.188` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `serde_derive@1.0.188` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `spin@0.10.0` | `MIT` | `LICENSE` |
| `spin@0.9.8` | `MIT` | `LICENSE` |
| `static_assertions@1.1.0` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `syn@2.0.100` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `syscalls@0.6.18` | `BSD-2-Clause` | `LICENSE` |
| `thiserror@2.0.12` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `thiserror-impl@2.0.12` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `timestamp@0.1.0` | **missing** | **missing** |
| `tock-registers@0.8.1` | `MIT/Apache-2.0` | **missing** |
| `toml@0.5.11` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `toml_datetime@0.6.9` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `toml_edit@0.22.26` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `uart_16550@0.3.2` | `MIT` | `LICENSE` |
| `unicode-ident@1.0.8` | `(MIT OR Apache-2.0) AND Unicode-DFS-2016` | `LICENSE-APACHE`; `LICENSE-MIT`; `LICENSE-UNICODE` |
| `version_check@0.9.5` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `virtio-drivers@0.8.0` | `MIT` | `LICENSE` |
| `volatile@0.4.6` | `MIT OR Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `winnow@0.7.10` | `MIT` | `LICENSE-MIT` |
| `x2apic@0.5.0` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `x86@0.52.0` | `MIT` | `LICENSE` |
| `x86_64@0.15.2` | `MIT/Apache-2.0` | `LICENSE-APACHE`; `LICENSE-MIT` |
| `xmas-elf@0.9.0` | `Apache-2.0 OR MIT` | `LICENSE.md` |
| `zero@0.1.3` | `Apache-2.0 OR MIT` | `LICENSE.md` |
| `zerocopy@0.7.32` | `BSD-2-Clause OR Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-BSD`; `LICENSE-MIT`; two Rust third-party license copies below `src/third_party/` |
| `zerocopy@0.8.24` | `BSD-2-Clause OR Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-BSD`; `LICENSE-MIT` |
| `zerocopy-derive@0.7.32` | `BSD-2-Clause OR Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-BSD`; `LICENSE-MIT` |
| `zerocopy-derive@0.8.24` | `BSD-2-Clause OR Apache-2.0 OR MIT` | `LICENSE-APACHE`; `LICENSE-BSD`; `LICENSE-MIT` |

## Exact missing-text set

These are the 15 directories for which the inventory found no bundled
license-like text.  A manifest declaration alone is not a replacement for
the upstream text and attribution that should accompany redistribution.

| Directory | Manifest evidence | Repository evidence already in the manifest/lock |
|---|---|---|
| `vendor/acpi-5.2.0` | `MIT/Apache-2.0` | `https://github.com/rust-osdev/acpi` |
| `vendor/arm_gicv2-0.1.0` | `GPL-3.0-or-later OR Apache-2.0 OR MulanPSL-2.0` | `https://github.com/arceos-org/arm_gicv2` |
| `vendor/arm_pl011-0.1.0` | `GPL-3.0-or-later OR Apache-2.0 OR MulanPSL-2.0` | `https://github.com/arceos-org/arm_pl011` |
| `vendor/lazyinit-0.2.1` | `GPL-3.0-or-later OR Apache-2.0 OR MulanPSL-2.0` | `https://github.com/arceos-org/lazyinit` |
| `vendor/linkme-impl-0.3.22` | `MIT OR Apache-2.0` | `https://github.com/dtolnay/linkme` |
| `vendor/loongArch64-0.2.4` | `MIT` | `https://github.com/Godones/loongArch64` |
| `vendor/lose-net-stack-0.1.0` | no license field | lock source `https://github.com/byte-os/lose-net-stack`, commit `bb99460fc226b13e3fd1c7689139c325e9d713ce` |
| `vendor/polyhal-0.4.0` | `MIT` | `https://github.com/Byte-OS/polyhal` |
| `vendor/polyhal-boot-0.4.0` | `MIT` | `https://github.com/Byte-OS/polyhal` |
| `vendor/polyhal-trap-0.4.0` | `MIT` | `https://github.com/Byte-OS/polyhal` |
| `vendor/riscv-0.13.0` | `ISC` | `https://github.com/rust-embedded/riscv` |
| `vendor/riscv-macros-0.2.0` | `MIT OR Apache-2.0` | `https://github.com/rust-embedded/riscv` |
| `vendor/riscv-pac-0.2.0` | `ISC` | `https://github.com/rust-embedded/riscv` |
| `vendor/timestamp-0.1.0` | no license field | lock source `https://github.com/Byte-OS/timestamp`, commit `0394ccfa14db1912047a0a3e7e1c38b027856165` |
| `vendor/tock-registers-0.8.1` | `MIT/Apache-2.0` | `https://github.com/tock/tock/tree/master/libraries/tock-register-interface` |

The two packages with neither a license field nor a text are therefore
`lose-net-stack@0.1.0` and `timestamp@0.1.0`.  No SPDX identifier can be
confirmed for them from the submitted source, so this audit does not assign
one.

## lwext4 facts that must remain distinct

- `vendor/lwext4_rust-0.2.0/Cargo.toml` says exactly `GPL-2.0`.  This is a
  legacy/deprecated SPDX spelling whose `only` versus `or-later` meaning must
  not be silently rewritten by the notice generator.
- `vendor/lwext4_rust-0.2.0/LICENSE.GPLv2` contains the GNU GPL version 2
  text.
- `vendor/lwext4_rust-0.2.0/c/lwext4/LICENSE` also contains the GNU GPL
  version 2 text.  Its preamble says that some files have different license
  statements and those files are governed by their own statements.  Any
  complete attribution pass must therefore preserve the individual C source
  headers instead of labelling the entire nested tree as BSD or as one
  undifferentiated license.
- `vendor/lwext4_rust-0.2.0/build.rs` emits
  `cargo:rustc-link-lib=static=lwext4-*`; the current kernel build statically
  incorporates the generated archive.
- The repository-root `LICENSE` is Apache-2.0 for team-authored changes, but
  this inventory does not decide the compatibility or distribution terms of
  the combined kernel.  That decision needs an identified rightsholder or
  qualified review and must be reflected consistently in source notices and
  release documentation.

## ByteOS baseline evidence gap

`NOTICE.md` records the imported ByteOS commit as
`06171525001d73f8660c9fb23b11690b32cefe3d` and records that the locked
upstream tree has no `LICENSE`, `COPYING`, or `NOTICE` file.  The Apache-2.0
text at the repository root covers the team's own grant; it is not evidence
that the team owns or is authorized to relicense the imported ByteOS baseline.

This is independent of the vendor-crate audit.  Before publication, the team
needs one of the following durable records:

1. ownership evidence covering the imported baseline;
2. written authorization or an upstream license grant tied to the exact
   imported revision; or
3. replacement of the unlicensed baseline material with code whose
   redistribution and modification terms are documented.

## Executable evidence-completion checklist

1. For each of the 13 missing-text crates that has a manifest license field,
   obtain the license text and copyright/notice material from the exact
   version or pinned upstream commit.  Record its upstream URL and content
   hash before adding it; do not substitute a generic text without checking
   the upstream package.
2. Ask the rightsholders of `lose-net-stack` and `timestamp` for an explicit
   license tied to the locked commits.  If no grant is available, remove or
   replace those dependencies.  A locally invented SPDX identifier is not
   evidence.
3. Resolve the ByteOS baseline authorization gap with one of the three
   evidence paths above.
4. Record the selected branch for every `OR` expression.  Preserve every
   required component of `AND` expressions, notably Unicode-DFS-2016 for
   `unicode-ident`.
5. Treat legacy slash expressions and `GPL-2.0` as exact upstream metadata
   until a verified upstream source establishes the intended modern SPDX
   form.
6. Make a deliberate, documented decision for the statically linked lwext4
   combination and the source/distribution obligations it triggers; this
   audit intentionally does not make that legal determination.
7. Generate `THIRD_PARTY_NOTICES` from a machine-readable inventory containing
   package name/version, lock source or commit, chosen license branch,
   copyright attribution, bundled text path, and local modifications.
8. Re-run this inventory on the final hidden-filtered submission export and
   verify that all notice and license files survive the platform's filtering
   step.

## Remaining limitations

- This pass did not download or compare upstream release archives.
- It did not prove that Cargo metadata was entered by a rightsholder.
- It did not exhaustively classify per-file headers, generated bindings,
  embedded third-party subtrees, fonts, data, or documentation.
- It did not determine whether a particular license choice or combined-work
  distribution is legally sufficient.

Those items remain explicit human/upstream evidence gates rather than facts
that can be filled in automatically.

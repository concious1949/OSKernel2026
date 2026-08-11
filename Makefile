SHELL := /bin/bash

RUSTUP_TOOLCHAIN := nightly-2025-01-18
CARGO_NET_OFFLINE := true
export RUSTUP_TOOLCHAIN CARGO_NET_OFFLINE

KERNEL_DIR := kernel
BUILD_SUPPORT_DIR := build-support
ROOT_CARGO_CONFIG := $(BUILD_SUPPORT_DIR)/cargo-root.toml
KERNEL_CARGO_CONFIG := $(BUILD_SUPPORT_DIR)/cargo-kernel.toml

RV_PLATFORM := riscv64-qemu
RV_TARGET := riscv64imac-unknown-none-elf
RV_ELF := $(KERNEL_DIR)/target/$(RV_TARGET)/release/kernel

LA_PLATFORM := loongarch64-qemu
LA_TARGET := loongarch64-unknown-none
LA_ELF := $(KERNEL_DIR)/target/$(LA_TARGET)/release/kernel

all: prepare-build-metadata kernel-rv kernel-la

prepare-build-metadata: prepare-cargo-config prepare-vendor-checksums

prepare-cargo-config: $(ROOT_CARGO_CONFIG) $(KERNEL_CARGO_CONFIG)
	mkdir -p .cargo $(KERNEL_DIR)/.cargo
	cp $(ROOT_CARGO_CONFIG) .cargo/config.toml
	cp $(KERNEL_CARGO_CONFIG) $(KERNEL_DIR)/.cargo/config.toml

prepare-vendor-checksums:
	@restored=0; \
	while IFS= read -r source; do \
		target="$${source%/cargo-checksum.json}/.cargo-checksum.json"; \
		cp "$$source" "$$target"; \
		restored=$$((restored + 1)); \
	done < <(find vendor -type f -name cargo-checksum.json -print); \
	test "$$restored" -gt 0

$(KERNEL_DIR)/mount.img:
	dd if=/dev/zero of=$@ bs=1M count=16
	mkfs.ext4 -q -b 4096 -F -O ^metadata_csum_seed $@

kernel-rv: $(KERNEL_DIR)/mount.img | prepare-build-metadata
	$(MAKE) -C $(KERNEL_DIR) PLATFORM=$(RV_PLATFORM) build
	cp $(RV_ELF) $@

kernel-la: $(KERNEL_DIR)/mount.img | prepare-build-metadata
	$(MAKE) -C $(KERNEL_DIR) PLATFORM=$(LA_PLATFORM) build
	cp $(LA_ELF) $@

clean:
	$(MAKE) -C $(KERNEL_DIR) PLATFORM=$(RV_PLATFORM) clean
	rm -f kernel-rv kernel-la $(KERNEL_DIR)/mount.img

# Wiki 结构与链接校验（离线，仅 Python 标准库）。独立于 `all`，不改变
# 竞赛构建行为，也不引入网络依赖、Wiki 引擎、数据库或发布流水线。
wiki-check:
	python3 harness/wiki/validate_wiki.py
	python3 -m unittest discover -s harness/wiki -p 'test_validate_wiki.py'

.PHONY: all clean prepare-build-metadata prepare-cargo-config prepare-vendor-checksums wiki-check

# SPDX-License-Identifier: MPL-2.0
# Build, package and test the NBT toolchain for this host, Linux or macOS
# (README.md). Windows runs the scripts directly (.github/workflows/ci.yml).

VERSION := $(shell cat VERSION)
OUT := out
UNAME := $(shell uname -s)
ifeq ($(UNAME),Linux)
HOST := linux-x86_64
# Built in the manylinux image, so the tools need only glibc 2.28.
RUN := scripts/linux-run.sh
else ifeq ($(UNAME),Darwin)
HOST := macos-arm64
RUN :=
else
$(error Linux or macOS only: on Windows run the scripts as .github/workflows/ci.yml does)
endif

LLVM := $(OUT)/llvm-$(HOST)
RUNTIME := $(OUT)/runtime
RUNTIME_X86 := $(OUT)/runtime-x86
TOOLCHAIN := $(OUT)/dist/$(HOST)/nbt-toolchain-$(VERSION)
LIBC_HEADERS := $(shell find libc/include -name '*.h')

.PHONY: all llvm runtime package test check-qnx-abi clean
all: package

llvm: $(LLVM)/bin/clang
$(LLVM)/bin/clang: cmake/llvm.cmake scripts/build-llvm.sh
	$(RUN) scripts/build-llvm.sh $(OUT)/llvm-build-$(HOST) $(LLVM)
	touch $@

QNX_FILES := $(shell find qnx -type f)

LINUX_FILES := $(shell find linux -type f)

RUNTIMES := $(RUNTIME)/aligned/target.mk $(RUNTIME)/qnx/target.mk $(RUNTIME)/linux/target.mk $(RUNTIME_X86)/runtime/target.mk \
	$(RUNTIME_X86)/qnx/target.mk
runtime: $(RUNTIMES)
$(RUNTIME)/aligned/target.mk: $(LLVM)/bin/clang scripts/build-runtime.sh $(LIBC_HEADERS)
	$(RUN) scripts/build-runtime.sh $(LLVM)/bin $(OUT)/runtime-build $(RUNTIME)
# The original NBT's (x86) runtime for modules and guests.
$(RUNTIME_X86)/runtime/target.mk: $(LLVM)/bin/clang scripts/build-runtime.sh $(LIBC_HEADERS)
	$(RUN) scripts/build-runtime.sh $(LLVM)/bin $(OUT)/runtime-build-x86 $(RUNTIME_X86) x86

# The QNX 6.5 target (ordinary programs for the head unit, no QNX SDP).
$(RUNTIME)/qnx/target.mk: $(LLVM)/bin/clang scripts/build-qnx.sh scripts/qnx-stubs.py $(QNX_FILES)
	$(RUN) scripts/build-qnx.sh $(LLVM)/bin $(OUT)/runtime-build $(RUNTIME)
$(RUNTIME_X86)/qnx/target.mk: $(LLVM)/bin/clang scripts/build-qnx.sh scripts/qnx-stubs.py $(QNX_FILES)
	$(RUN) scripts/build-qnx.sh $(LLVM)/bin $(OUT)/runtime-build-x86 $(RUNTIME_X86) x86

# The Linux target (ordinary programs for the EntryNav2). Its header packages are kept in $(OUT)/dl.
$(RUNTIME)/linux/target.mk: $(LLVM)/bin/clang scripts/build-linux.sh scripts/linux-headers.sh scripts/qnx-stubs.py $(LINUX_FILES)
	$(RUN) scripts/build-linux.sh $(LLVM)/bin $(OUT)/runtime-build $(RUNTIME) $(OUT)/dl

package: $(RUNTIMES)
	python3 scripts/package.py --host $(HOST) --llvm $(LLVM) --runtime $(RUNTIME) --runtime-x86 $(RUNTIME_X86) \
		--out $(OUT)/dist

# The SDK's test payloads (tests/sdk, a submodule) built with the packaged tree.
test: package
	scripts/test-sdk.sh $(TOOLCHAIN) tests/sdk $(OUT)/test
	$(MAKE) -f tests/qnx/Makefile NBT_TOOLCHAIN=$(abspath $(TOOLCHAIN)) OUT=$(abspath $(OUT)/test/qnx)
	$(MAKE) -f tests/qnx/Makefile NBT_TOOLCHAIN=$(abspath $(TOOLCHAIN)) OUT=$(abspath $(OUT)/test/qnx-x86) QNX_CPU=x86
	$(MAKE) -f tests/linux/Makefile NBT_TOOLCHAIN=$(abspath $(TOOLCHAIN)) OUT=$(abspath $(OUT)/test/linux)

# Maintainers with the QNX 6.5 SP1 SDP: the QNX target's headers against its
# (QNX_ENV: the SDP's env.sh). Never part of a build.
check-qnx-abi: $(LLVM)/bin/clang
	python3 scripts/check-qnx-abi.py --llvm-bin $(LLVM)/bin --qnx-env "$(QNX_ENV)"
	python3 scripts/check-qnx-abi.py --llvm-bin $(LLVM)/bin --qnx-env "$(QNX_ENV)" --cpu x86

clean:
	rm -rf $(OUT)

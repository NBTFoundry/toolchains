# SPDX-License-Identifier: MPL-2.0
# The Linux target's probes, built with a packaged toolchain:
#   make -f tests/linux/Makefile NBT_TOOLCHAIN=<toolchain> OUT=<dir>
# (NBT_LINUX=<dir> alone names a target that is not packaged yet.)
# On the unit or in its emulator, with library.so beside them:
#   linux-probe          prints "linux-probe: PASS"
#   library-probe        prints "library-probe: PASS"
HERE := $(dir $(lastword $(MAKEFILE_LIST)))
NBT_LINUX ?= $(NBT_TOOLCHAIN)/armv7a-nbt/linux
include $(NBT_LINUX)/target.mk
OUT ?= .
TOOLCHAIN_ID := $(NBT_LINUX)/target.mk $(NBT_LINUX)/lib/crt1.o $(NBT_LINUX)/lib/crtS.o
LD := $(NBT_TOOLCHAIN)/bin/ld.lld
CXX := $(NBT_TOOLCHAIN)/bin/clang++ $(NBT_LINUX_CXXFLAGS) -std=c++17 -O2 -Wall -Wextra -Werror \
	-ffile-prefix-map=$(abspath $(HERE)/..)/=tests/

all: $(OUT)/linux-probe $(OUT)/library-probe $(OUT)/library.so
$(OUT)/linux-probe: $(OUT)/probe.o $(TOOLCHAIN_ID)
	$(LD) $(NBT_LINUX_LDFLAGS) -o $@ $< $(NBT_LINUX_LDLIBS)
$(OUT)/library-probe: $(OUT)/library-probe.o $(TOOLCHAIN_ID)
	$(LD) $(NBT_LINUX_LDFLAGS) -o $@ $< $(NBT_LINUX_LDLIBS)
$(OUT)/library.so: $(OUT)/library.o $(TOOLCHAIN_ID)
	$(LD) $(NBT_LINUX_SOFLAGS) -z defs -soname library.so -o $@ $< $(NBT_LINUX_LDLIBS)
$(OUT)/probe.o: $(HERE)../qnx/probe.cpp $(TOOLCHAIN_ID)
	@mkdir -p $(OUT)
	$(CXX) -DPROBE_NAME='"linux-probe"' -c $< -o $@
$(OUT)/%.o: $(HERE)%.cpp $(TOOLCHAIN_ID)
	@mkdir -p $(OUT)
	$(CXX) -c $< -o $@

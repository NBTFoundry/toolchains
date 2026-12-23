#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Build the Linux target: what an ordinary program for the EntryNav2 (Linux
# 3.12, glibc 2.15, ARMv7 hard-float) links against. No file of the unit is
# used.
#
#   scripts/build-linux.sh <llvm-bin> <build-dir> <out-dir> [<download-dir>]
#
# <out-dir>/linux gets:
#   include/   glibc 2.15 and kernel headers (scripts/linux-headers.sh), and
#              the headers of the unit's OpenSSL
#   lib/       crt1.o (programs) and crtS.o (shared libraries), link stubs of
#              the unit's libraries (linux/stubs), compiler-rt builtins, and
#              the functions glibc 2.15 leaves to static linking
#   cxx/       libc++, libc++abi and libunwind (static, exceptions on)
#   target.mk  the flags programs compile and link with
# Needs CMake, Ninja and Python 3.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
usage="usage: build-linux.sh <llvm-bin> <build-dir> <out-dir> [<download-dir>]"
LLVM_BIN=$(cd "${1:?$usage}" && pwd)
mkdir -p "${2:?$usage}" "${3:?$usage}"
WORK=$(cd "$2" && pwd)/linux
OUT=$(cd "$3" && pwd)/linux
DL=${4:-$(cd "$2" && pwd)/dl}
SRC=$ROOT/third_party/llvm-project

TRIPLE=armv7-linux-gnueabihf
ARCH="-marm -march=armv7-a -mfpu=vfpv3-d16 -mfloat-abi=hard"
CODEGEN="-fPIC"
DEFS="-D_GNU_SOURCE -D_FILE_OFFSET_BITS=64 -D_LIBCPP_HAS_NO_C11_ALIGNED_ALLOC"
FLAGS="$ARCH $CODEGEN -ffunction-sections -fdata-sections -ffile-prefix-map=$ROOT/="
INC="-nostdlibinc -isystem $OUT/include"

rm -rf "$OUT" "$WORK"
mkdir -p "$OUT/lib" "$WORK"
"$ROOT/scripts/linux-headers.sh" "$DL" "$OUT/include"

# --- the headers of the unit's OpenSSL (1.0.1, the QNX target's source) ---
mkdir -p "$WORK/openssl"
cp -R "$ROOT/third_party/openssl/." "$WORK/openssl"
rm -rf "$WORK/openssl/.git"
(cd "$WORK/openssl" && ./Configure linux-armv4 no-asm no-shared >/dev/null && make links >/dev/null)
mkdir -p "$OUT/include/openssl"
cp -L "$WORK/openssl/include/openssl/"*.h "$OUT/include/openssl/"

# --- startup, link stubs, and what glibc leaves to static linking ---
for name in crt1 crtS; do
    # shellcheck disable=SC2086
    "$LLVM_BIN/clang" --target=$TRIPLE $ARCH -c "$ROOT/linux/crt/$name.S" -o "$OUT/lib/$name.o"
done
python3 "$ROOT/scripts/qnx-stubs.py" build --lists "$ROOT/linux/stubs" --cpu linux \
    --llvm-bin "$LLVM_BIN" --out "$OUT/lib"
mkdir -p "$WORK/libnbtlinux"
for src in "$ROOT"/linux/libc/*.c; do
    # Without 64-bit names: it defines both.
    # shellcheck disable=SC2086
    "$LLVM_BIN/clang" --target=$TRIPLE $FLAGS -D__NO_INLINE__ $INC -O2 -std=gnu11 -Wall -Wextra -Werror \
        -c "$src" -o "$WORK/libnbtlinux/$(basename "$src" .c).o"
done
"$LLVM_BIN/llvm-ar" rcs "$OUT/lib/libnbtlinux.a" "$WORK"/libnbtlinux/*.o

CMAKE_TOOLS="-DCMAKE_C_COMPILER=$LLVM_BIN/clang -DCMAKE_CXX_COMPILER=$LLVM_BIN/clang++
    -DCMAKE_ASM_COMPILER=$LLVM_BIN/clang -DCMAKE_AR=$LLVM_BIN/llvm-ar -DCMAKE_NM=$LLVM_BIN/llvm-nm
    -DCMAKE_RANLIB=$LLVM_BIN/llvm-ranlib -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=Linux
    -DCMAKE_SYSTEM_PROCESSOR=arm -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY"

# --- compiler-rt builtins ---
# shellcheck disable=SC2086
cmake -S "$SRC/compiler-rt/lib/builtins" -B "$WORK/builtins" -G Ninja $CMAKE_TOOLS \
    -DCMAKE_C_COMPILER_TARGET=$TRIPLE -DCMAKE_ASM_COMPILER_TARGET=$TRIPLE \
    -DCMAKE_C_FLAGS="$FLAGS $DEFS $INC" -DCMAKE_ASM_FLAGS="$FLAGS" \
    -DCOMPILER_RT_DEFAULT_TARGET_ONLY=ON -DCOMPILER_RT_BUILTINS_HIDE_SYMBOLS=ON \
    -DCOMPILER_RT_OS_DIR=. -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF
cmake --build "$WORK/builtins"
find "$WORK/builtins" -name 'libclang_rt.builtins*.a' -exec cp {} "$OUT/lib/libclang_rt.builtins.a" \;

# --- libc++, libc++abi, libunwind: static, the QNX target's choices (no
# localization or filesystem), exceptions through the
# unit's loader, which finds each library's tables. ---
CXX_FLAGS="$FLAGS $DEFS $INC"
# shellcheck disable=SC2086
cmake -S "$SRC/runtimes" -B "$WORK/cxx" -G Ninja $CMAKE_TOOLS \
    -DLLVM_ENABLE_RUNTIMES="libcxx;libcxxabi;libunwind" \
    -DCMAKE_C_COMPILER_TARGET=$TRIPLE -DCMAKE_CXX_COMPILER_TARGET=$TRIPLE -DCMAKE_ASM_COMPILER_TARGET=$TRIPLE \
    -DCMAKE_C_FLAGS="$CXX_FLAGS" -DCMAKE_CXX_FLAGS="$CXX_FLAGS" -DCMAKE_ASM_FLAGS="$FLAGS" \
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DCMAKE_INSTALL_PREFIX="$OUT/cxx" \
    -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_DOCS=OFF \
    -DLIBCXX_ENABLE_SHARED=OFF -DLIBCXXABI_ENABLE_SHARED=OFF -DLIBUNWIND_ENABLE_SHARED=OFF \
    -DLIBCXX_CXX_ABI=libcxxabi -DLIBCXX_ENABLE_STATIC_ABI_LIBRARY=ON \
    -DLIBCXXABI_USE_LLVM_UNWINDER=ON -DLIBCXXABI_ENABLE_STATIC_UNWINDER=ON \
    -DLIBCXX_HAS_PTHREAD_LIB=OFF -DLIBCXX_HAS_RT_LIB=OFF -DLIBCXXABI_HAS_PTHREAD_LIB=OFF \
    -DLIBCXX_ENABLE_THREADS=ON -DLIBCXX_HAS_PTHREAD_API=ON \
    -DLIBCXXABI_ENABLE_THREADS=ON -DLIBCXXABI_HAS_PTHREAD_API=ON \
    -DLIBCXXABI_HAS_CXA_THREAD_ATEXIT_IMPL=OFF \
    -DLIBCXX_ENABLE_EXCEPTIONS=ON -DLIBCXXABI_ENABLE_EXCEPTIONS=ON -DLIBCXX_ENABLE_RTTI=ON \
    -DLIBCXX_ENABLE_FILESYSTEM=OFF -DLIBCXX_ENABLE_RANDOM_DEVICE=OFF \
    -DLIBCXX_ENABLE_LOCALIZATION=OFF \
    -DLIBCXX_ENABLE_MONOTONIC_CLOCK=ON \
    -DLIBCXX_USE_COMPILER_RT=ON -DLIBCXXABI_USE_COMPILER_RT=ON -DLIBUNWIND_USE_COMPILER_RT=ON \
    -DLIBCXX_INCLUDE_TESTS=OFF -DLIBCXX_INCLUDE_BENCHMARKS=OFF -DLIBCXXABI_INCLUDE_TESTS=OFF \
    -DLIBUNWIND_INCLUDE_TESTS=OFF -DLIBCXX_INCLUDE_DOCS=OFF -DLIBUNWIND_INCLUDE_DOCS=OFF
cmake --build "$WORK/cxx"
cmake --install "$WORK/cxx"

cat > "$OUT/target.mk" <<MK
# Generated by scripts/build-linux.sh: how programs for the Linux target are
# compiled and linked (NBT_LINUX is this directory). Link a program with
# \$(NBT_LINUX_LD) \$(NBT_LINUX_LDFLAGS) OBJECTS... -lpthread ... \$(NBT_LINUX_LDLIBS),
# a shared library with \$(NBT_LINUX_SOFLAGS) instead of \$(NBT_LINUX_LDFLAGS).
NBT_LINUX_ARCH := --target=$TRIPLE $ARCH
NBT_LINUX_CODEGEN := $CODEGEN
NBT_LINUX_DEFS := $DEFS
NBT_LINUX_CFLAGS = \$(NBT_LINUX_ARCH) \$(NBT_LINUX_CODEGEN) \$(NBT_LINUX_DEFS) -nostdlibinc -isystem \$(NBT_LINUX)/include
NBT_LINUX_CXXFLAGS = \$(NBT_LINUX_ARCH) \$(NBT_LINUX_CODEGEN) \$(NBT_LINUX_DEFS) -nostdlibinc \\
	-isystem \$(NBT_LINUX)/cxx/include/c++/v1 -isystem \$(NBT_LINUX)/include
# Position-independent programs: the kernel loads them high, clear of the
# addresses guests use. The loader reads DT_RPATH or DT_RUNPATH.
# crt1.o names the loader (/lib/ld-linux-armhf.so.3) in its .interp section.
NBT_LINUX_LINK := --hash-style=both -z relro -z noexecstack --eh-frame-hdr --gc-sections --build-id --as-needed \\
	--target2=got-rel -L\$(NBT_LINUX)/lib
NBT_LINUX_LDFLAGS = -pie -e _start \$(NBT_LINUX_LINK) \$(NBT_LINUX)/lib/crt1.o
NBT_LINUX_SOFLAGS = -shared \$(NBT_LINUX_LINK) \$(NBT_LINUX)/lib/crtS.o
NBT_LINUX_LDLIBS = \$(NBT_LINUX)/cxx/lib/libc++.a \$(NBT_LINUX)/cxx/lib/libc++abi.a \$(NBT_LINUX)/cxx/lib/libunwind.a \\
	\$(NBT_LINUX)/lib/libnbtlinux.a -lpthread -ldl -lrt -lm -lc -lld-linux \$(NBT_LINUX)/lib/libclang_rt.builtins.a
MK
echo "linux target: $OUT"

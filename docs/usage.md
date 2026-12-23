<!-- SPDX-License-Identifier: MPL-2.0 -->
# NBT toolchain

Clang and LLD for building NBT application modules and guests (ARMv7-A for
NBT Evo, i686 for the original NBT; both run QNX 6.5), with the runtime they
link statically, and for
building ordinary QNX 6.5 programs without the QNX SDP, and ordinary programs
for the EntryNav2 (Linux, ARMv7-A). It is
used through the NBT SDK: the SDK's `make toolchain` installs the release it is
pinned to, or set `NBT_TOOLCHAIN` to this directory. `VERSION` names the
release, the host and the sources it was built from.

Built by NBTFoundry from LLVM and picolibc sources; not an LLVM release.

## Contents

- `bin/`: `clang`, `clang++`, `ld.lld`, and `llvm-ar`, `-ranlib`, `-nm`,
  `-objcopy`, `-strip`, `-objdump`, `-readobj`, `-readelf`, `-size`,
  `-symbolizer`, `-addr2line`, `-cxxfilt`. Their targets are 32-bit ARM and
  x86.
- `armv7a-nbt/include/`: the NBT C library headers (threads, semaphores, the
  bridge's sockets, directories, anonymous and executable memory mappings,
  ARM CPU feature bits), implemented by the SDK's module runtime.
- `armv7a-nbt/aligned/` and `armv7a-nbt/unaligned/`: picolibc, compiler-rt
  builtins (with emulated TLS; `__clear_cache` comes from the SDK's module
  runtime) and libc++, libc++abi and libunwind, built with
  strict alignment or allowing unaligned accesses. Each `target.mk` holds the
  flags code linking that runtime must be compiled with.
- `i686-nbt/include/` and `i686-nbt/runtime/`: the same for the original
  NBT's Intel Atom (`-march=bonnell`: up to SSSE3), one variant (x86 allows
  unaligned accesses). Plain `char` is unsigned there too, so payloads behave
  as on ARM. The SDK selects it with `QNX_CPU=x86`.
- `armv7a-nbt/qnx/`: the QNX 6.5 target, for ordinary programs of the head
  unit built without the QNX SDP. A program built with it is a QNX
  executable that links the car's own shared libraries when it starts.
  - `include/`: headers for the car's C library and QNX's own interfaces
    (message passing, resource managers, `devctl`, the USB stack, sound),
    written for this toolchain; and OpenSSL 1.0.1l's, the car's `libssl.so.2`
    and `libcrypto.so.2`.
  - `lib/`: `crt1.o`; link stubs of the car's libraries (`libc`, `libm`,
    `libsocket`, `libusbdi`, `libasound`, `libscreen`, `libEGL`, `libGLESv2`,
    `libz`, `libssl`, `libcrypto`, `liba2i_client`): their names only, no
    code; `libnbtqnx.a` (C library functions QNX programs link statically,
    such as `popen`); compiler-rt builtins.
  - `cxx/`: libc++, libc++abi and libunwind, with exceptions, linked
    statically (no iostreams or locales: QNX 6.5 has no `locale_t`).
  - `target.mk`: the compile and link flags (`NBT_QNX_CXXFLAGS`,
    `NBT_QNX_LDFLAGS`, `NBT_QNX_LDLIBS`; set `NBT_QNX` to this directory).
- `i686-nbt/qnx/`: the same for the original NBT (i386 ABI: signed `char`,
  unsigned `wchar_t`, 4-byte stack alignment; loaded at 0x08048000). Its link
  stubs follow the original NBT's libraries where we have them (`libc`,
  `libm`, `libsocket`, `libusbdi`, `libscreen`, `libEGL`, `libGLESv2`, `libz`,
  `libcrypto`), NBT Evo's for the others. Exceptions use the program's DWARF
  tables: `NBT_QNX_LDFLAGS` adds `lib/eh-frame.ld`, which names them.
- `armv7a-nbt/linux/`: the Linux target, for ordinary programs and shared
  libraries of the EntryNav2 (Linux 3.12, glibc 2.15, hard-float calls). They
  link the unit's own shared libraries when they start.
  - `include/`: glibc 2.15's headers and Linux user-space headers (from Ubuntu
    12.04's packages), zlib 1.2.8's and OpenSSL 1.0.1l's.
  - `lib/`: `crt1.o` (programs), `crtS.o` (shared libraries); link stubs of
    the unit's libraries (C library, `libGLESv2`, `libEGL`, `libasound`,
    `libwayland-client`, `libwayland-ivi-client`, `libilm*`, `libvmostclient`,
    `libz`, `libssl`, `libcrypto`): names and versions only, no code;
    `libnbtlinux.a` (what glibc leaves to static linking, such as `stat`);
    compiler-rt builtins.
  - `cxx/`: libc++, libc++abi and libunwind, with exceptions, linked
    statically (no iostreams or locales, as the QNX target).
  - `target.mk`: `NBT_LINUX_CXXFLAGS`, `NBT_LINUX_LDFLAGS` (programs) or
    `NBT_LINUX_SOFLAGS` (shared libraries), `NBT_LINUX_LDLIBS`; set
    `NBT_LINUX` to this directory. Put `crt1.o` or `crtS.o` first, as these
    flags do: the unit's loader reads the calling convention from the first
    object's attributes.
- `share/licenses/`: the licences of everything above.

## Alignment checks

Include the aligned runtime's `target.mk` and add
`NBT_TARGET_ALIGN_CHECK_FLAGS` to your C and C++ test build. The flags make
Clang trap at a misaligned dereference or alignment assumption without a
sanitizer library. The NBT SDK applies them with `NBT_MOD_ALIGN_CHECK=1`.
Run the instrumented build in a strict-alignment VM to also exercise loads
and stores in handwritten assembly.

## Licences

- The tools, compiler-rt, libc++, libc++abi and libunwind: Apache-2.0 WITH
  LLVM-exception (`share/licenses/llvm-project/`). By the exception, a payload
  that contains these runtime libraries owes no attribution for them.
- picolibc: BSD-style licences (`share/licenses/picolibc/`). Every payload
  contains picolibc: ship these notices with it.
- The NBT C library headers, the QNX target's headers, `crt1.o`, the link
  stubs, `libnbtqnx.a`, `libnbtlinux.a`: MPL-2.0 (`share/licenses/nbt-toolchain/`).
- glibc's headers: LGPL-2.1-or-later (each file says so; source: Ubuntu's
  `eglibc` 2.15-0ubuntu20.2). The Linux headers: GPL-2.0 with the system-call
  note, which leaves programs that use them alone (source: Ubuntu's `linux`
  3.8.0-35.50). A program built with them contains no code under either.
- zlib's headers: the zlib licence (in `zlib.h`; from Ubuntu's `zlib` 1.2.8).
- OpenSSL's headers: the OpenSSL and SSLeay licences
  (`share/licenses/openssl/`).

Not affiliated with or endorsed by BlackBerry Limited or BMW AG. QNX is a
trademark of BlackBerry Limited; BMW and NBT are trademarks of BMW AG.

## Hosts

Linux x86-64 with glibc 2.28 or newer, macOS 11 or newer on Apple silicon,
Windows 10 or newer on x86-64 (the SDK's makefiles run under MSYS2).

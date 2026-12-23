#!/usr/bin/env python3
# SPDX-License-Identifier: MPL-2.0
"""Link stubs of the head unit's shared libraries, for the QNX 6.5 and Linux targets.

A program built for the car links against these stubs: each has the real
library's SONAME and exports its symbols, but holds no code, so the program
records what it needs and the car's own library provides it at run time.

  qnx-stubs.py build --lists qnx/stubs --llvm-bin BIN --out DIR [--cpu arm|x86|linux]
      writes DIR/lib<name>.so for every qnx/stubs/<soname>.syms; with
      several --lists, a later directory's list replaces an earlier one's
      (qnx/stubs-x86: the original NBT's libraries, where they differ)

  qnx-stubs.py extract --readelf llvm-readelf --out qnx/stubs LIB...
      (maintainers, with copies of the car's libraries) rewrites the lists:
      one line per exported symbol, "F name" for code, "O name size" for data,
      "T name size" for thread-local data (Linux). A library whose symbols have
      versions (Linux) keeps the default one: "F name@@GLIBC_2.4". The same
      library given more than once, from several firmware versions, keeps what
      all of them export.

The lists hold names and sizes only, never anything of the libraries.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path


def soname_of(readelf, lib):
    out = subprocess.run([readelf, "-d", str(lib)], check=True, capture_output=True, text=True).stdout
    m = re.search(r"\(SONAME\)\s+Library soname: \[([^\]]+)\]", out)
    return m.group(1) if m else Path(lib).name


# The car's libraries carry (and export) GCC's unwinder and C++ support. A
# program gets its own from the toolchain (libunwind, libc++abi): a stub that
# exported them would make the linker bind the program's exceptions to the
# car's copies.
RUNTIME_OWN = re.compile(r"^(_Unwind_|__gnu_|__aeabi_unwind_cpp_pr|__gxx_personality|__register_frame|"
                         r"__deregister_frame|_ZSt|_ZN10__cxxabiv|_ZNSt|__cxa_(?!atexit$|finalize$))")


# Marks the linker leaves in every library.
LINKER_OWN = {"_end", "_edata", "_init", "_fini", "__end__", "_bss_end__", "__bss_end__", "__bss_start",
              "__bss_start__"}


def exports(readelf, lib):
    """The library's exported symbols, as lines of its list."""
    dyn = subprocess.run([readelf, "--dyn-syms", "-W", str(lib)], check=True,
                         capture_output=True, text=True).stdout
    lines = set()
    for row in dyn.splitlines():
        f = row.split()
        # Num: Value Size Type Bind Vis Ndx Name
        if len(f) < 8 or not f[0].endswith(":") or f[6] == "UND":
            continue
        name, _, version = f[7].partition("@")
        if f[4] not in ("GLOBAL", "WEAK") or not name or RUNTIME_OWN.match(name):
            continue
        # An old version kept for old programs ("name@V"): new ones never link it.
        if version and not version.startswith("@") or version == "@GLIBC_PRIVATE":
            continue
        if name in LINKER_OWN:
            continue
        name += "@" + version if version else ""
        if f[3] in ("FUNC", "IFUNC"):
            lines.add(f"F {name}")
        elif f[3] == "TLS":
            lines.add(f"T {name} {int(f[2], 0)}")
        elif f[3] in ("OBJECT", "COMMON") and f[6] != "ABS":
            lines.add(f"O {name} {int(f[2], 0)}")
        elif f[3] == "NOTYPE" and f[6] != "ABS":
            lines.add(f"F {name}")
    return lines


def extract(args):
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    lists = {}
    for lib in args.libs:
        soname = soname_of(args.readelf, lib)
        lines = exports(args.readelf, lib)
        lists[soname] = lists.get(soname, lines) & lines
    for soname, lines in lists.items():
        path = out_dir / f"{soname}.syms"
        path.write_text(f"# {soname}: exported symbols (names and sizes), for link stubs\n"
                        + "\n".join(sorted(lines, key=lambda s: s.split()[1])) + "\n")
        print(f"{path}: {len(lines)} symbols")


def link_name(soname):
    """libc.so.3 -> libc.so, liba2i_client.so -> liba2i_client.so."""
    if soname.startswith("ld-linux"):
        return "libld-linux.so"
    m = re.match(r"(lib[^.]+(?:\.[^.0-9][^.]*)*\.so)", soname)
    return m.group(1) if m else soname


# Per CPU: the assembler's preamble, a function's body, the symbol type
# prefix and the target.
CPUS = {
    "arm": ([".syntax unified", ".arm", ".text"], "bx lr", "%", "armv7a-none-eabi"),
    "x86": ([".text"], "ret", "@", "i686-none-elf"),
    "linux": ([".syntax unified", ".arm", ".text"], "bx lr", "%", "armv7-linux-gnueabihf"),
}


def build(args):
    bin_dir = Path(args.llvm_bin)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    preamble, body, t, triple = CPUS[args.cpu]
    lists = {}
    for d in args.lists:
        for syms in Path(d).glob("*.syms"):
            lists[syms.name[:-len(".syms")]] = syms
    for soname, syms in sorted(lists.items()):
        asm = list(preamble)
        data = [".data"]
        tls = ['.section .tdata,"awT",%progbits']
        versions = set()
        for line in syms.read_text().splitlines():
            if not line or line.startswith("#"):
                continue
            f = line.split()
            f[1], _, version = f[1].partition("@@")
            if version:
                versions.add(version)
                asm += [f".symver {f[1]}, {f[1]}@@@{version}"]
            if f[0] == "F":
                asm += [f".globl {f[1]}", f".type {f[1]}, {t}function", f"{f[1]}:", body]
            elif f[0] == "T":
                tls += [f".globl {f[1]}", f".type {f[1]}, {t}tls_object", f".size {f[1]}, {f[2]}",
                        ".balign 4", f"{f[1]}:", f".zero {f[2]}"]
            else:
                size = max(int(f[2]), 1)
                data += [f".globl {f[1]}", f".type {f[1]}, {t}object", f".size {f[1]}, {size}",
                         ".balign 4", f"{f[1]}:", f".zero {size}"]
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "stub.s"
            obj = Path(tmp) / "stub.o"
            src.write_text("\n".join(asm + data + (tls if len(tls) > 1 else [])) + "\n")
            subprocess.run([str(bin_dir / "clang"), f"--target={triple}", "-c", str(src), "-o", str(obj)],
                           check=True)
            target = out_dir / link_name(soname)
            script = []
            if versions:
                script = [f"--version-script={Path(tmp) / 'versions'}"]
                (Path(tmp) / "versions").write_text("".join(f"{v} {{}};\n" for v in sorted(versions)))
            subprocess.run([str(bin_dir / "ld.lld"), "-shared", "--hash-style=both", "-soname", soname,
                            *script, "-o", str(target), str(obj)], check=True)
        print(f"{target} ({soname})")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build")
    b.add_argument("--lists", required=True, action="append")
    b.add_argument("--cpu", choices=sorted(CPUS), default="arm")
    b.add_argument("--llvm-bin", required=True)
    b.add_argument("--out", required=True)
    e = sub.add_parser("extract")
    e.add_argument("--readelf", default="llvm-readelf")
    e.add_argument("--out", required=True)
    e.add_argument("libs", nargs="+")
    args = p.parse_args()
    (build if args.cmd == "build" else extract)(args)


if __name__ == "__main__":
    sys.exit(main())

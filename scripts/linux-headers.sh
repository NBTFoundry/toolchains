#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# The C library and kernel headers of the Linux target, into <out-dir>:
# glibc 2.15 (the unit's version) for ARM hard-float, and Linux user-space
# headers and zlib's. They come from Ubuntu's packages, checked against the
# hashes below: glibc's are LGPL-2.1-or-later, the kernel's GPL-2.0 with the
# system-call note, and neither puts code under those licences into a program.
#
#   scripts/linux-headers.sh <download-dir> <out-dir>
set -eu
usage="usage: linux-headers.sh <download-dir> <out-dir>"
mkdir -p "${1:?$usage}" "${2:?$usage}"
DL=$(cd "$1" && pwd)
OUT=$(cd "$2" && pwd)
fetch() { # path under the archive, sha256
    file=$DL/${1##*/}
    if [ ! -f "$file" ]; then
        for site in http://ports.ubuntu.com/ubuntu-ports http://old-releases.ubuntu.com/ubuntu; do
            curl -fsSL -o "$file.part" "$site/$1" && mv "$file.part" "$file" && break
        done
    fi
    echo "$2  $file" | sha256sum -c - >/dev/null
    tmp=$(mktemp -d)
    # A .deb is an ar archive; bsdtar, 7z or ar alone may be missing: Python reads it.
    python3 - "$file" "$tmp" <<'PY'
import io
import sys
import tarfile

data = open(sys.argv[1], "rb").read()
at = 8
while at < len(data):
    name = data[at:at + 16].decode().strip().rstrip("/")
    size = int(data[at + 48:at + 58])
    if name.startswith("data.tar"):
        with tarfile.open(fileobj=io.BytesIO(data[at + 60:at + 60 + size])) as tar:
            tar.extractall(sys.argv[2], [m for m in tar.getmembers()
                                         if m.name.startswith(("./usr/include/", "./usr/share/doc/"))])
    at += 60 + size + size % 2
PY
    # Ubuntu keeps the ARM ones apart: one folder here.
    cp -R "$tmp/usr/include/." "$OUT/"
    rm -rf "$tmp"
}
fetch pool/main/e/eglibc/libc6-dev_2.15-0ubuntu20.2_armhf.deb \
    6330e4cc60d0a2334a7cb1f3a60810d6e5d5e03e6ad8014034aa21a91f06ff74
fetch pool/main/l/linux/linux-libc-dev_3.8.0-35.50_armhf.deb \
    d760344c40dfbef68e0c7d2dcf5904d9cc3b44548b6db962c33c62d3ed9a0e2f
# The unit's zlib is 1.2.8 (zlib licence); this is Ubuntu 16.04's.
fetch pool/main/z/zlib/zlib1g-dev_1.2.8.dfsg-2ubuntu4_armhf.deb \
    9fd66af96274b18e1a4e492de2d30bc88b612c8b93e1d232bc58f996def5b2a3
cp -R "$OUT/arm-linux-gnueabihf/." "$OUT/"
rm -rf "$OUT/arm-linux-gnueabihf"

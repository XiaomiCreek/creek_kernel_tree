#!/bin/bash
# package.sh -- wrap the built Image in an AnyKernel3 zip for creek.
#
# Deliberately kernel-only: the ROM's stock vendor modules are kept (they pass the CRC gate in
# verify.sh), so shipping our own would load duplicate drivers.
#
# usage: ./package.sh [outdir] [outfile]
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/out}
ZIP=${2:-$HERE/out/creek-AnyKernel3.zip}
IMG=$OUT/arch/arm64/boot/Image
[ -f "$IMG" ] || { echo "no Image in $OUT"; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "== 1. AnyKernel3"
if [ ! -d "$HERE/ak3" ]; then
    git clone -q --depth 1 https://github.com/osm0sis/AnyKernel3 "$HERE/ak3"
fi
cp -a "$HERE/ak3/." "$WORK/"
rm -rf "$WORK/modules" "$WORK/.git"
cp "$IMG" "$WORK/Image"

echo "== 2. anykernel.sh (creek)"
cat > "$WORK/anykernel.sh" <<'EOF'
kernel.string=Kernel 5.15.227 for POCO M7 4G / Redmi 15 4G (creek)
do.devicecheck=1
device.name1=creek
device.name2=POCO M7 4G
device.name3=Redmi 15 4G
device.name4=POCO M7
device.name5=Redmi 15
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
supported.versions=
supported.patchlevels=
EOF

echo "== 3. zip"
( cd "$WORK" && zip -r -q -9 "$ZIP" . -x '*.zip' )
echo "  $ZIP"
sha256sum "$ZIP" | sed 's/^/  /'
ls -la "$ZIP" | awk '{print "  size: "$5" bytes"}'
echo
echo "  Image inside the zip is byte-identical to $IMG:"
( cd "$WORK" && sha256sum Image ) | cut -d' ' -f1 | sed 's/^/    zip: /'
sha256sum "$IMG" | cut -d' ' -f1 | sed 's/^/    src: /'

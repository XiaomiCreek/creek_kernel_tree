#!/bin/bash
# package.sh -- build the AnyKernel3 zip for creek.
#
# Two shapes:
#   ./package.sh <outdir> <image-only>    -> kernel-only zip (Image swap, ROM's modules stay)
#   ./package.sh <outdir> <full> <vdimg>  -> Image + erofs vendor_dlkm.img
#                                            (the 267-module set the CRC gate proved)
#
# The zip flashes with the flow the device actually accepts:
#   split_boot -> flash_boot (creek's boot.img has no ramdisk)
#   + flash_generic vendor_dlkm when a vendor_dlkm.img is present
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/out}
MODE=${2:-image}
VDIMG=${3:-$HERE/vendor_dlkm.img}
NAME=${4:-}
IMG=$OUT/arch/arm64/boot/Image
[ -f "$IMG" ] || { echo "no Image in $OUT"; exit 1; }
KREL=$(cd "$OUT" && make -s kernelrelease 2>/dev/null || echo "5.15.227")
ZIP=${ZIP:-$HERE/creek-${KREL}-Moi-de-Croix-AnyKernel3.zip}

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "== 1. AnyKernel3"
if [ ! -d "$HERE/ak3" ]; then
    git clone -q --depth 1 https://github.com/osm0sis/AnyKernel3 "$HERE/ak3"
fi
cp -a "$HERE/ak3/." "$WORK/"
rm -rf "$WORK/modules" "$WORK/.git"
cp "$IMG" "$WORK/Image"

echo "== 2. anykernel.sh (creek, the flow that flashes)"
cat > "$WORK/anykernel.sh" <<'EOF'
# creek: POCO M7 4G / Redmi 15 4G (Xiaomi, SM6225 khaje)
# boot.img has RAMDISK_SZ=0 (ramdisk lives in init_boot/vendor_boot), so the install
# path is split_boot + flash_boot, never dump_boot.
kernel.string=Kernel 5.15.227-Moi-de-Croix for POCO M7 4G / Redmi 15 4G (creek)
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

BLOCK=boot;
IS_SLOT_DEVICE=1;
Ramdisk_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

. tools/ak3-core.sh;

kver=$(cat /proc/version | awk '{print $3}' | cut -d- -f1)
case "$kver" in
  5.15.*) ui_print " -> ROM is on $kver (5.15 GKI base OK)" ;;
  *)      abort " -> Not a 5.15 GKI ROM ($kver) — aborting" ;;
esac

split_boot;
if [ -f "$SPLITIMG/ramdisk.cpio" ] || [ -d "$SPLITIMG/vendor_ramdisk" ]; then
  unpack_ramdisk;
  write_boot;
else
  flash_boot;
fi;
if [ -f vendor_dlkm.img ]; then
  # erofs vendor_dlkm (267 modules). flash_generic handles AVB (httools) and the
  # logical partition (lptools resize/replace).
  flash_generic vendor_dlkm;
fi;
EOF

if [ "$MODE" = "full" ]; then
    [ -f "$VDIMG" ] || { echo "no vendor_dlkm.img at $VDIMG"; exit 1; }
    cp "$VDIMG" "$WORK/vendor_dlkm.img"
fi

echo "== 3. zip"
( cd "$WORK" && zip -r -q -9 "$ZIP" . -x '*.zip' )
echo "  $ZIP"
sha256sum "$ZIP" | sed 's/^/  /'
ls -la "$ZIP" | awk '{print "  size: "$5" bytes"}'
echo "  Image inside the zip:"
( cd "$WORK" && sha256sum Image ) | sed 's/^/    /'

#!/bin/bash
# build.sh -- build Image + all modules, with the gates that make the result trustworthy.
#
# The two traps this script exists to prevent (both cost a full build each):
#   1. the toolchain MUST be on the make command line. kbuild assigns CC itself, so an exported
#      CC is silently ignored and Kconfig records gcc + LTO_NONE + CFI off -> a kernel that
#      cannot load a single stock module.
#   2. CONFIG_WERROR must be off: the BSP produces real warnings under clang 14.
#
# usage: ./build.sh [srcdir] [outdir] [jobs]
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${1:-$HERE/rebuild/micode}
OUT=${2:-$HERE/out}
J=$(nproc)
VARIANT=${VARIANT:-vanilla}   # vanilla | ksunext (adds config/ksunext.config)
[ $# -ge 3 ] && J=$3

TC=${TC:-$(cd "$HERE/.." && pwd)/toolchains/clang-r450784e/bin}
[ -x "$TC/clang" ] || { echo "toolchain missing: $TC/clang (run fetch.sh)"; exit 1; }

LOCALVERSION=
TV=(CC="$TC/clang" LD="$TC/ld.lld" AR="$TC/llvm-ar" NM="$TC/llvm-nm"
    OBJCOPY="$TC/llvm-objcopy" OBJDUMP="$TC/llvm-objdump" STRIP="$TC/llvm-strip"
    READELF="$TC/llvm-readelf" LLVM_IAS=1 ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-)

cd "$SRC"
mkdir -p "$OUT"

echo "== 1. configure"
make O="$OUT" "${TV[@]}" gki_defconfig >/dev/null
"$SRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" \
        arch/arm64/configs/vendor/creek_GKI.config >/dev/null 2>&1
if [ "$VARIANT" = "ksunext" ]; then
    "$SRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" "$HERE/../config/ksunext.config" >/dev/null 2>&1
else
    "$SRC/scripts/config" --file "$OUT/.config" -d KSU -d KSU_SUSFS
fi
"$SRC/scripts/config" --file "$OUT/.config" -e SCHED_BORE
"$SRC/scripts/config" --file "$OUT/.config" --set-str LOCALVERSION "-XiaomiCreek"
"$SRC/scripts/config" --file "$OUT/.config" -d LOCALVERSION_AUTO
"$SRC/scripts/config" --file "$OUT/.config" -d WERROR
make O="$OUT" "${TV[@]}" olddefconfig >/dev/null

echo "== 2. hard gate: refuse to build a kernel that cannot load stock modules"
grep -q '^CONFIG_CC_IS_CLANG=y' "$OUT/.config"      || { echo "FAIL: gcc, not clang"; exit 9; }
grep -q '^CONFIG_CFI_CLANG=y' "$OUT/.config"        || { echo "FAIL: CFI off"; exit 9; }
grep -q '^CONFIG_LTO_CLANG_FULL=y' "$OUT/.config"   || { echo "FAIL: not full LTO"; exit 9; }
echo "  CC_IS_CLANG=y  CFI_CLANG=y  LTO_CLANG_FULL=y  CLANG_VERSION=$(sed -n 's/^CONFIG_CLANG_VERSION=//p' "$OUT/.config")"

echo "== 3. build (-j$J)"
make -j "$J" O="$OUT" "${TV[@]}" Image modules 2>&1 | tail -5

echo "== 4. gates on the artefact"
IMG=$OUT/arch/arm64/boot/Image
[ -f "$IMG" ] || { echo "FAIL: no Image"; exit 9; }
layout=$(modprobe --dump-modversions "$OUT/net/wireless/cfg80211.ko" | awk '/module_layout/{print $1}')
[ "$layout" = "0x0222dd63" ] && echo "  module_layout 0x0222dd63 (matches stock)" \
    || { echo "FAIL: module_layout $layout (want 0x0222dd63)"; exit 9; }
echo "  Image  $(sha256sum "$IMG" | cut -d' ' -f1)  $(stat -c%s "$IMG") bytes"
echo "  modules $(find "$OUT" -name '*.ko' | wc -l)"
echo "  release $(make -s O="$OUT" "${TV[@]}" kernelrelease)"
echo "== done. ./package.sh to make the AnyKernel3 zip"

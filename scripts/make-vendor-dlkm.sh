#!/bin/bash
# make-vendor-dlkm.sh -- build the erofs vendor_dlkm.img from the built module set.
#
# The image carries exactly the device's 267 vendor_dlkm names. 225 are built from source
# in this repo (kernel + techpacks + the gap-closure set), 42 stay stock HyperOS binaries
# (no source anywhere; see prebuilts/). The 98 early modules in the vendor_boot ramdisk are
# NOT in this image: they are stock and stay stock, so a late module that imports a symbol
# they export must match the stock CRC — that is the gate that decides which modules are
# ours vs stock (see docs/anykernel3.md).
#
# usage: ./make-vendor-dlkm.sh <outdir> <stockdir> <outfile>
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/out}
STOCK=${2:-$HERE/prebuilts}
OUTFILE=${3:-$HERE/vendor_dlkm.img}

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/etc" "$W/lib/modules"

echo "== 1. modules: ours from the build + stock from prebuilts"
# 1a. everything the build produced (out/ + the gap-closure modules built in src/)
find "$OUT" -name '*.ko' | while read -r k; do
    b=$(basename "$k")
    cp -a "$k" "$W/lib/modules/$b"
done
find "$HERE/../src" -name '*.ko' | while read -r k; do
    b=$(basename "$k")
    [ -f "$W/lib/modules/$b" ] || cp -a "$k" "$W/lib/modules/$b"
done
# 1b. the stock set overrides ours (they are the ones the gate keeps as stock)
find "$STOCK" -name '*.ko' | while read -r k; do
    b=$(basename "$k")
    cp -af "$k" "$W/lib/modules/$b"
done
# strip debug info (the build leaves ~90% of the size in .debug)
for k in "$W"/lib/modules/*.ko; do
    llvm-strip --strip-debug "$k" 2>/dev/null || strip --strip-debug "$k" 2>/dev/null || true
done
N=$(find "$W/lib/modules" -name '*.ko' | wc -l)
echo "  modules staged: $N"

echo "== 2. the gate: 0 kernel CRC mismatches, 0 module-to-module mismatches"
python3 - "$W/lib/modules" "$OUT" <<'PYEOF'
import sys, os, subprocess, glob
d, outdir = sys.argv[1], sys.argv[2]
names = [os.path.basename(p) for p in glob.glob(d + "/*.ko")]
dup = {n for n in names if names.count(n) > 1}
assert not dup, f"duplicates: {dup}"
kv = {}
for line in open(os.path.join(outdir, "vmlinux.symvers")):
    f = line.split("\t")
    if len(f) > 1: kv[f[1].strip()] = int(f[0].strip(), 16) & 0xFFFFFFFF
def versions(p):
    out = subprocess.run(["modprobe", "--dump-modversions", p], capture_output=True, text=True).stdout
    dd = {}
    for l in out.splitlines():
        b = l.split("\t")
        if len(b) == 2:
            try: dd[b[1].strip()] = int(b[0].strip(), 16) & 0xFFFFFFFF
            except ValueError: pass
    return dd
def exports(p):
    out = subprocess.run(["nm", "-p", "--defined-only", p], capture_output=True, text=True).stdout
    dd = {}
    for l in out.splitlines():
        q = l.split()
        if len(q) == 3 and q[2].startswith("__crc__"):
            try: dd[q[2][6:]] = int(q[0], 16) & 0xFFFFFFFF
            except ValueError: pass
    return dd
exp = {}
for p in glob.glob(d + "/*.ko"):
    for s, c in exports(p).items(): exp.setdefault(s, c)
bad = 0
for p in glob.glob(d + "/*.ko"):
    m = os.path.basename(p)
    for s, crc in versions(p).items():
        if s in kv:
            if kv[s] != crc: bad += 1; print("  KERNEL-MISMATCH", m, s)
        elif s in exp:
            if exp[s] != crc: bad += 1; print("  CROSS-MISMATCH", m, s)
print(f"  modules={len(names)} duplicates=0 crc_mismatch={bad}")
assert bad == 0
PYEOF
echo "  gate passed"

echo "== 3. depmod"
depmod -b "$W" 5.15.227 2>/dev/null || true
for f in modules.dep modules.softdep modules.alias modules.load; do
    [ -f "$W/lib/modules/5.15.227/$f" ] && cp -a "$W/lib/modules/5.15.227/$f" "$W/lib/modules/$f"
done

echo "== 4. erofs image (the ROM's options: -zlz4hc,9 -C16384 -E legacy-compress)"
cat > "$W/file_contexts" <<'EOF'
/vendor_dlkm(/.*)?    u:object_r:vendor_file:s0
/vendor_dlkm/etc(/.*)?    u:object_r:vendor_configs_file:s0
EOF
for f in build.prop NOTICE.xml.gz fs_config_dirs fs_config_files; do
    [ -f "$STOCK/../etc/$f" ] && cp -a "$STOCK/../etc/$f" "$W/etc/" || true
done
mkfs.erofs -zlz4hc,9 -C16384 -b4096 -E legacy-compress --all-root \
    --mount-point=/vendor_dlkm --file-contexts="$W/file_contexts" \
    -U 00000000-0000-0000-0000-000000000000 \
    "$OUTFILE" "$W" 2>&1 | tail -2
echo "  wrote $OUTFILE"
fsck.erofs "$OUTFILE" >/dev/null 2>&1 && echo "  fsck: ok"
ls -la "$OUTFILE" | awk '{print "  size: "$5}'

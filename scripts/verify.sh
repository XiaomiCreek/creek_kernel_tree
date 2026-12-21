#!/bin/bash
# verify.sh -- the gate that decides whether the build can run on the real device.
#
# A build can be green and still refuse every vendor module: the only question that matters is
# whether the stock modules' imports FROM THE KERNEL IMAGE match this kernel's CRC table.
# Module-to-module symbols do not cross the boundary, because on the device every module is
# stock (the zip swaps only the Image) -- comparing against our own module set is a wrong test
# and wrongly reported 4 refusals once.
#
# usage: ./verify.sh [outdir] [stockdir]
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/out}
STOCK=${2:-$HERE/stock-ko}

say() { printf '\033[1m%s\033[0m\n' "$*"; }
TC=${TC:-$(cd "$HERE/.." && pwd)/toolchains/clang-r450784e/bin}

say "1. the built kernel"
[ -f "$OUT/vmlinux.symvers" ] || { echo "  no vmlinux.symvers in $OUT"; exit 1; }
echo "  exports: $(wc -l < "$OUT/vmlinux.symvers")"
echo "  image  : $(sha256sum "$OUT/arch/arm64/boot/Image" | cut -d' ' -f1)"

say "2. stock modules vs the kernel image (the boot gate)"
if [ ! -d "$STOCK" ] || [ -z "$(ls -A "$STOCK" 2>/dev/null)" ]; then
    echo "  no stock modules in $STOCK"
    echo "  fetch them from the firmware dump, e.g.:"
    echo "    git clone --depth 1 https://github.com/HexaUnion/redmi_creek_dump && \\"
    echo "    cp redmi_creek_dump/vendor_dlkm/lib/modules/*.ko $STOCK/"
    exit 2
fi
python3 - "$OUT" "$STOCK" <<'PY'
import os, subprocess, sys
out, stock = sys.argv[1], sys.argv[2]
kv = {}
for line in open(os.path.join(out, "vmlinux.symvers")):
    p = line.split("\t")
    if len(p) > 1: kv[p[1]] = p[0].lower()
ok = bad = 0
for f in sorted(os.listdir(stock)):
    if not f.endswith(".ko"): continue
    d = subprocess.run(["modprobe","--dump-modversions",os.path.join(stock,f)],
                       capture_output=True, text=True).stdout
    mism = []
    for line in d.splitlines():
        b = line.split("\t")
        if len(b) == 2 and b[1].strip() in kv and kv[b[1].strip()] != b[0].strip().lower():
            mism.append(b[1].strip())
    if mism:
        bad += 1
        print(f"  REFUSED {f}: {', '.join(mism[:3])}")
    else:
        ok += 1
print(f"\n  {ok} load, {bad} refuse")
sys.exit(0 if bad == 0 else 9)
PY
rc=$?

say "3. the modules this tree builds"
n=$(find "$OUT" -name '*.ko' | wc -l)
echo "  $n kernel modules"
echo "  module_layout $(modprobe --dump-modversions "$OUT/net/wireless/cfg80211.ko" | awk '/module_layout/{print $1}')"

say "4. verdict"
if [ $rc -eq 0 ]; then
    echo "  PASS: every stock module's CRCs match this kernel -> a kernel-only swap boots"
else
    echo "  FAIL: at least one stock module would refuse to load";
fi
echo
echo "  Not proven by this gate: that the kernel itself boots. CRC parity is ABI parity."
exit $rc

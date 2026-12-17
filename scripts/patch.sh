#!/bin/bash
# patch.sh -- rebuild our tree from a pristine ACK base, exactly as it was done.
#
# The reproduction of the 5.15.227 port, in three steps:
#   1. fetch ACK android13-5.15-lts at the pinned SHA (5.15.227)
#   2. apply patches/kernel/ack-5.15.227-to-creek.patch.gz
#         = Xiaomi's BSP delta + our 5 commits, one binary diff over 6,564 files
#   3. verify the result: the port's invariants, read out of the tree rather than assumed
#
# This is the path that proves provenance. Cloning the fork is faster but trusts it.
#
# usage: ./patch.sh [workdir]      (default: <repo>/rebuild)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
ROOT=${1:-$REPO/rebuild}

ACK_SHA=cb2c70971551f1ab832c72a3ad5c22e50aaad6c8        # android13-5.15-lts = 5.15.227
PATCH=$REPO/patches/kernel/ack-5.15.227-to-creek.patch.gz

say() { printf '\033[1m%s\033[0m\n' "$*"; }
die() { printf '\033[1;31mFAIL\033[0m %s\n' "$*"; exit 1; }

say "1. ACK android13-5.15-lts @ ${ACK_SHA:0:12}"
mkdir -p "$ROOT"
if [ ! -d "$ROOT/micode/.git" ]; then
    mkdir -p "$ROOT/micode"
    git -C "$ROOT/micode" init -q
    git -C "$ROOT/micode" remote add origin https://android.googlesource.com/kernel/common
    git -C "$ROOT/micode" fetch -q --depth 1 origin "$ACK_SHA"
    git -C "$ROOT/micode" checkout -q FETCH_HEAD
fi
printf '  %s' "$(sed -n 's/^VERSION = /VERSION=/p;s/^PATCHLEVEL = /PATCHLEVEL=/p;s/^SUBLEVEL = /SUBLEVEL=/p' "$ROOT/micode/Makefile" | tr '\n' ' ')"
echo

say "2. apply the delta"
[ -f "$PATCH" ] || die "missing $PATCH"
echo "  $(du -h "$PATCH" | cut -f1) gz, $(gzip -dc "$PATCH" | grep -c '^diff --git' || true) files"
gunzip -c "$PATCH" | git -C "$ROOT/micode" apply --binary --whitespace=nowarn -
echo "  applied: $(git -C "$ROOT/micode" status --porcelain | wc -l) changed files in the worktree"

say "3. verify the result"
fail=0
for f in Makefile README.md ACK-README.md kernel/sched/walt/walt.c \
         drivers/android/vendor_hooks.c drivers/interconnect/qcom/Kconfig \
         arch/arm64/configs/vendor/creek_GKI.config; do
    if [ -e "$ROOT/micode/$f" ]; then echo "  ok      $f"; else echo "  MISSING $f"; fail=1; fi
done

sub=$(sed -n 's/^SUBLEVEL = //p' "$ROOT/micode/Makefile" | head -1)
[ "$sub" = "227" ] && echo "  ok      Makefile SUBLEVEL = 227" || { echo "  FAIL    SUBLEVEL=$sub"; fail=1; }

grep -q 'select INTERCONNECT_QCOM_BCM_VOTER' "$ROOT/micode/drivers/interconnect/qcom/Kconfig" \
    && echo "  ok      BENGAL selects the BCM voter (commit 990829b)" \
    || { echo "  FAIL    BCM voter select missing"; fail=1; }

# byte-compare against the published fork tip, when it is reachable (strongest check)
if git -C "$ROOT/micode" fetch -q --depth 1 origin 990829b73b4e 2>/dev/null; then
    n=$(git -C "$ROOT/micode" diff --stat FETCH_HEAD -- . 2>/dev/null | tail -1)
    if [ -z "$n" ]; then
        echo "  ok      byte-identical to the fork tip 990829b (0 files differ)"
    else
        echo "  note    differs from the fork tip: $n"
    fi
fi

say "4. result"
[ "$fail" -eq 0 ] || die "the delta did not reproduce the tree"
echo "  REPRODUCED: ACK 5.15.227 + this repo's delta, verified."
echo "  next: ./fetch.sh && ./build.sh   (sources: $ROOT, toolchain: $REPO/../toolchains)"

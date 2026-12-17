# kernel-creek-tree

Complete, reproducible source for **Xiaomi `creek`** — POCO M7 4G / Redmi 15 4G, Snapdragon 685
(SM6225 "khaje") — on **Linux 5.15.227** (Android13-5.15 KMI generation 8).

Everything needed to rebuild the kernel `Image`, its 287 modules, and the out-of-tree techpacks
from pinned sources, with the gates that prove the result can load the device's modules.

```
$ ./scripts/fetch.sh     # every component at its pinned SHA + the drop's own compiler
$ ./scripts/patch.sh     # ACK 5.15.227 + this repo's delta, then verify invariants
$ ./scripts/build.sh     # Image + modules, with hard gates
$ ./scripts/verify.sh    # do the device's stock modules still load into this kernel?
$ ./scripts/package.sh   # AnyKernel3 zip (kernel only)
```

## What is pinned, and where it comes from

| component | source | branch | sha |
|---|---|---|---|
| kernel | `MiCode/Xiaomi_Kernel_OpenSource` (+ our fork) | `creek-v-oss` → `creek-5.15.227` | `990829b73b4e` |
| device tree | `kernel_devicetree` | `creek-v-oss` | `876ee3310648` |
| build | `kernel_build` | `creek-v-oss` | `7bb6787d162a` |
| camera | `vendor_qcom_opensource_camera-kernel` | `creek-v-oss` | `391e8c12695e` |
| audio | `vendor_qcom_opensource_audio-kernel` | `creek-v-oss` | `ffd03993fcbb` |
| data | `vendor_qcom_opensource_data-kernel` | `creek-v-oss` | `671aa1927634` |
| wlan | `vendor_qcom_opensource_wlan` | `creek-v-oss` | `d25196c3ee5e` |
| display | `vendor_opensource_display-drivers` | `creek-v-oss` | `ee8aa3ac08e8` |
| dt-display | `vendor_qcom_proprietary_display-devicetree` | `creek-v-oss` | `f3b9d9f62549` |
| dt-camera | `vendor_qcom_proprietary_camera-devicetree` | `creek-v-oss` | `d9a641fef5a6` |

Base the port was cut from: **ACK `android13-5.15.167_r00`** (`4c8c55d13dfa`) — the BSP's real
base, read from the drop itself (`android/ACK_SHA`, `build.config.common: KMI_GENERATION=8`).
Target: **ACK `android13-5.15-lts` 5.15.227** (`cb2c70971551`).

Compiler: **clang-r450784e = Android clang 14.0.7, build id 8508608** — the exact compiler that
built Xiaomi's drop. `manifest/toolchain.txt` has the URL.

## Why the delta is a patch, not a copy

The kernel tree is 1.3 GB and wlan is 1.6 GB, and both are already published at the SHAs above.
Copying them here would duplicate 2.9 GB and prove nothing. What makes a tree *reproducible* is
knowing which source produced the artefact:

```
ACK 5.15.227  (pinned, fetched from android.googlesource)
     + patches/kernel/ack-5.15.227-to-creek.patch.gz     (6,564 files, 8.2 MB gz)
     = this kernel
```

That patch is Xiaomi's BSP delta **plus** the five commits this project added. `patch.sh` applies
it and then verifies the result, so the tree's provenance is auditable instead of trusted.

**Verified 2026-12-18:** applying that patch to a pristine ACK 5.15.227 produced a tree whose
**71,435 files are byte-identical** to the published fork tip (sha256 compared file by file,
0 differing), with `SUBLEVEL = 227` and the BCM-voter select present.

### The five commits, and what each fixed

| commit | what |
|---|---|
| `9909bfe72ea2` | Xiaomi's squashed BSP drop re-parented onto ACK 5.15.167 — the trick that turns an 804-conflict bogus merge into 72 real ones |
| `6ac6494a4c91` | merge ACK 5.15.227; 72 conflicts, BSP copy kept verbatim |
| `8a77bc127fdb` | clang-14 build fixes: WALT `%llu` cast, implicit-int declarations, strict prototypes, and ACK's `vendor_hooks.c` (the BSP copy predates the fs/blk/asoc/reboot hooks its own callers use, so vmlinux would not link) |
| `47357f4c0cb7` | documents the port and how to rebuild it |
| `990829b73b4e` | `INTERCONNECT_QCOM_BENGAL` selects the BCM voter, so `icc-bcm-voter.ko` exists (a promptless `tristate` cannot be enabled from a config file) |

## The gates (why the numbers here can be believed)

`build.sh` refuses to produce a kernel unless:

```
CONFIG_CC_IS_CLANG=y     CONFIG_LTO_CLANG_FULL=y     CONFIG_CFI_CLANG=y
CLANG_VERSION=140007     module_layout == 0x0222dd63
```

The first three exist because an **exported** `CC` is silently ignored by kbuild: a build that
looks green can be gcc + `LTO_NONE` + CFI off, i.e. a kernel that loads zero stock modules. That
mistake happened once here and cost a full build.

`verify.sh` answers the only question that matters before flashing: *do the device's stock
modules still load?* The correct comparison is stock modules vs **`vmlinux.symvers`** (15,597
exports), never vs our own module set — `qcom_cc_map` and friends are exported by `clk-qcom.ko`,
and on the device every module stays stock. Comparing against our set wrongly reported four
refusals once.

## State (2026-12-18)

| | |
|---|---|
| `Image` | 48,896,512 B, Full LTO + CFI, sha256 `34ab1b197c2e…` |
| kernel modules | 287 `.ko`, `module_layout 0x0222dd63` |
| techpacks | audio **34** `.ko`, camera `camera.ko`, wlan `wlan.ko` (420 imports, 0 unresolved) |
| device coverage | **317 of 363 unique stock modules build (87.3%)** |
| boot gate | **363/363 stock modules match this kernel's CRCs — 0 refuse** |
| not booted | nothing here has run on hardware yet |

### What cannot be rebuilt from public source, and why

- **display (29 modules incl. `msm_drm`)**: `msm/mi_disp/` was never published on `creek-v-oss`,
  and the tree additionally needs Xiaomi's DRM patch. A 103-repo sweep and two
  reverse-engineering passes bounded this; stock `msm_drm.ko` is used. See `docs/`.
- **`msm_kgsl` (GPU)**: no source at all — no `drivers/gpu/msm`, no `config MSM_KGSL`, and no
  graphics/video/bt repo exists in the MiCode org.
- **8 vendor-closed** (TEE/crypto: `qseecom_dlkm`, `smcinvoke_dlkm`, `qce50_dlkm`, …).
- **8 wlan platform chain** (`cnss2`, `icnss2`, …) and **6 IPA**: buildable, not yet done.

## Flashing

`package.sh` produces a kernel-only AnyKernel3 zip. It replaces the `Image` and keeps the ROM's
ramdisk and every vendor module. Flash in a recovery that mounts real block devices, on your boot
slot. If devicecheck reports `error 1`, set `do.devicecheck=0` — POCO M7 4G and Redmi 15 4G are
the same `creek` board. Keep the stock `boot`/`init_boot` for that slot.

## Layout

```
manifest/   components.tsv (pins) · toolchain.txt
patches/    kernel/ack-5.15.227-to-creek.patch.gz · kernel/commits.txt · wlan/ · camera/
config/     creek-5.15.227.config · creek_GKI.config · modules.list.msm.creek · artefacts.txt
scripts/    fetch.sh · patch.sh · build.sh · verify.sh · package.sh
docs/       module coverage · boot gate · display reverse-engineering outcome
```

## Licence

The kernel and vendor trees keep their own licences (GPL-2.0; wlan is dual BSD/GPL). This repo
adds only the manifest, the delta patches and the tooling.

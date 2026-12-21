# creek-oss — Linux 5.15.227 for POCO M7 4G / Redmi 15 4G

**Xiaomi `creek`** (POCO M7 4G / Redmi 15 4G, Snapdragon 685 / SM6225 "khaje") kernel and
module set, brought to **Linux 5.15.227** (ACK `android13-5.15-lts`), **booted** on
Evolution X 17.0 (2026-12-18).

```
kernel name        5.15.227-Moi-de-Croix
Image              48,896,512 B · Full LTO + CFI · sha256 see config/artefacts.txt
module_layout      0x0222dd63 (matches stock, so every stock module loads)
modules            363 device names: 345 built from source here, 18 stock (no source exists)
boot               ✅ Evolution X 17.0 to home screen
```

## Build it yourself

```bash
git clone -b creek-oss https://github.com/kusonekoworld-max/kernel-creek-tree creek-oss
cd creek-oss
./scripts/fetch.sh        # every component at its pinned SHA + the drop's own compiler
./scripts/patch.sh        # ACK 5.15.227 + this repo's delta, verified
./scripts/build.sh        # Image + modules, with hard gates
./scripts/verify.sh       # do the device's stock modules still load into this kernel?
./scripts/package.sh      # AnyKernel3 zip (Image only, or + erofs vendor_dlkm.img)
```

Or let GitHub do it: **Actions → build creek kernel → Run workflow**, pick

- **variant**: `vanilla` (no root) or `ksunext` (KernelSU-Next + SusFS), and
- **output**: `anykernel` (flashable zip with the 267-module erofs vendor_dlkm) or `image`
  (Image only, the ROM keeps its own modules).

No server needed — the build runs on GitHub's runners.

## What is in the repo

```
manifest/components.tsv   every component pinned: fork, branch, SHA, upstream fallback
manifest/toolchain.txt    clang-r450784e (Android clang 14.0.7, build 8508608) + URL
patches/kernel/           the BSP delta as a patch (8.2 MB gz, 6,564 files, byte-verified)
patches/kernel/10-bore…   BORE 7.0.0 (KABI-safe: ANDROID_KABI_USE on sched_entity)
config/                   the exact .config the artefact was built from + gates
scripts/                  fetch · patch · build · verify · package · make-vendor-dlkm
src/                      the vendored sources (17 trees, see below)
.github/workflows/build.yml  the CI build (variant × output)
```

### src/ — the vendored trees

```
kernel            Linux 5.15.227 + Xiaomi BSP delta + BORE + gap-closure fixes
device-tree       Xiaomi's creek devicetree
build             Xiaomi kernel_build
camera-kernel     camera.ko
audio-kernel      34 modules
data-kernel       dt-display, dt-camera
display-drivers   QC display drivers (msm/mi_disp was never published — msm_drm stays stock)
securemsm-kernel  TEE/crypto: qseecom, smcinvoke, tz_log, qce50, qcedev, qcrypto, qrng, hdcp
graphics-kernel   msm_kgsl (stock binary ships: the donor rebuild breaks the Adreno userspace)
dataipa           IPA: ipam, ipanetm, ipa_clientsm, rndisipam, gsim
datarmnet(+ext)   rmnet_core, rmnet_ctl, rmnet_wlan
mmrm-driver       msm-mmrm, mmrm_test_module
video-driver      msm_video
xiaomi-modules    bootinfo, hardwareinfo, swinfo, mi_memory (donor-source rebuilds, see below)
vendor/qcom/opensource/   symlinks the kernel tree's techpack links resolve through
wlan-platform     symlink to the pinned wlan platform tree (cnss2/icnss2/… — not vendored)
```

**wlan** itself (1.6 GB, 1.4 GB of it Qualcomm's fw-api headers) is pinned in
`manifest/components.tsv`, not vendored: clone it from the fork when you need to rebuild
`wlan.ko`.

## The module split: 345 ours + 18 stock

The device has 363 module names. 98 load from the `vendor_boot` ramdisk (stock, untouched
by any flash), 265 live in `vendor_dlkm`. This repo builds **345 of the 363** from source.

The 18 that stay stock (in `prebuilts/`, with a `MANIFEST.tsv` of sha256 + reason):

| why | modules |
|---|---|
| never published | `msm_drm` (the display layer: `msm/mi_disp` + Xiaomi's DRM patch) |
| GPU userspace contract | `msm_kgsl` — the donor rebuild crashes `surfaceflinger` in `libGLESv2_adreno.so` at EGL init |
| Xiaomi closed | `xiaomi_tp`, `td4376_spi`, `nt36672s_spi`, `lct_tp`, `mi_thermal_interface`, the 6 `millet_*` |
| firmware-bound | `qca_cld3_wlan`, `btpower`, `bt_fm_slim`, `radio-i2c-rtc6226-qca`, `binder_gki` |

Every one was gated symbol-by-symbol against the kernel's `vmlinux.symvers` (15,597
exports): **0 CRC mismatches**, so they load unchanged. The gate that proves it is in
`scripts/make-vendor-dlkm.sh`.

## The gates (why the numbers can be believed)

`build.sh` refuses to produce a kernel unless:

```
CONFIG_CC_IS_CLANG=y     CONFIG_LTO_CLANG_FULL=y     CONFIG_CFI_CLANG=y
module_layout == 0x0222dd63
```

`make-vendor-dlkm.sh` refuses an image whose modules mismatch the kernel image or each
other (per-symbol CRC compare of every staged `.ko`).

The provenance path (`patch.sh`) applies the BSP delta to a pristine ACK 5.15.227 and
byte-compares the result with the published fork: **71,435 files, 0 differ**.

## The gap-closure: 31 modules source-built

The `gap-closure` work (merged from `riza220201/kernel-creek-gap-closure`, continued on
`gap-closure2`) turns the last sourceless modules into source builds, with the 5.15.227
API adaptations each needed. Every module is gated twice: `gate_module.py` (module_layout
0x0222dd63, every import CRC vs the built kernel's symvers + siblings, vermagic) and
`compare_ko_v2.py` (the strict stock-binary equivalence checker: function bodies,
relocations, kCFI typeids, objects, strings, exports + CRC, imports + CRC, modinfo).

| tree | modules | adaptations |
|---|---|---|
| `kernel/clk/qcom` | `dispcc-*`, `gpucc-*` (3+3) | BSP gdsc/common restored so the genksyms CRCs of `struct qcom_cc_desc` exports match stock (122/122) |
| `mmrm-driver` | `msm-mmrm`, `mmrm_test_module` | platform remove callback returns int (5.15 API) |
| `dataipa` | `ipam`, `ipa_clientsm`, `ipanetm`, `rndisipam`, `gsim` | trace `__assign_str` 2-arg, `class_create(THIS_MODULE,)`, `hrtimer_setup` split, int remove callbacks, KHAJE config split from SCUBA |
| `datarmnet`/`datarmnet-ext` | `rmnet_core`, `rmnet_ctl`, `rmnet_wlan` | `rtnl_link_ops` signature, 4-arg `skb_append_pagefrags`, `del_timer`, `atomic_long_inc`, 2-arg `__assign_str`; the KHAJE IPA stub branch dropped (stock links the real IPA path) |
| `securemsm-kernel` | `qseecom`, `smcinvoke`, `qrng`, `qce50`, `qcedev-mod`, `qcrypto-msm`, `tz_log`, `hdcp_qseecom` | `SSG_MODULE_ROOT` + the vendor symlink chain |
| `video-driver` | `msm_video` | `iosys_map`→`dma_buf_map`, V4L2 ctrl which-guards, `vb2_get_num_buffers`, `MODULE_IMPORT_NS(DMA_BUF)` |
| `wlan platform` | `cnss_nl`, `cnss_prealloc`, `cnss_utils`, `wlan_firmware_service`, `icnss2` | `CONFIG_ICNSS2_QMI=y` + `CONFIG_CNSS2_QMI=y` (QMI-less stubs collide with real prototypes) |
| `xiaomi-modules` | `bootinfo`, `hardwareinfo`, `swinfo`, `mi_memory` | donor sources adapted to the stock 5.15.167 dialect (see below) |

### The xiaomi-modules donor rebuilds

Four modules that no Xiaomi tree publishes, rebuilt from donors found by a GitHub sweep
and verified against the stock binaries (disassembly + `compare_ko_v2`):

| module | donor | what it took |
|---|---|---|
| `bootinfo` | dada `ported/bootinfo` (the only tree with the stock's HQ-351356 form) | `snprintf` size 16→15; **`-std=gnu89`** (the 5.15.167 stock kernel dialect — under gnu11 clang inlines a `snprintf` the stock calls). 11/12 bodies byte-identical |
| `hardwareinfo` | dada `ported/hardwareinfo` | builds clean; 8/8 bodies byte-identical |
| `swinfo` | sapphire `xiaomi/opensource/swinfo` | the 46508-byte gzip payload extracted from the stock `.ko` `.rodata` (IKCFG) and regenerated as a `.byte` asm header; `MAX_CMDLINE_PARAM_LEN` 128→64. 8/8 bodies identical |
| `mi_memory` | sapphire 5.15 generation (not dada's 6.6 one) | GKI `ufshcd_*` exports, 5.15 `blk_get_request`/`scsi_req` API, `sdev_ufs_device`, hynix list to the stock's single entry, XBSTOR branch restored, `noinline` on the helpers the stock keeps as calls, `#line` so the BUG_ON lands on the stock's line 1174. 33/38 bodies identical, 54 imports + CRC identical |

Every one: `gate_module.py` **PASS** + imports/exports/modinfo/buildmeta **PASS**. The
remaining compare deltas are thinLTO naming suffixes and the 5.15.167→5.15.227 codegen,
not source differences. The stock `scmversion` is patched back into each `.ko`
(`tools/scm_fix.py`).

## BORE scheduler

BORE 7.0.0 (firelzrd) is applied by the build, from
`patches/kernel/10-bore-7.0.0-515-kabi.patch`: the burst state lives in `sched_entity`'s
GKI KABI-reserved slots via `ANDROID_KABI_USE`, so `module_layout` and every vendor CRC
stay stock. Runtime toggle: `kernel.sched_bore`.

## KernelSU-Next (optional variant)

`variant: ksunext` in the Actions workflow builds KernelSU-Next ("Wild" pershoot
`dev-susfs`, pinned at `54f1011f`, version 33553) with SusFS v2.4.0 (simonpunk
`gki-android13-5.15` @ `9da0b0e` + the 5.15.227 re-anchor `3b42fbea`). The manager pairing
rule applies: pin the kernel-side commit to the same commit the distributed manager is
built from.

## Flashing

AnyKernel3 zip, in OrangeFox (or any recovery that mounts real block devices), A/B aware:

- `image` output: swaps only the `Image`; every vendor module stays stock.
- `anykernel` output: swaps the `Image` **and** flashes the erofs `vendor_dlkm.img`
  (267 modules) via `flash_generic vendor_dlkm`.

creek's `boot.img` has no ramdisk (`RAMDISK_SZ=0`), so the install path is
`split_boot` → `flash_boot`, never `dump_boot`.

## Status

| | |
|---|---|
| boot | ✅ Evolution X 17.0 → home screen (2026-12-18) |
| `Image` | 48,896,512 B, Full LTO + CFI |
| module_layout | `0x0222dd63` (= stock) |
| device coverage | 345 of 363 module names build from source |
| boot gate | 363/363 stock modules match this kernel's CRCs — 0 refuse |
| kernel name | `5.15.227-Moi-de-Croix` |

## Credits

- **riza220201** — the gap-closure work: the 31 modules now source-built, the kernel
  patches (BORE, ntsync, Reflex, ADIOS, BBRv3, creek_balance, kcompressd, le9uo, DS4
  clones), the KernelSU-Next + SusFS recipe, and the OrangeFox device tree this project
  flashes with. https://github.com/riza220201
- **klarnet2009 / dada-closed-modules** — the `ported/bootinfo` and `ported/hardwareinfo`
  donor sources
- **The-Angel-Place-Sapphire / kernel_xiaomi_sapphire-modules** — the `swinfo` and
  `mi_memory` donor sources
- **MiCode / Xiaomi** — the `creek-v-oss` kernel drop and device trees (GPL-2.0)
- **Qualcomm** — the SM6225 kernel and techpack sources (GPL-2.0)
- **osm0sis** — AnyKernel3
- **HexaUnion** — the `redmi_creek_dump` firmware dump the stock modules come from

## Licence

The kernel and vendor trees keep their own licences (GPL-2.0; wlan is dual BSD/GPL). The
`prebuilts/` are Xiaomi's binaries, redistributed as-is for device compatibility — see
`prebuilts/PROPRIETARY.md`.

## Credits & Attribution

- **Koneko (`@kusonekoworld-max`)** — original [`kernel-creek-tree`](https://github.com/kusonekoworld-max/kernel-creek-tree) (`Moi-de-Croix-5.15.227`), ACK 5.15.227 BSP port, BORE 7.0.0 KABI integration, gap-closure module rebuilds, donor `xiaomi-modules` (`bootinfo`, `hardwareinfo`, `swinfo`, `mi_memory`), build/verification gates, and GitHub Actions workflow.
- **MiCode / Xiaomi** — official [`Xiaomi_Kernel_OpenSource`](https://github.com/MiCode/Xiaomi_Kernel_OpenSource) (`creek-v-oss`) base and out-of-tree techpacks.
- **Android Common Kernel (ACK)** — `android13-5.15-lts` (`5.15.227`).
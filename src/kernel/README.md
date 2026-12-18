# creek on Linux 5.15.227: reproducible build

This fork carries the work of bringing Xiaomi's `creek-v-oss` kernel drop (POCO M7 4G /
Redmi 15 4G, Snapdragon 685 / SM6225 "khaje") to **Android13-5.15.227**, and the out-of-tree
module trees rebuilt against it.

| branch | what it is |
|---|---|
| `creek-v-oss` | MiCode's untouched drop, 5.15.167 |
| `creek-167` | the same tree, named for the version it actually is |
| **`creek-5.15.227`** | **the work: ACK 5.15.227 + the BSP delta, builds green** |

## Status

| piece | result |
|---|---|
| kernel `Image` | 48,896,512 B, Full LTO + CFI (`CLANG_VERSION=140007`) |
| kernel modules | **283 `.ko`** |
| `module_layout` | **`0x0222dd63`** = stock's (KMI generation 8) |
| vermagic | `5.15.227 SMP preempt mod_unload modversions aarch64` |
| `Module.symvers` | 17,223 exports |
| audio techpack | **34 `.ko`**, 0 unresolved imports |
| camera techpack | **`camera.ko`** (32.5 MB) |
| wlan techpack | **`wlan.ko`**, 420 imports, 0 unresolved |
| display techpack | **blocked**: `msm/mi_disp/` was never published for creek |

## How the 5.15.227 branch was made, and why not by a plain merge

`creek-v-oss` is **one squashed commit** whose parent holds 5.15.78 content, so `git merge`
picks 5.15.78 as the merge base and produces **804 bogus conflicts**. The honest operation is:

1. take ACK `android13-5.15.167_r00` (`4c8c55d13`) as the base the BSP was actually cut from;
2. make a synthetic commit whose **tree** is the BSP drop and whose **parent** is that base
   (`9909bfe72`, "creek: Xiaomi BSP drop applied on Android13-5.15.167");
3. merge ACK `android13-5.15-lts` (5.15.227) into it: **72 real conflicts**, 20 areas;
4. resolve them by taking the **BSP copy verbatim** (a half-merged driver is not consistent;
   one attempt at hunk-merging `net/qrtr/af_qrtr.c` produced xarray-vs-radix_tree errors).

The upstream hunks skipped in those 72 files are the only content not carried forward.

## Reproducing the build

```bash
# 1. the drop's own compiler: clang-r450784e = Android clang 14.0.7, build id 8508608
#    (the default prebuilts branch pruned it; it lives on a Pixel android13 ref)
curl -sSfL -o clang.tar.gz \
  'https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/heads/android-gs-bluejay-5.10-android13-qpr3/clang-r450784e.tar.gz'

# 2. configure (toolchain MUST be on the make command line: kbuild assigns CC itself,
#    and an exported CC is silently ignored, giving gcc + LTO_NONE + CFI off)
make O=out ARCH=arm64 CC=$TC/clang LD=$TC/ld.lld AR=$TC/llvm-ar NM=$TC/llvm-nm \
     OBJCOPY=$TC/llvm-objcopy LLVM_IAS=1 gki_defconfig
./scripts/kconfig/merge_config.sh -m -O out out/.config \
     arch/arm64/configs/vendor/creek_GKI.config
make O=out ARCH=arm64 <same tool vars> olddefconfig

# 3. build
make -j$(nproc) O=out ARCH=arm64 <same tool vars> Image modules
```

Gates that must hold afterwards:

```
CONFIG_CC_IS_CLANG=y   CONFIG_CLANG_VERSION=140007
CONFIG_LTO_CLANG_FULL=y   CONFIG_CFI_CLANG=y
module_layout == 0x0222dd63
```

## The out-of-tree trees

Each is its own repo here too: `kernel_devicetree`, `kernel_build`,
`vendor_qcom_opensource_{audio,camera,wlan,data}-kernel`,
`vendor_opensource_display-drivers`, `vendor_qcom_proprietary_{display,camera}-devicetree`.

They are built against the kernel out-dir as `techpack/<name>` (the QC `kernel_platform`
layout). Branch `creek-v-oss` in the audio/camera/wlan repos carries the fixes each needed;
see the commit messages, which name the exact vendor-build contract each one restores.

Two of those findings are worth knowing before touching any QC techpack with plain `make`:

* **`cppflags-y` is not a kbuild variable.** Mainline honours `ccflags-y`/`asflags-y` only.
  These trees emit feature defines through `cppflags-y`, so a bare `make M=` build compiles
  *half* the feature set. The symptom is a `.c` that defines a function its own header
  stubs, because the source saw the define and the header did not.
* **bus and feature *object lists* are gated on make variables** (`CONFIG_HIF_PCI`,
  `CONFIG_QCACLD_WLAN_LFR3`, ...), not on the `-D` defines of the same name. Passing only
  the define compiles the callers and not the definitions, and modpost says so.

## Licences

The kernel is GPL-2.0; the vendor trees carry their own (dual BSD/GPL for wlan). This fork
only adds build-adaptation commits; upstream authorship is preserved in every commit that
is not one of ours.

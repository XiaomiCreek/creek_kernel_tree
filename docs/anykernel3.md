# AnyKernel3 zip and the vendor_dlkm erofs image

Final zip: `creek-5.15.227-erofs2-AnyKernel3-20261218.zip`
sha256 `700f550af5eaf1fa951e4aea53337829ee98a6f9230d85b8764df375424f15f7` (release asset).

Contents:
```
Image                   5.15.227, Full LTO + CFI, sha256 34ab1b197c2e…
vendor_dlkm.img         erofs, 267 modules (225 ours + 42 stock)
anykernel.sh            creek devicecheck, BLOCK=boot, A/B, do.modules=0
```

## Install path

creek's boot.img has no ramdisk, so the zip uses `split_boot` → `flash_boot` (never
`dump_boot`). After the boot flash it calls `flash_generic vendor_dlkm`; AK3 points that
at `vendor_dlkm.img` at the zip root and uses `httools` for AVB and `lptools` for the
logical partition.

## Why an erofs image and not loose .ko files

On the phone `/vendor_dlkm` is a read-only erofs logical partition (dm-6) and
`/vendor/lib/modules` is a symlink into it. A recovery push cannot write there, so the
modules ship as a partition image. The image is built with the ROM's own options from
`BoardConfig.mk`:

```
mkfs.erofs -zlz4hc,9 -C16384 -b4096 -E legacy-compress --all-root \
  --mount-point=/vendor_dlkm --file-contexts=file_contexts vendor_dlkm.img vdimg/
```

SELinux labels (read from the device): modules `u:object_r:vendor_file:s0`,
etc `u:object_r:vendor_configs_file:s0`.

## Which modules are ours vs stock

The device has 363 module names. 98 load from the `vendor_boot` ramdisk (stock, untouched)
and 265 from `vendor_dlkm`. The set shipped is the device's exact 267 names in vendor_dlkm:
225 built here (vermagic 5.15.227) and 42 stock (vermagic 5.15.167/5.15.153).

Rules that decided the split, measured with a CRC gate:

- vendor_boot ramdisk modules stay stock; a late module built here that imports a symbol
  they export with a different CRC is flipped to stock (6 clock controllers:
  dispcc/gpucc × khaje/scuba/sm6115).
- stock `ufs_qcom.ko` needs stock `ufshcd-crypto-qti.ko` (CRC pair).
- **stock `msm_kgsl.ko`**: the donor rebuild crashed `surfaceflinger` in
  `libGLESv2_adreno.so` at EGL init (23 tombstones, null deref). Stock kgsl ships instead;
  `llcc-qcom.ko` is no longer needed once kgsl is stock.

Gate on the shipped files + the stock early set: 0 kernel CRC mismatches against
`vmlinux.symvers` (15,597 exports), 0 module-to-module CRC mismatches, 0 missing exporters.

## Status

**BOOTS.** Evolution X 17.0 boots to the home screen on this image + kernel (2026-12-18).

- Recovery boot on 5.15.227 was already clean (display, touch, camera probe; 292 modules).
- The first ROM boot stalled at the MI logo: 23 tombstones, all `surfaceflinger` SIGSEGV in
  `libGLESv2_adreno.so` at EGL init (null deref) with the donor-rebuilt `msm_kgsl.ko`.
- With the stock `msm_kgsl.ko` the device boots; the MI-logo stall is gone.

So the 5.15.227 kernel + this 267-module vendor_dlkm image is a working configuration.
Battery, thermal and SoC behaviour are unmeasured.

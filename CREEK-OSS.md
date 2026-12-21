# `creek-oss`: the branch with the sources in it

`main` is the reproducible manifest (pins + delta + scripts). This branch vendors the trees, so
you can read and build the whole device kernel without fetching anything:

```
src/
  kernel                  Linux 5.15.227 + the Xiaomi BSP delta (the project's tree)
  device-tree             Xiaomi's creek devicetree
  build                   Xiaomi's kernel_build
  camera-kernel           QC camera kernel (camera.ko builds)
  audio-kernel            QC audio kernel (34 modules build)
  data-kernel             QC data kernel
  display-drivers         QC display drivers (blocked: Xiaomi's mi_disp never published)
  dt-display, dt-camera   proprietary devicetrees
  securemsm-kernel        TEE/crypto: all 8 modules build
  graphics-kernel         msm_kgsl.ko builds (GPU)
  dataipa, datarmnet      IPA / rmnet sources
  mmrm-driver, video-driver
```

Not vendored, pinned in `manifest/components.tsv` instead: **wlan** (1.6 GB, of which 1.4 GB is
Qualcomm's fw-api headers). Clone it from the fork at the pinned SHA when you need it.

Build: `scripts/build.sh` for the kernel; each `src/<techpack>` has its own Kbuild, invoked as
`make -C src/kernel M=src/<techpack> ...` with the variables documented in the project reports.

## `prebuilts/` — the 17 modules that cannot be built from source

These are Xiaomi's own `.ko` files, kept so a custom ROM build has every module the device uses:

```
prebuilts/display/         msm_drm, msm_video          (your whole display path)
prebuilts/touch/           xiaomi_tp, td4376_spi, nt36672s_spi, lct_tp
prebuilts/xiaomi-feature/  mi_memory, mi_thermal_interface
prebuilts/millet/          millet_{binder,core,hs,oem_cgroup,pkg,sig}
prebuilts/info/            swinfo, hardwareinfo, bootinfo
prebuilts/MANIFEST.tsv     sha256 + size + vermagic + module_layout + why it is a blob
prebuilts/PROPRIETARY.md   what they are and what that means for redistribution
```

**They are proprietary binaries, not source.** Every one was measured loadable into the OSS
kernel (0 CRC mismatches against `vmlinux.symvers`), which is why a kernel-only swap keeps
display, touch and fingerprint working. Nothing in `src/` shadowed them when this was written:
a check (`172-chk.py`) removes any prebuilt whose name we can also build, so the ROM never gets
two drivers for one job.


## AnyKernel3 (erofs vendor_dlkm)

The flashable package is `docs/anykernel3.md`. `prebuilts/` now holds the 46 stock
binaries that ship in the vendor_dlkm image (17 originally + 29 more: 6 clock controllers,
msm_kgsl, wlan platform, rmnet/ipa, bt, and other stock-only modules). Each is listed in
`prebuilts/MANIFEST.tsv` with its reason.

The module split (225 ours, 42 stock) is the result of a CRC consistency gate; the same
gate proved a donor-built `msm_kgsl.ko` breaks `surfaceflinger` on the Adreno userspace,
so stock `msm_kgsl.ko` is used. The device **boots** on this configuration (Evolution X 17.0, home screen reached 2026-12-18).

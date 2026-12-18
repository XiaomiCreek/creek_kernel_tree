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

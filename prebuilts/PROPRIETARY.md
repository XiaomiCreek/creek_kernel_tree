# prebuilts/ — proprietary modules, not source

These are **Xiaomi's prebuilt `.ko` files**, extracted from stock HyperOS 3 firmware for `creek`
(POCO M7 4G / Redmi 15 4G). They are here so a custom ROM build has every module the device
actually uses in one place.

**They are not open source and they are not built by this repo.** The kernel sources in `src/`
are the OSS part; these are binaries whose corresponding source Xiaomi has not published. GPLv2
obligations for these binaries sit with whoever redistributes a ROM containing them, not with this
tree's source content.

## Why each one is here and not in `src/`

The project measured this rather than assuming it:

- A 103-repository sweep for the Xiaomi display layer (`msm/mi_disp`) found **0** compatible
  sources.
- Two reverse-engineering passes over the shipped `msm_drm.ko` bounded what could be
  reconstructed: the layer calls 30 functions the OSS tree does not contain, and the OSS tree
  additionally needs Xiaomi's private DRM patch (3 structs) to compile at all.
- The vendor trees MiCode *does* publish (`creek-v-oss`) contain no `msm/mi_disp`, no touch layer
  and no millet layer.

`MANIFEST.tsv` records each file's sha256, size, vermagic and `module_layout`, plus the specific
reason it could not be rebuilt.

## Which are verifiably loadable into the OSS kernel

All of them. Each was gated symbol-by-symbol against the OSS kernel's `vmlinux.symvers`
(15,597 exports): **0 CRC mismatches**. See the project report
`creek-stock-covers-the-rest.md`. That proves the ABI, not the behaviour.

## If you are building a ROM

Copy these into your `vendor_dlkm`/`vendor_boot` module set as your device tree's
`extract-files` flow would. They are versioned to stock HyperOS 3 (`vermagic 5.15.167`,
`module_layout 0x0222dd63`), which is KMI generation 8 — the same generation the OSS kernel
builds.

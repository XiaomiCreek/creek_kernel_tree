# creek on Linux 5.15.227 — AnyKernel3 (kernel only)

Built from this branch (`creek-5.15.227`). **Replaces only the kernel `Image`**; the ROM keeps
its stock HyperOS ramdisk and all vendor modules.

## Verified before packaging

- `Image` inside the zip is **byte-identical** to the built one (sha256 `34ab1b197c2e…`)
- `Image` is the 5.15.227 Full-LTO + CFI build (`CLANG_VERSION=140007`)
- `module_layout` of the build matches stock: **`0x0222dd63`** (KMI generation 8)
- stock modules **cannot** be rejected by signature: `kernel/module.c:2982` returns 0 from
  `module_sig_check()` when `CONFIG_MODULE_SIG_PROTECT` is set (the GKI behaviour, "do not
  prevent loading of unsigned modules"), and `MODULE_SIG_FORCE` is off

## Not in this zip, on purpose

Built, gated, but **not shipped**: 283 kernel modules, 34 audio modules, camera, wlan. The stock
HyperOS module set is used for now (as decided) so no duplicate drivers are loaded.

## Not validated on hardware

Nothing here has booted. Every module was gated (`module_layout`, unresolved imports, vermagic)
but a first boot is still the missing proof. Keep the stock `boot`/`init_boot` images for your
slot at hand.

## Flash

AnyKernel3 zip through a recovery that mounts the real block devices (OrangeFox/TWRP), on the
slot you boot from. If the device check reports `error 1`, set `do.devicecheck=0` — the Redmi 15
4G and POCO M7 4G are the same `creek` board.

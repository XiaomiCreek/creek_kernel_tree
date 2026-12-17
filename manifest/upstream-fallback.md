Every component is on two hosts. If `kusonekoworld-max/*` disappears, `fetch.sh` falls back to
MiCode's original repo and `patch.sh` re-applies the delta from `patches/`.

| component | upstream | what the fork adds |
|---|---|---|
| kernel | MiCode/Xiaomi_Kernel_OpenSource @ creek-v-oss (cc7888501) | the 5 commits and ACK 5.15.227 |
| all others | MiCode/<repo> @ creek-v-oss | nothing (audio, data, dt, dt-display, dt-camera) or one commit (wlan, camera) |

`kernel_build`, `kernel_devicetree` and the two proprietary devicetrees are byte-identical to
MiCode's; only their fork exists for convenience.

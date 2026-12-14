# C3 - evidence from the port's running 4.19 kernel

C3 = the kernel in C2's `boot.img`. Its source is not public, so everything here is from the image itself.

## How obtained

| Artifact | Method | File |
|---|---|---|
| Kernel image | AOSP `unpack_bootimg.py` on C2 `firmware/boot.img` | `_ref/unpacked_boot/kernel` |
| IKCONFIG | searched `IKCFG_ST`/`IKCFG_ED` at 40506640/40545706, gzip-decompressed | `_ref/port_config.txt` (175,027 B) |
| Driver strings | byte-pattern counts in the kernel image | this document |
| Vendor modules/HALs/rc | EROFS extraction of C2 `vendor_b`/`odm_b` | `_ref/port_vendor`, `_ref/port_odm` |

## Identity - INFERRED

`4.19.325-cip131-st15-perf-gc25392a8cc67-dirty+`, clang 20.1.8 (Ubuntu), built by `joeyzhu@ubuntu`.
The `-cip131-st15-perf` suffix is the LineageOS SM8250 4.19.325-CIP family scheme (public lmi/umi kernels use the same suffix at `71b13e62f057`). Commit `c25392a8cc67` was not found publicly, so the exact source is UNKNOWN. Licence: GPL-2.0 (kernel).

## Built-ins vs C1 modules

| Component | C1 | C3 | C2 tag |
|---|---|---|---|
| AW882xx smart PA | `audio_aw882xx.ko` | built-in (205 string hits) | REQUIRED-BY-C2 |
| WCD938x / WSA881x / Bolero | modules | built-in (73 / 36 / 79 hits) | REQUIRED-BY-C2 |
| qcacld WLAN | `qca_cld3_qca6390.ko` | built-in, `CONFIG_QCA_CLD_WLAN_PROFILE="qca6390"`; `CONFIG_CNSS_QCA6390` not set | REQUIRED-BY-C2 |
| NT36532 touch | `=y` | `=y` (6 hits) | REQUIRED-BY-C2 |
| Himax | `=y` | not set, 0 hits | UNUSED |
| KTZ8866 | `=y` | `=y` + `DUALKTZ8866=y` (35 hits) | REQUIRED-BY-C2 |
| SMB5 / FG4 / BQ2597x / dual BQ (pipa variants) | `=y` | `=y` | REQUIRED-BY-C2 |
| ION | `=y` | `=y`, no dma-buf heaps | REQUIRED-BY-C2 |
| F2FS compression | `=y` | not set | C1-ONLY |

## Firmware and runtime paths

- Firmware names used by C1 and present in the C2 vendor set include `a650_zap.*`, `a650_gmu.bin`, `aw882xx_acf.bin`, `CAMERA_ICP.elf`, `ipa_fws.*`, `wlanmdsp.otaupdate`, `wlan/`, `wigig/` (C2 firmware dir is identical by file name to C1).
- C2 rc files reference 479 `/dev`, `/sys`, `/proc` paths; C1 references 382. C2 adds cgroup v2/stune tunables, `/dev/usb-ffs/{aoa,ctrl,ipcr}`, `/dev/goodix_fp`, `/dev/fortsense_fp`; C2 drops wigig, metis/miev, many aw8697/aw8624 haptic paths and the camera-daemon cpuset. Full sets: `_ref/vendor_rc_paths.txt` (C1) and the C2 extraction under `_ref/port_vendor/etc/init`.

## AW882xx source match

C2 mixer controls (from `mixer_paths_overlay_static.xml`): `aw882xx_rx_switch`, `aw882xx_tx_switch`, `aw882xx_copp_switch`, `aw882xx_spin_switch`.
C3/vendor evidence: firmware `aw882xx_acf.bin`.

| Candidate source | DAI name | Control names | Firmware/param names | Verdict |
|---|---|---|---|---|
| `LineageOS/android_kernel_motorola_sm7325` (`lineage-23.2`) `techpack/audio/asoc/codecs/aw882xx/aw882xx.c` | `aw882xx-aif` | includes `aw882xx_rx_volume` (controls array at line 1378 not fully matched) | `aw_cali.bin`, `aw882xx_spk_reg.bin`, `aw882xx_rcv_reg.bin`, `aw882xx_afe_params.bin` | **NOT ACCEPTED**: firmware names differ from C3's `aw882xx_acf.bin`; vendor switch controls not confirmed |
| `MotorolaMobilityLLC/kernel-mtk` commit `8829e3afb8b3` | not checked | not checked | not checked | UNKNOWN |
| `dianjixz/aw882xx` (GPL-2.0, mainline port) | not checked | not checked | not checked | UNKNOWN |

Conclusion: GPL AW882xx sources exist, but none is proven to match C2/C3 yet. The matching source is most likely the CLO kona audio-kernel (OPEN).

## Not knowable from the image

- Exact C3 source commit, its defconfig file, or its patch set.
- Heap masks per HAL (numeric constants).
- Whether secure ION heaps are actually requested by each binary (only `/dev/ion` references are visible).

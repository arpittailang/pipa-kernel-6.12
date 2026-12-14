# CONTRACT - kernel/userspace interface for Pipa on 6.12

`CONTRACT = C1 hardware truth + extra C2 runtime requirements`.

- **C1** = Official ROM `OS2.0.16.0.UMZMIXM` (Android 14 system, T-era vendor, 4.19.157): hardware truth.
- **C2** = Port ROM HyperOS 4 / Android 17 (`HyperOS4-CypherZZZ_Coco-pipa/`): runtime target, extracted from `super.img` slot B.
- **A** = ACK android16-6.12-lts. **B** = mengguizzz repo (see AUDIT.md). **D** = shuntian-x-oss. **E** = mainline SM8250.

Every value below was read from the ROM images or source; nothing was tested on hardware (UNTESTED).

## 1. Provenance: C1 vs C2 vendor

| Item | C1 (official) | C2 (port) |
|---|---|---|
| Vendor fingerprint | `Xiaomi/pipa_global/pipa:13/RKQ1.211001.001/OS2.0.16.0.UMZMIXM:user/release-keys` | `google/mustang_beta/mustang:CANARY/ZP11.260717.006/16004061:user/release-keys` |
| Vendor release / SDK | 13 / 30 | 17 / 37 (`sdk_full 37.0`) |
| Device / model | pipa / 23043RP34G | pipa / 23043RP34C |
| Board / platform | pipa / kona | pipa / kona (`ro.board.platform=kona`) |
| SoC model | SM8250 | SM8250 |
| Vendor sepolicy version | `30.0` | `202604` |
| Vendor modules (`.ko`) | 42 | 3 (`gspca_main`, `rmnet_perf`, `rmnet_shs`) |
| HAL names in `manifest.xml` | 87 | 32 |
| Vendor rc files (top level) | 132 | 80 |
| Firmware file names | kona set (a650 zap/gmu, aw882xx_acf, CAMERA_ICP, ipa, wlanmdsp, wigig) | identical set |

**Which vendor does the port run?** A **modified hybrid**, not the stock T vendor:

- It keeps pipa identity (`ro.product.vendor.device=pipa`, model `23043RP34C`) and the pipa/kona firmware set.
- Its userspace is rebuilt from a newer base: Android-17 sepolicy (`202604`), LineageOS-style services (`light-service.lineage`, `power-service.lineage-libperfmgr`, `memtrack_qti`, `vendor.lineage.health`), a Google "mustang" fingerprint, and NFC HALs absent from C1.
- Most hardware drivers are built into a **custom kernel**: `4.19.325-cip131-st15-perf-gc25392a8cc67-dirty+` built with clang 20.1.8 (Ubuntu), not the stock 4.19.157.
- Donor origin (Pad 9 Pro Max) is **INFERRED** from your statement; the files themselves do not name a donor device.

**SDK inconsistency explained:** for C1, `ro.vendor.build.version.sdk=30` is the SDK of the vendor partition itself (an Android-11-era kona vendor later shipped with a T-era package), while `ro.product.first_api_level=33` is the SDK the device launched with, and `ro.board.api_level=30` is the chipset vendor API level. Since Android 14 QPR3, vendor API level is a date (`YYYYMM`) decoupled from the SDK level (AOSP "Vendor API level" doc). C2 reports the date form (`202604` sepolicy), consistent with a 2026 vendor rebuild. There is no contradiction once the three properties are distinguished.

## 2. Hardware truth (C1)

### 2.1 Partitions

| Image | Facts | Tag |
|---|---|---|
| `boot.img` | header v3, os 13.0.0, patch 2026-02, kernel 52,826,128 B | KEEP-IDENTICAL |
| `vendor_boot.img` | header v3, vendor ramdisk 2,373 B (only `first_stage_ramdisk/fstab.qcom`), dtb 1,613,904 B | KEEP-IDENTICAL |
| `dtbo.img` | 29 overlays; pipa = entry 16 (748,999 B, SHA-256 `AFA0050F...`) | KEEP-IDENTICAL |
| `super.img` | sparse, LP v10.2, 12 partitions, slot A only | KEEP-IDENTICAL |

Logical: `system_a` 810,930,176; `system_ext_a` 642,936,832; `product_a` 3,205,959,680; `vendor_a` 896,204,800; `odm_a` 134,217,728; `mi_ext_a` 592,343,040 bytes. `vendor_a`/`odm_a` are EROFS.

### 2.2 Boot cmdline (official vendor_boot)

`console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 androidboot.usbcontroller=a600000.dwc3 swiotlb=2048 loop.max_part=7 cgroup.memory=nokmem,nosocket reboot=panic_warm cnss2.disable_nv_mac=1 buildvariant=user`

No `androidboot.selinux` argument: official boots enforcing. The port vendor_boot adds `androidboot.selinux=permissive`.

### 2.3 Filesystem / encryption

- `system`, `system_ext`, `product`, `vendor`, `odm`, `mi_ext`: erofs **or** ext4, logical, AVB, first-stage mount.
- `metadata`: ext4, wrappedkey.
- `userdata`: f2fs, `inlinecrypt`, `wrappedkey_v0`, `age_extent_cache`, `compress_mode=user`, `compress_cache`, `checkpoint=fs`, `sysfs_path=/sys/devices/platform/soc/1d84000.ufshc`.
- `persist`, `spunvm`, `modem`, `dsp`, `bluetooth` as in fstab.

### 2.4 Vendor modules (42 `.ko`)

`audio_*` stack (AW882xx, WSA881x, WCD938x + slave, Bolero, VA/RX/TX/WSA macros, machine_kona, mbhc, platform, q6 family, CS35L41), `qca_cld3_qca6390`, `qca_cld3_qca6490`, `lcd`, `exfat`, `llcc_perfmon`, `mpq-adapter`, `mpq-dmx-hw-plugin`, `fragmentize`, `gspca_main`, `rdbg`, `rmnet_perf`, `rmnet_shs`.

All are 4.19 builds and cannot load into 6.12. qcacld and AW882xx are **not** in the MiCode OSS drop.

### 2.5 HAL inventory (excerpt)

Display composer/allocator + `vendor.xiaomi.hardware.displayfeature`, touchfeature (`/dev/xiaomi-touch`), charger_monitor + micharge + health 2.1, thermal 2.0 + mi_thermald, audio service + Dolby DMS, sensors 1.0 + sscrpcd + Xiaomi sensor communicate, keymaster 4.0/4.1 + strongbox + gatekeeper, USB 1.2, Wi-Fi 1.0 + supplicant + hostapd, camera provider 2.4, misys 1.0-4.0, mioob, mimd, mtdservice, tidaservice, mlipay, mfidoca, antdtx, vibratorfeature, keyboardnanoapp, qseecomd, qcrild, wpa_supplicant, hostapd.

### 2.4b Device-node / sysfs contract

138 vendor rc files reference **382 unique** `/dev`, `/sys`, `/proc` paths (full list `_ref/vendor_rc_paths.txt`). Largest groups: `/sys/class/qcom-battery` (64), `/sys/bus/i2c` (32), `/sys/module/metis` (27), `/sys/module/migt` (23), `/sys/class/power_supply` (21), `/sys/kernel/debug` (16), `/sys/class/leds` (11), `/sys/class/drm` (10), `/sys/class/sensors` (8), `/sys/class/backlight` (5), `/sys/class/thermal` (4), `/sys/class/touch` (3), `/sys/class/usbpd` (3), `/sys/class/qcom-haptics` (2), `/sys/class/smartpa` (1), `/dev/xiaomi-touch`, `/dev/qseecom`, `/dev/ipa`, `/dev/ttyHS0-2`, `/dev/nanodev0`, `/dev/ir_spi`, `/dev/xlog`, `/dev/miev`, `/dev/metis`, `/dev/migt`, `/dev/elliptic0-1`, `/dev/usb-ffs/{adb,mtp,ptp}`.

Tag: **KEEP-IDENTICAL** for everything the runtime rc still touches.

### 2.5b Board data and firmware

- `dtbo` entry 16: SMB5 + BQ2597x, hall sensors, PS5169, Nanosic keyboard MCU, 4x AW882xx IRQ GPIOs, QCA6390 BT, WCD938x rx/tx, WSA881x, Bolero clock manager, KTZ8866 and DSI supplies (vci/lab/ibb/dvddbuck/dvddldo/enp/enn), Novatek NT36532 with `novatek_nt36532_m82_fw_csot.bin` / `_tm.bin`, large panel set. Exact register values: `_ref/official_pipa_dtbo.txt`.
- Firmware: `a650_zap.*`, `a650_gmu.bin`, `a650_sqe.fw`, `aw882xx_acf.bin`, `CAMERA_ICP.elf`, `ipa_fws/uc`, `wlanmdsp.otaupdate`, `wlan/`, `wigig/`.

### 2.6 Stock 4.19 config (`_ref/stock_config.txt`)

4.19.157, clang 10.0.7, `LOCALVERSION="-perf"`, `MODVERSIONS=y`, `MODULE_SIG` unset, `ION=y`, `QCOM_KGSL=y`, `CNSS2=y` + `CNSS_QCA6390=y`, `BT_SLIM_QCA6390=y`, `HIMAX_IC_HX83121=y` + `HIMAX_INCELL=y`, `NT36532_HOSTDL_SPI=y`, `BACKLIGHT_KTZ8866=y`, `QPNP_SMB5_PIPA=y`, `QPNP_FG_GEN4_PIPA=y`, `BQ2597X_CHARGE_PUMP_PIPA=y`, `DUAL_BQ2597X=y`, `BATT_VERIFY_BY_DS28E16_PIPA=y`, `QPNP_QNOVO5=y`, `INPUT_AW8697_HAPTIC=y`, `KEYBOARD_NANO_8030_V2=y`, `AIROHA_GPS=y`, `SENSORS_SSC=y`, `F2FS_FS_COMPRESSION=y`, `FS_ENCRYPTION_INLINE_CRYPT=y`, `DRM_MSM not set` (SDE from techpack).

## 3. Resolved items from Task 1

### 3.1 ION / dma-buf heaps (resolves B-18)

From `include/uapi/linux/msm_ion.h` (pipa 4.19): `8 CP_MM`, `9 SECURE`, `10 SECURE_DISPLAY`, `13 SPSS`, `14 SECURE_CARVEOUT`, `19 QSECOM_TA`, `20 CAMERA`, `22 ADSP`, `25 SYSTEM`, `26 USER_CONTIG`, `27 QSECOM`, `28 AUDIO`, bit 31 = `ION_FLAG_SECURE`.

DT heap set: C1 vendor_boot DTB has `qcom,ion-heap@25 SYSTEM`, `@20 CAMERA`, `@22 DMA`, `@9 SYSTEM_SECURE`, `@26/@27/@19 DMA`, `@13/@10 HYP_CMA`, `@14 SECURE_CARVEOUT`. C2's port DTB has the same minus `@20 CAMERA`.

Binary scan (`_ref/vendor_strings_scan.txt`): C1 `lib64/libgsl.so`, `libsecureui.so`, `libhta.so`, `libnpu.so`, `libdpps.so`, `libsnpe_*`, `libcalculator*` reference `/dev/ion`; C2 additionally has `libion.so`, `libdmabufheap.so`, `libcodec2_vndk.so`, and `vulkan.turnip.so` referencing `dma_heap`. `ueventd.rc` in both creates `/dev/kgsl` and `/dev/ion`. The numeric heap masks are compiled constants and are not visible as strings; they require disassembly or runtime tracing (UNKNOWN).

Strategy (no GKI core changes): a **vendor-module ION compatibility shim** over existing GKI dma-buf heaps, covering at least QSECOM(27), QSECOM_TA(19), SYSTEM(25), ADSP(22), USER_CONTIG(26), AUDIO(28) and the secure heaps actually requested. Secure heaps (9/10/14) and camera (20) need Qualcomm secure-buffer support; if a HAL uses them, that is a **BLOCKER** until a GPL secure heap implementation is sourced. Any missing exported symbol must go through the KMI process, never a core patch.

### 3.2 Touch controller

Evidence: C1 stock config enables `HX83121` (incell) and `NT36532_HOSTDL_SPI`; the C1 pipa dtbo has a Novatek node with `novatek_nt36532_m82_fw_*`; no Himax node or firmware was found in C1 vendor or dtbo. B implements Novatek only.

GPL Himax sources exist if needed: `brokestar233/kernel_xiaomi_sm8250_mod`, branch `android14-lineage22-mod`, `drivers/input/touchscreen/hxchipset/` (GPL-2.0, Himax copyright), and mainline `drivers/gpu/drm/panel/panel-himax-hx83121a.c` (GPL-2.0-only).

Decision: implement NT36532 first (proven on pipa DT); Himax is **UNKNOWN** until panel-ID evidence proves it is used. Himax is not a BLOCKER anymore because source exists.

### 3.3 Audio

`mixer_paths*.xml` + `audio_platform_info*.xml` (C1) expand to **508** control names, **786** path names, **223** device/usecase names (`_ref/audio_controls.txt`). The runtime ALSA controls must match this set. `audio_aw882xx` source is absent from the MiCode drop; qcacld is absent too. Vendor audio requires the CLO kona audio-kernel (GPL-2.0) - exact tag not yet pinned (**BLOCKER for exact tag**).

### 3.4 Thermal

Thermal-engine/mi_thermald configs were scanned (`_ref/thermal_contract.txt`). Observed cooling names include `panel0-backlight`, `brightness0-clone`, `battery`, `thermal-devfreq-0`, and a `market_download_limit` path under `/sys/class/thermal/thermal_message/`. The parser did not extract every sensor name; full zone names remain partially UNKNOWN.

### 3.5 Android 17 requirements on old vendor

Official AOSP evidence:
- The Android common kernels compatibility matrix lists `android16-6.12` as **supported for Android 17 (2026)** (source.android.com/docs/core/architecture/kernel/android-common). Our base is valid.
- Vendor API level: from Android 14 QPR3 the vendor API level is date-based (`YYYYMM`), tracked by `ro.board.api_level`, `ro.product.first_api_level`, `ro.vendor.api_level`, `ro.llndk.api_level` (source.android.com/docs/core/architecture/api-flags). C2's vendor is `202604`; C1's is `30.0` (old integer scheme).
- Android 17 Memory Limiter requires cgroup v2 with the `memory` controller, `memory.high/max/swap.max`, per-process cgroups, and PSI/workingset isolation; GKI 6.12+ contains the upstream changes (source.android.com/docs/core/perf/memory-limiter). Required configs: `CGROUPS`, `MEMCG`, `MEMCG_SWAP`, `PSI`.

Empirical: the C2 system currently runs on a 4.19 kernel configured with `BPF_SYSCALL`, `CGROUP_BPF`, `CGROUPS`, `DM_USER`, `FS_VERITY`, `ANDROID_BINDER_IPC`, `ION`, `KGSL`, `CFI`, `LTO` (`_ref/port_config.txt`). The full normative Android 17 GKI/VSR config list has not yet been checked item by item - **OPEN**.

## 4. UNKNOWN / BLOCKER

| Item | Status |
|---|---|
| Actual ION heap masks requested by each HAL | UNKNOWN (needs disassembly/tracing) |
| Secure ION heap users (qseecom/camera/secure display) | BLOCKER until secure-heap source is available |
| qcacld-3.0 source tag matching QCA6390 firmware | BLOCKER (not in MiCode drop) |
| AW882xx source | BLOCKER (not in MiCode drop; CLO audio-kernel tag needed) |
| CLO kona audio-kamera-video-display techpack tags | OPEN (display/camera/video sources are in MiCode drop; audio is not) |
| Himax actually used on pipa | UNKNOWN (source available) |
| Full thermal zone/sensor names | PARTIAL |
| Full Android 17 GKI required-config list | OPEN |
| Vendor HAL ioctl usage (KGSL/SDE/cam/audio/qseecom) | PARTIAL - strings scanned, disassembly pending |
| C2 donor-device provenance | INFERRED (user statement) |

## 5. Risk register

| ID | Risk | Severity | Evidence | Mitigation / next step |
|---|---|---|---|---|
| R-01 | C2 vendor is a hybrid, so "stock ABI" assumptions can be wrong | HIGH | C2 fingerprint mustang/SDK 37, sepolicy 202604, 3 modules | Treat C2 as runtime contract; validate each HAL on device |
| R-02 | Secure ION heaps cannot be provided by mainline dma-buf heaps | HIGH | msm_ion.h IDs 9/10/14, DT heaps, libgsl/libsecureui use `/dev/ion` | Find GPL secure heap source; else mark affected features BLOCKER |
| R-03 | qcacld source missing | HIGH | MiCode tree has no qcacld | Obtain CLO qcacld-3.0 for kona/QCA6390 |
| R-04 | AW882xx source missing | HIGH | MiCode tree lacks it; vendor loads audio_aw882xx.ko | Obtain CLO audio-kernel tag |
| R-05 | Android 17 cgroup/PSI requirements | MED | Memory Limiter doc | Enable CGROUPS/MEMCG/MEMCG_SWAP/PSI and verify VTS |
| R-06 | All 4.19 vendor modules are unusable on 6.12 | HIGH | 42 `.ko` from 4.19 | Rebuild every required module from source |
| R-07 | 508 ALSA controls / 786 paths must match | HIGH | `_ref/audio_controls.txt` | Diff control names against new audio driver |
| R-08 | Panel/charger register values are safety-critical | HIGH | dtbo entry 16 | Copy only from C1; never guess |
| R-09 | C2 kernel is dirty 4.19.325-CIP with CFI/LTO | MED | `uname` string in port boot kernel | Do not use its config as a 6.12 reference |
| R-10 | Himax vs Novatek undecided | MED | stock config enables both; dtbo shows Novatek | Panel-ID test on device |
| R-11 | GKI core drift | HIGH | AUDIT.md core patches in B | CI "no GKI core diff" gate |
| R-12 | Vendor API level mismatch (202604 vs 30.0) | MED | sepolicy files | Use C2 as runtime baseline, C1 only for hardware |

## 6. Contract tags

| Item | Tag |
|---|---|
| Boot/vendor_boot/dtbo formats, boot cmdline (minus sepolicy) | KEEP-IDENTICAL |
| `androidboot.usbcontroller=a600000.dwc3` | KEEP-IDENTICAL |
| fstab entries / FBE / inlinecrypt | KEEP-IDENTICAL |
| Vendor rc device/sysfs paths (382) | KEEP-IDENTICAL |
| Vendor module names and HAL interface names | KEEP-IDENTICAL (rebuilt for 6.12) |
| Firmware blob names | KEEP-IDENTICAL |
| Panel/charger/thermal register values | KEEP-IDENTICAL (C1 only) |
| ION heap IDs | KEEP-IDENTICAL (msm_ion.h) |
| ION heap masks per HAL | UNKNOWN |
| KGSL/SDE/cam/audio/qseecom ioctl details | PARTIAL / UNKNOWN |
| SELinux enforcing | KEEP (C1 enforcing; C2 currently permissive at boot) |

---

# CONTRACT v2 - Task 1 closure (C3 = the port's running kernel)

## 7. C3 identification

| Item | Value | Evidence |
|---|---|---|
| C3 uname | `4.19.325-cip131-st15-perf-gc25392a8cc67-dirty+`, clang 20.1.8 (Ubuntu) | strings in `_ref/unpacked_boot/kernel` |
| Public source of commit `c25392a8cc67` | **NOT FOUND** | GitHub/web search |
| Closest public base (INFERRED) | LineageOS `android_kernel_xiaomi_sm8250` 4.19.325-CIP family (same `-cip131-st15-perf` uname scheme is used by public lmi/umi builds at `71b13e62f057`) | web search results |
| Licence | GPL-2.0 (Linux kernel) | - |
| Defconfig source | Embedded IKCONFIG extracted from the C2 boot kernel -> `_ref/port_config.txt` (175,027 B) | `IKCFG_ST/ED` found and decompressed |
| Kallsyms | Not extracted; driver-name strings scanned instead | - |

Because the exact source is not public, C3's config + the C2 vendor are the authoritative runtime evidence.

## 8. C3 vs C1: built-in vs module

From `_ref/port_config.txt` vs `_ref/stock_config.txt` and kernel strings:

| Component | C1 (stock 4.19.157) | C3 (port 4.19.325-CIP) | Tag |
|---|---|---|---|
| AW882xx smart PA | `audio_aw882xx.ko` | built-in (205 strings) | REQUIRED-BY-C2 |
| WCD938x / WSA881x / Bolero | modules | built-in | REQUIRED-BY-C2 |
| qcacld WLAN | `qca_cld3_qca6390.ko` | built-in, `CONFIG_QCA_CLD_WLAN_PROFILE="qca6390"`; `CONFIG_CNSS_QCA6390` **not set** | REQUIRED-BY-C2 |
| NT36532 touch | `=y` | `=y` | REQUIRED-BY-C2 |
| Himax HX83121 | `=y` | **not set** | UNUSED for C2 (drop) |
| KTZ8866 | `=y`, no dual | `=y`, `DUALKTZ8866=y` | REQUIRED-BY-C2 (dual) |
| SMB5/FG4/BQ2597x/DUAL_BQ2597x (pipa variants) | `=y` | `=y` (all four) | REQUIRED-BY-C2 |
| ION | `=y` | `=y`; no dma-buf heaps | REQUIRED-BY-C2 |
| F2FS compression | `=y` | **not set** | C1-ONLY (C2 does not need it) |
| F2FS/EXT4 encryption | EXT4 enc `=y`, F2FS enc not set | both not set, `FS_ENCRYPTION` + inline crypt `=y` | KEEP (verify FBE works) |

## 9. C2 runtime delta (rc/HAL)

- C1 rc paths: 382; C2 rc paths: **479** (C2 has its own set, not a superset).
- C2 adds: cgroup v2/blkio/cpuset/stune tuning paths, `/dev/usb-ffs/{aoa,ctrl,ipcr}`, `/dev/goodix_fp`, `/dev/fortsense_fp`, `/proc/sys/kernel/sched_lib_*`, block-queue tuning.
- C2 drops (vs C1): `/dev/socket/wigig`, `/dev/metis`, `/dev/miev`, `/dev/uhid`, many `/sys/bus/i2c/drivers/aw8697_haptic/*` and `aw8624_haptic` paths, `/dev/memcg/camera/provider`, `/dev/cpuset/camera-daemon`, `/dev/block/by-name/ddr`, `rawdump`.
- HALs removed by C2: `vendor.xiaomi.hardware.touchfeature` and `displayfeature` are **absent** from C2's `bin/hw` and VINTF, although C2 init still references `/dev/xiaomi-touch` and its SELinux label. `ITouchFeature`, `IDisplayFeature`, `IMemtrack`, `IOmx`, `IPerf`, camera-provider, sensors, soundtrigger etc. are absent from C2's manifest; C2 adds NFC.
- Re-tag summary: REQUIRED-BY-C2 = AW882xx audio stack, qcacld (qca6390 profile), NT36532, dual KTZ8866, OEM SMB5/BQ2597x/FG4/QNOVO/DS28E16, ION `/dev/ion`, `/dev/kgsl-3d0`, `/dev/dri/*`, `/sys/class/thermal`, `/dev/xiaomi-touch` node, fingerprint node (which one is UNKNOWN), usb-ffs aoa/ctrl/ipcr. C1-ONLY = wigig, metis/miev, Himax, F2FS compression, aw8697 sysfs paths. UNUSED = Himax driver, Wigig.

## 10. Final blocker table

| Blocker | Status | Source | Tag/commit | Licence |
|---|---|---|---|---|
| AW882xx driver | **RESOLVED** (exact version match UNKNOWN) | `LineageOS/android_kernel_motorola_sm7325` branch `lineage-23.2` `techpack/audio/asoc/codecs/aw882xx/`; `MotorolaMobilityLLC/kernel-mtk` commit `8829e3a`; `dianjixz/aw882xx` | see left | GPL-2.0 |
| qcacld-3.0 QCA6390 | **OPEN** - decision: use qcacld (C3 does; CNSS2 present), not ath11k. Exact CLO tag BLOCKER | CLO wlan repo or LineageOS 4.19 SM8250 `drivers/staging/qcacld-3.0` | to pin | GPL-2.0 / dual |
| Secure ION heaps 9/10/14 | **BLOCKER** unless CLO secure-heap source is obtained. Strategy: vendor-module ION shim over GKI dma-buf heaps for non-secure heaps (no GKI exports) | `msm_ion.h`, DT heaps, `libgsl/libsecureui/libdpps` reference `/dev/ion` | - | - |
| Heap masks per HAL | **UNKNOWN** (numeric constants need disassembly/tracing) | - | - | - |
| Himax HX83121 | **DROPPED** for C2 (not in C3 config; no C1 DT/firmware evidence) | source available if ever needed: `brokestar233/kernel_xiaomi_sm8250_mod` `hxchipset/`; mainline `panel-himax-hx83121a.c` | - | GPL-2.0 |

Features BLOCKED if secure heaps cannot be provided (INFERRED): Widevine L1 (falls back to L3), secure camera, protected GPU content, secure display. UNTESTED.

## 11. Android 17 requirements (verified subset)

- `android16-6.12` is officially supported on Android 17 (source.android.com/docs/core/architecture/kernel/android-common compatibility matrix).
- Vendor API level is date-based since Android 14 QPR3 (ro.board.api_level / ro.vendor.api_level / ro.llndk.api_level); C2 vendor is `202604` (source.android.com/docs/core/architecture/api-flags).
- Android 17 Memory Limiter requires cgroup v2 `memory` controller, `memory.high/max/swap.max`, per-process cgroups, PSI isolation; GKI 6.12+ has the upstream changes (source.android.com/docs/core/perf/memory-limiter). Required configs: `CGROUPS`, `MEMCG`, `MEMCG_SWAP`, `PSI`.
- A's `gki_defconfig` check (`_ref/A_gki_defconfig.txt`): present `CGROUPS`, `MEMCG=y` + `MEMCG_V1=y`, `PSI`, `BPF_SYSCALL`, `CGROUP_BPF`, `BINDER`, `DMABUF_HEAPS`, `FS_VERITY`, `FUSE_FS`, `OVERLAY_FS`. Missing/not in A: `MEMCG_SWAP`, `DMABUF_HEAPS_SYSTEM`, `DMABUF_HEAPS_CMA`, `INCFS`, `DM_USER` (ION is not a GKI option). Each must be justified in `pipa.fragment` or marked not required.
- Full normative Android 17 VSR/GKI config list: **OPEN** (not fully itemised from docs yet).

## 12. SELinux plan

- M1: keep C2's cmdline verbatim (permissive). Rationale: boot-only milestone, no new denying driver set yet.
- Later: enforce. Kernel-related denial sources are genfs contexts (`/sys/class/thermal`, `/sys/class/...` driver paths) and file contexts for device nodes (`/dev/xiaomi-touch` -> `xiaomi_touch_device`, `/dev/kgsl-3d0` -> `gpu_device`, `/dev/dri/*` -> `graphics_device`). Keeping the C1/C2 driver node names identical is the requirement; new paths need policy updates, not kernel hacks.
- C2 vendor sepolicy version `202604` vs C1 `30.0`: policy updates come from the ROM, not the kernel.

## 13. Thermal

C1 cooling/zone names extracted (`_ref/thermal_contract.txt`): cooling `battery`, `brightness0-clone`, `modem_pa`, `modem_tj`, `panel0-backlight`, `thermal-devfreq-0`; nodes `backlight`, `backlight-clone`, `battery`, `gpu`, `market_download_limit`, `modem_dl`, `modem_ul`, `temp_state`, `thermal_hbm_disabled`, `wifi_limit`, `wireless_charge`; sections `CHG-MONITOR-BAT`, `CHG-ONLY-*`, `VIRTUAL-SENSOR`. Mapping to E's `sm8250` tsens zone names: **OPEN** (not yet verified against `arch/arm64/boot/dts/qcom/sm8250.dtsi`).

## 14. Risk register additions

| ID | Risk | Severity | Evidence | Mitigation |
|---|---|---|---|---|
| R-13 | C3 source is not public; runtime behaviour can only be inferred | HIGH | commit not found | Use C3 config + C2 vendor as evidence; test on device |
| R-14 | qcacld exact tag unknown | HIGH | C3 `QCA_CLD_WLAN_PROFILE="qca6390"` | Pin a CLO/Lineage tag matching wlanmdsp fw |
| R-15 | Secure ION heaps may be unimplementable in GPL | HIGH | msm_ion.h IDs, DT heaps, libgsl/libsecureui | Find CLO secure heap source; else disable affected features with README note |
| R-16 | A's GKI config lacks MEMCG_SWAP/DMABUF_HEAPS_SYSTEM/CMA/INCFS/DM_USER | MED | `_ref/A_gki_defconfig.txt` | Add only what the contract requires in `pipa.fragment`/modules |
| R-17 | C2 removed Xiaomi touch/display HALs but still expects `/dev/xiaomi-touch` | MED | C2 rc/HAL diff | Keep the device node, don't port the HAL; verify on device |
| R-18 | C3 enables DUALKTZ8866 while C1 does not | MED | config diff | Verify backlight topology on device |
| R-19 | C2 boots permissive | MED | vendor_boot cmdline | M1 permissive; enforce after denial audit |

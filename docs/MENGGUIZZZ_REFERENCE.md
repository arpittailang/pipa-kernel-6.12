# mengguizzz Developer release - reference inventory (PHASE 1)

All claims VERIFIED unless labelled INFERRED / UNKNOWN. Evidence commands are reproducible
from the workspace (downloads/, tmp_inspect/, configs/).

## 1. Release identity (VERIFIED)

| Item | Value |
|---|---|
| Repo | https://github.com/mengguizzz/xiaomi-pipa-mainline-android_ack6.12.x |
| Tag | `Developer` (target_commitish `main`), published 2026-12-16T02:14:25Z |
| Commit | `5cfb321e500795a0eb9b059ac4c0db5a9d832b08` (git/ref/tags/Developer) |

Assets (GitHub API `releases/tags/Developer`; local SHA-256 recomputed and matching the
API `digest` field for all five):

| Asset | Size | SHA-256 |
|---|---|---|
| boot.img | 53235712 | ad4bc5e4e496a1c1a263fcc5738c7dd745688b3ae19d9ce255ecfc365a359fa9 |
| dtbo.img | 33554432 | b4eea024e62fca99b1b3868c966b173cbde7e6f3c42b1666f3b82af9cf3e9e82 |
| vendor.img | 623222784 | a04751c4fb13f7032978cb1085dda3bf41d55e37ca0d16337385493b170bcd6a |
| vendor_boot.img | 245760 | 5e521ac5dd20f65db270f6dd57063981d79ba672c1e63ec85f3f51d9cf88563a |
| vendor_dlkm.img | 21659648 | bb04d9f7f8c66fd79cc778edae93b1736310d0bf6fcde26f3fa732542f04f5ed |

Local copies: `downloads/mengguizzz_{boot,dtbo,vendor,vendor_boot,vendor_dlkm}.img`.

## 2. boot.img (VERIFIED)

- Android boot header v3, page 4096. kernel_size 19598889, ramdisk_size 33628905
  (compressed; 82551520 raw), cmdline empty in the boot header.
- Kernel payload is **gzip-compressed** (CONFIG_KERNEL_GZIP). Decompressed 63945216 bytes,
  ARM64 `Image` magic `41524d64` at 0x38.
- Kernel version string:
  `Linux version 6.12.119-android16-6-g3a452cfdd7ca-ab2026120101-4k (kleaf@build-host)
  (Ubuntu clang version 20.1.8, Ubuntu LLD 20.1.8) SMP PREEMPT`
- IKCONFIG present: 239985-byte config (8672 lines), saved as
  `configs/mengguizzz_developer.config`.
- Ramdisk: 992 cpio entries, AOSP-style first-stage + `init.recovery.*` rc files
  (`init.recovery.qcom.rc`, `init.recovery.usb.rc`, ...), `first_stage_ramdisk/system/bin/e2fsck`,
  file_contexts, VINTF contexts. **No `.ko` and no `modules.load` anywhere in it.**
- Key config (all VERIFIED from the embedded config):
  CONFIG_RUST=y, CONFIG_ASHMEM=y, CONFIG_QCOM_KGSL=y, CONFIG_DRM_MSM=y,
  CONFIG_DRM_SIMPLEDRM=y, CONFIG_ARM_SMMU_QCOM=y, CONFIG_VIDEO_QCOM_VENUS=m,
  CONFIG_MODULE_SIG_FORCE=y, CONFIG_SECURITY_SELINUX=y, CONFIG_BPF_SYSCALL/CGROUP_BPF=y,
  CONFIG_ATH11K=y, CONFIG_ATH11K_PCI=y, CONFIG_DRM_PANEL_NOVATEK_NT36532=y,
  CONFIG_BATTERY_PIPA_FG_MONITOR=y, and
  `CONFIG_EXTRA_FIRMWARE="novatek/nt36532_csot.bin novatek/nt36532_tianma.bin
  ath11k/QCA6390/hw2.0/amss.bin ath11k/QCA6390/hw2.0/m3.bin
  ath11k/QCA6390/hw2.0/board-2.bin regulatory.db regulatory.db.p7s"`

## 3. vendor_boot.img (VERIFIED)

- Header v3, page 4096. `vendor_ramdisk_size = 0`, `dtb_size = 0`, `kernel_addr 0x8000`,
  `ramdisk_addr 0x1000000`, `tags_addr 0x100`.
- Despite `dtb_size=0`, a **238404-byte FDT** starts at offset 4096 (FDT totalsize field
  `0x3a344`). Quirk of his mkbootimg invocation; extracted to
  `tmp_inspect/mz_vendor_boot/dtb` and dumped to `tmp_inspect/mz_vendor_boot/dtb.txt`.
  The base DTB is `model = "Xiaomi Pad 6"`, `compatible = "xiaomi,pipa", "qcom,sm8250"`.
- cmdline (the whole point of this image):
  `console=tty0 fbcon=rotate:1 fbcon=font:TER16x32 loglevel=6
  firmware_class.path=/vendor/firmware
  androidboot.boot_devices=soc@0/1d84000.ufshc,soc/1d84000.ufshc
  androidboot.init_fatal_panic=1 cnss2.disable_nv_mac=1 androidboot.hardware=qcom
  androidboot.console=ttyMSM0 androidboot.memcg=1 androidboot.usbcontroller=a600000.dwc3
  swiotlb=2048 loop.max_part=7 cgroup.memory=nokmem,nosocket reboot=panic_warm
  androidboot.fstab_suffix=qcom androidboot.init_fatal_reboot_target=recovery
  buildvariant=user ...`
- **This exact file is already what we run**: `out/parity/vendor_boot.img` has the same
  SHA-256 (5E521AC5...). Our variants only edit the cmdline
  (`vendor_boot_ll8_perm_devkmsg.img` = loglevel=8, `printk.devkmsg=on`).

## 4. dtbo.img (VERIFIED)

- DTBO table version 0, page 4096, **13 entries** - one per Xiaomi kona/sm8250 device:
  alioth, apollo, cas, cmi, dagu, elish, enuma, lmi, munch, **pipa**, psyche, thyme, umi.
- pipa = entry 9 (`qcom,board-id 0x34`, 722958 bytes) - stock-style overlay fragments
  resolved through `__fixups__` against the base DTB (64 fragment targets).
- Currently flashed `dtbo_b` is NOT his: `backup/dtbo_b.img` D3549BF3... vs his B4EEA024....

## 5. vendor.img (VERIFIED)

- EROFS, 2315 entries (full listing `tmp_inspect/mz_vendor_fs.txt`). Full QTI vendor of the ROM:
  `init.qcom.rc`, `init.qcom.power.rc`, `init.target.rc`, `init.xiaomi.rc`, HAL rc files,
  sepolicy, VINTF.
- Composer: `/bin/hw/vendor.qti.hardware.display.composer-service` - the drm_hwcomposer-based
  HWC3 AIDL composer already transplanted into our vendor in ATT44 (BOOT_LOG).
- GPU userspace: Adreno KGSL (`lib/egl/libEGL_adreno.so`, `lib/hw/vulkan.adreno.so`,
  `lib/libgsl.so` family) plus QTI gralloc/mapper4 (`lib/libgralloc.qti.so`,
  `android.hardware.graphics.mapper@4.0-impl-qti-display.so`).
- **No `/firmware` directory at all** in his vendor (all firmware comes from the kernel's
  EXTRA_FIRMWARE or from partitions his release does not replace).
- No `netd` binary in vendor.

## 6. vendor_dlkm.img (VERIFIED)

- EROFS (superblock at 1024). Exactly five modules, no `modules.load`:

| Module | Size |
|---|---|
| /lib/modules/camera.ko | 37377977 |
| /lib/modules/venus-core.ko | 2717777 |
| /lib/modules/venus-dec.ko | 721249 |
| /lib/modules/venus-enc.ko | 725313 |
| /lib/modules/videocc-sm8250.ko | 233641 |

- CONFIG_QCOM_KGSL=y (built-in), so no GPU module; the display stack is mainline DRM in the kernel.
- CONFIG_MODULE_SIG_FORCE=y: these modules are signed for his kernel only.

## 7. Comparison: his setup vs ours

| Area | mengguizzz Developer | Ours (BOOT_LOG ATT44-56) |
|---|---|---|
| Kernel source | his ack6.12.x @ 5cfb321e | arpittailang/pipa-kernel-6.12 @ 81a9e80 (his tree + our patches) |
| Kernel config | configs/mengguizzz_developer.config | parity.config - **identical** (2593 entries, 0 differences) |
| vendor_boot / DT | 5E521AC5... | **same image** (out/parity/vendor_boot.img) |
| dtbo | his B4EEA024... (13 stock overlays) | backup/dtbo_b.img D3549BF3... |
| Display composer | drm_hwcomposer HWC3 AIDL (vendor) | same composer transplanted into C2 vendor (ATT44) |
| GPU userspace | Adreno KGSL + gralloc4 (his vendor) | C2 vendor's Adreno stack |
| KGSL DT + power levels | from shared DTB (identical) | identical (same DTB) |
| Touch | novatek NVT-ts-spi + firmware embedded (csot/tianma) | DT same; firmware UNKNOWN locally (absent from C2 + stock vendor trees) |
| Panel | xiaomi,pipa-nt36532, DRM_PANEL_NOVATEK_NT36532=y | same driver in kernel |
| Camera | camera.ko in vendor_dlkm | no vendor_dlkm; camera provider aborts (BOOT_LOG ATT44) |
| Venus (video) | venus-core/dec/enc.ko + videocc-sm8250.ko in vendor_dlkm, firmware-name venus.mdt | no vendor_dlkm modules |
| Charger/fuel gauge | CONFIG_BATTERY_PIPA_FG_MONITOR=y + DT battery-l/r, fuel-gauge@55 nodes | same kernel config/DT; battery present=false at runtime (ATT48) |
| Wi-Fi firmware | kernel EXTRA_FIRMWARE (ath11k QCA6390 + regulatory) + firmware_class.path=/vendor/firmware | EXTRA_FIRMWARE embedding in progress (CI 49799319818) |
| Partition set | boot, vendor_boot, dtbo, vendor (623222784), **vendor_dlkm (21659648)** | super slot B has system/system_ext/product/vendor/odm - **no vendor_dlkm**; vendor_b already resized to 623222784 (ATT56); B group headroom ~2.2GB |
| netd | not shipped - ROM's netd | ROM netd, libnetd_updatablx.so NOP-patched (ATT48) |
| SELinux | buildvariant=user (enforcing default) | currently permissive boot variant for debugging |

## 8. How his setup addresses our open defects

- **Wi-Fi firmware timing**: VERIFIED mechanism - he embeds the ath11k QCA6390 and regulatory
  files in the kernel (EXTRA_FIRMWARE) so they are available at probe time, and sets
  `firmware_class.path=/vendor/firmware` on the cmdline. This is exactly the fix we are
  pursuing (CI 49799319818); it does not solve the "no proprietary blobs in the kernel"
  release requirement, which is our own additional constraint.
- **Touch**: VERIFIED - his DT binds novatek NVT-ts-spi and the kernel carries
  nt36532_csot.bin/nt36532_tianma.bin in EXTRA_FIRMWARE. Where his firmware binaries come
  from is UNKNOWN (not in his vendor); source for them is an open item.
- **KGSL GL faults**: INFERRED partial - the kernel config and DT are identical to ours, and
  his vendor_dlkm contains no GPU modules, so the kernel side is the same. The only difference
  is the vendor userspace (his Adreno/gralloc versions vs the C2 port's). Whether his vendor
  avoids the fault is UNKNOWN until tested.
- **Battery present=false**: UNKNOWN - same driver config and DT; his vendor ships the QTI
  health/charger HALs that our C2 vendor may lack. Testable only by booting his set.
- **netd**: his set does not replace system, so it runs whatever netd the ROM has. Our
  getsockopt BPF failure is in BpfHandler::init (ATT51 decode); the exact cause is UNKNOWN
  and is not obviously fixed by his images.
- **Video-recording reboot**: his venus encoder is a vendor_dlkm module (venus-enc.ko,
  videocc-sm8250.ko) with `firmware-name = "venus.mdt"`; the bug is in his kernel/userspace
  combination and is the target of PHASE 4.

## 9. Reference-boot plan (slot B)

1. Full backup (root probe, dd): boot_b, vendor_boot_b, dtbo_b, vendor_b, odm_b, system_b,
   system_ext_b, product_b + super metadata head (64MB). SHA-256 verified against
   device-side hashes.
2. Create the missing `vendor_dlkm` logical partition in the slot B group via LP metadata
   edit (scripts/lp-edit.py; all four metadata slots written and read back; super head
   backed up first), size >= 21659648, then write his vendor_dlkm.img.
3. Flash his boot.img, vendor_boot.img, dtbo.img; write his vendor.img to vendor_b
   (already resized to exactly 623222784). Keep our system_b initially, since his release
   does not include system images.
4. Boot; verify boot completion, UI/screencap, gfxinfo, touch, Wi-Fi, battery, audio.
5. Capture baseline: dmesg, logcat, getprop, lsmod, KGSL firmware/GMU versions, config.
6. On failure: capture pstore through the BCB-recovery method before the recovery kernel
   overwrites it, then roll back.

Rollback set: backup/boot_b.img, backup/vendor_boot_b.img, backup/dtbo_b.img,
backup/vendor_b_att32.img (original vendor content), backup/super_meta_head_att32.img,
plus the fresh ATT57 dumps of every touched partition.

## 10. Risks

- **vendor_dlkm creation** touches super LP metadata. Mitigation: metadata head backup,
  four-slot write + readback, and the proven lp-edit.py checksum-validated editor
  (ATT56 precedent).
- **His modules are signed for his kernel (MODULE_SIG_FORCE=y)** - mixing his modules with
  our kernel will fail to load; the reference boot must use his complete set.
- **His vendor may expect a different system/odm** than the C2 port we run. First boot may
  fail in userspace (INFERRED risk).
- **No fastbootd**: logical partitions can only be written from a booted system through
  the root probe; if the reference boot fails before adb, rollback must go through
  bootloader fastboot + the super head image (proven in ATT33).
- **Boot-attempt counter**: the bootloader falls back to fastboot after repeated failed
  boots; `fastboot set_active b` re-arms one attempt.
- Video-recording bug work (PHASE 4) depends on the reference boot succeeding first.

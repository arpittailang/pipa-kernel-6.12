# Boot status update - 2026-12-15 (afternoon)

## Milestone

The 6.12 kernel now boots Android 17 userspace on pipa: first-stage init completes,
/data is mounted, adb comes up, and SurfaceFlinger runs. This is the first time 6.12
got past first-stage init in any captured log.

## What unblocked it (in order)

1. vendor_boot DT fstab: the reference vendor_boot requires a first-stage mount of
   /vendor_dlkm, which this device does not have. Removing that node from the DTB
   (scripts/patch_vendor_boot_fstab.py) lets first-stage init finish.
2. /data metadata key: the pre-existing keyblob cannot be upgraded by the 6.12 TEE
   path (IKeyMintDevice begin -> KEY_REQUIRES_UPGRADE, upgradeKey -> INVALID_ARGUMENT
   -38), while the same blob upgrades fine on 4.19. After the approved wipe of
   /data and the /metadata key directory, vold generated a fresh key at the current
   boot level and /data mounted. The 4.19 kernel had already been proven to boot the
   same fresh /data.
3. simpledrm claimed DRM card0 from the bootloader framebuffer, leaving msm_dpu on
   card1. The vendor display composer opens the node and was denied by SELinux
   (node labeled "device", not "gpu_device"), then SIGSEGV'd in
   sdm::HWCSession::Init(). With CONFIG_DRM_SIMPLEDRM disabled msm_dpu owns card0
   and the composer no longer crashes.

## Remaining blocker

zygote / zygote_secondary restart-loop. Logcat:

    E zygote64: Error reading named image component header for /system/framework/boot.art,
      error: Failed to open oat file '/system/framework/arm64/boot-framework.oat' when validating it

The oat file exists (/system/framework/arm64/boot-framework.oat, 10.9 MB), so the open
failure is not ENOENT; the same boot also shows `avc denied ... name="product" ...
tcontext=u:object_r:unlabeled:s0`. SELinux is Enforcing and cannot be relaxed with
androidboot.selinux=permissive or enforcing=0 because the ROM is a user build.
Under 4.19 the identical userspace and fresh /data complete the boot
(sys.boot_completed=1), so the difference is in the 6.12 kernel's interaction with
this ported ROM's SELinux/labeling.

## Artifacts

- out/parity/boot-dbg3_perm.img - latest flashed boot (simpledrm off, ignore_loglevel,
  enforcing=0 attempt)
- out/parity/vendor_boot_no_vendor_dlkm.img - patched vendor_boot (also produced by CI
  as vendor_boot_patched.img)
- CI: parity-build runs 49516635333, 49523823026, 49535770299

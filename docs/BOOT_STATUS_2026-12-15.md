# Boot status - 2026-12-15 (corrected)

## Correction to earlier claims

Earlier summaries claimed that the 6.12 kernel reached zygote at 7.3 s and ran past 68 s. That is wrong.
The 68 s log (`out/pstore5/console-ramoops-0`) is from the stock 4.19 kernel:

    Linux version 4.19.325-cip131-st15-perf-gc25392a8cc67-dirty+ (joeyzhu@ubuntu)

Every captured 6.12 boot (`out/pstore{2,3,4,5,6}/dmesg-ramoops-0`) instead ends at 2.9-3.7 s with:

    reboot: Restarting system with command 'reboot_target=recovery'

So 6.12 has never reached Android userspace on pipa in the captured logs. The 4.19 kernel
boots the same userspace past 68 s.

## Root cause of the ~3 s reboot (parity boot)

The parity boot used mengguizzz's vendor_boot (245 KB, no vendor ramdisk) whose DT fstab is:

    /firmware/android/fstab/{system,system_ext,product,vendor,vendor_dlkm,odm}
        fsmgr_flags = wait,slotselect,logical,first_stage_mount
    /firmware/android/fstab/metadata
        fsmgr_flags = wait,check,formattable,wrappedkey,first_stage_mount

`vendor_dlkm` is a required first-stage mount, but this device's super has no vendor_dlkm
partition. LP metadata parsed from the installed port ROM super image lists exactly ten
logical partitions: odm/vendor/system/system_ext/product for slot _a (zero length) and _b.

The 6.12 log shows all five other erofs partitions plus metadata mounting, then the reboot
starts within ~10 ms - i.e. at the vendor_dlkm mount, before first-stage init execs
/system/bin/init. First-stage init then reboots to recovery (init_fatal_reboot_target).

## Fix prepared

- `out/parity/vendor_boot_no_vendor_dlkm.img` - vendor_boot with only the
  /firmware/android/fstab/vendor_dlkm node removed from the DTB; all header fields,
  cmdline and the other fstab entries are unchanged (verified with unpack_bootimg).
- `out/parity/boot-parity_verbose.img` - the previously tested kernel/ramdisk repacked
  with cmdline `ignore_loglevel androidboot.selinux=permissive` so the next failure, if
  any, prints init INFO/DEBUG messages (the old cmdline hid everything at loglevel=6).
  The kernel and ramdisk are byte-identical to `boot-parity.img`.

## Next test

Flash only boot and vendor_boot to slot _b, reboot, then dump pstore again.

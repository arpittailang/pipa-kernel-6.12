# PIPA port - current status

Updated: 2026-12-17 (device RTC is wrong; treat dates as relative)
Device: Xiaomi Pad 6 (pipa) tablet, slot B, C2 Android 17 system (HyperOS 4 port).
Kernel: 6.12.119-android16 ACK-based port in this repo.

## Flashed stack (as of this file)

| Partition | Content | SHA-256 (image) |
|---|---|---|
| boot_b | working debug kernel + ramdisk (out/boot_b_att85_full.img) | 38B25B6057F58BFE68422FA71B1A602CD6CDB72568A26872914D1F9A0253C564 |
| vendor_boot_b | console fix: console=tty0 removed (out/vendor_boot_b_notty0.img) | C3735A9B20A006DC0DC4173CCA39D0656D87DBA104AC27E5E9251BE2AD562D21 |
| vendor_b | baked fixes incl. pen/keyboard + debug probe (out/vendor_att117.img) | 312A36044642B3313D171AC5C7684171F61EA749DEA9B997F9326074576A5545 |

Rollback sources: backup/att57/{boot_b,vendor_boot_b,vendor_b}.img (workspace), and the out/*.img files above.
Flash path: fastboot (bootloader) for physical partitions; fastbootd (`adb reboot fastboot`) for logical ones (vendor_b etc.).

## What was fixed

- Kernel console text on the panel after the MI logo (console=tty0 removed from vendor_boot). Boot to sys.boot_completed: 78.9 s -> 43-62 s.
- Battery/charging data in the framework: mainline fuel-gauge sysfs nodes labeled in vendor policy (dumpsys battery: present, level, Charging, Good, PD 9V/3A fast charge works).
- Backlight control by the composer (sysfs_leds label + write allow + ueventd modes) - the "screen goes black and stays black" class.
- Vendor write path: fastbootd can flash logical partitions; erofs rebuild pipeline proven bootable (fsck.erofs extract -> mkfs.erofs --all-root --mount-point=/vendor --file-contexts=... -z lz4hc,level=12).
- Pen/keyboard files and boot-policy service baked into vendor (IDC/keylayout files, touch_cmd/xiaomi-pen, pipa-boot-bake service stops the competing refresh loops and keeps the MIUI panel pin released).
- Charging sound re-enabled via settings (charging_sounds_enabled=1).

## Open issues

- ADSP / sensors / orientation: work in progress via mainline Q6V5_ADSP + QRTR/GLINK in the kernel CI. See BOOT_LOG ATT137-142.
- Display scattering / stuck frames / flicker: composer `presentOrValidateDisplay presentFence:-1` during transitions; Coco composer binary swap failed (black screen, rolled back). KGSL TTBR0 desync persists (mitigated, no faults).
- Camera/video: camera techpack and venus drivers absent in 6.12 (see docs/COCO_419_VS_612.md).
- Charge-thermal v1.3 KSU module: cannot work under 6.12 (no "battery" cooling device, no usbpd node) unless downstream-compatible nodes are added.

## Working aids

- Root probe (in vendor_att117+): `adb shell setprop debug.att93.start 1` runs /data/local/tmp/att93-probe.sh as uid 0 (u:r:su:s0). Edit that script for on-demand root commands; output files under /data/local/tmp.
- Wi-Fi adb: `adb connect 192.168.1.58:5555` while `service.adb.tcp.port=5555` survives (it does NOT survive a reboot).
- Recovery mode gives a root adb shell (su domain, permissive) for verification work; /data is not mounted there, but dm partitions can be mounted read-only.
- Kernel helpers: scripts/repack-boot.py (kernel-only boot image repack, byte-exact round trip) and scripts/extract-kernel.py.

## Kernel CI

Repo: arpittailang/pipa-kernel-6.12. Workflow ack-build triggers on push to main.
Because `gh` is unavailable on the build host, the workflow publishes the built Image + config to the `ci-output` branch (ci-out/Image, ci-out/pipa.config, ci-out/SHA256SUMS) - fetch with plain git.
Config pipeline: gki_defconfig -> merge parity.config -> merge pipa.fragment -> olddefconfig (parity base is required: gki+fragment alone lacks the pipa hw stack).
Last successful ci-output: a973842 (build 2, for 9f86fdb) - NOT bootable (missing parity base).
Build 4 (80c7d76) was pending when this file was written; check `git ls-remote origin ci-output`.

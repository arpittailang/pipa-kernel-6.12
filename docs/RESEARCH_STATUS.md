# Research status - PAUSED

Last update: 2026-12-14. This file summarises what has been researched and what remains. It does not claim that anything works on the device.

## Device and source facts (VERIFIED)

- Xiaomi Pad 6, codename `pipa`, Qualcomm SM8250/kona, Adreno 650, 8840 mAh, Novatek NT36532 touch (also a Himax driver in the stock config), KTZ8866 backlight, QCA6390 Wi-Fi/BT, SMB5 + BQ2597x + FG Gen4 + DS28E16 charging stack.
- Official ROM `OS2.0.16.0.UMZMIXM`: 4.19.157 kernel, T-era vendor with an Android 14 system, boot header v3, vendor_boot v3, 29 dtbo overlays (pipa = entry 16).
- Port ROM (HyperOS 4 / Android 17): hybrid vendor (spoofed Google fingerprint, sepolicy 202604), 4.19.325-CIP custom kernel (C3), 13 dtbo overlays (pipa = entry 9).
- ACK pin: `android16-6.12-lts`, snapshot `2b5d34ceceb6` (Linux 6.12.119).

## Completed

1. Phase 0: study of Xiaomi 4.19 pipa and Pad 9 Pro (shuntian, 6.11) trees; OSS-drop gaps documented.
2. Audit of the untrusted `mengguizzz` tree (`docs/AUDIT.md`), base `650ac00` = ACK 6.12.119, 220 commits, 130 real file changes, no CI, no issues.
3. Kernel/userspace contract from the official ROM (`docs/CONTRACT.md`): partitions, cmdline, fstab, 42 vendor modules, HAL inventory, 382 rc device paths, firmware, stock config.
4. Port-vs-official vendor provenance: the port vendor is a modified hybrid, not the stock vendor.
5. Board values from C1 (`docs/C1_BOARD_VALUES.md`): reserved memory, UFS and USB supplies, thermal trips, pinctrl, E-node mapping.
6. Thermal design A approved (E's five CPU/GPU zones), with the C1/E critical-trip conflict documented.
7. UFS host commit review: the three commits are an add-then-revert series (net zero).
8. KGSL Group 1 (source level): 86-object composite module `msm_kgsl`, `module_init` in `adreno.c`, GPL-2.0 headers, pinned mkbootimg tools.
9. First kernel-only boot artifact packaged and format-validated, then temporarily booted: black screen, no USB, no attributable log.

## Open / blocked

- KGSL Groups 2-5: probe/resource path, IOMMU/memory, firmware/GMU, ioctl/uAPI - unreviewed.
- KMI membership of KGSL dependencies: UNKNOWN (no ABI artifacts in the snapshot).
- Wrapped-key UFS support: needs a protected-core decision (keyslot path is static).
- Adreno SMMU integration: needs a protected-core decision unless an exported interface is found.
- qcacld and AW882xx sources: not in the MiCode drop; GPL alternatives exist but none proven to match.
- Early-boot log retrieval: no verified path (no pipa UART documentation, recovery overwrites console ramoops).
- Device testing: paused. No partition write, flash or further boot is approved.

## What has not been proven

No claim is made that the kernel builds, links, boots, or supports any hardware on pipa. The black-screen test is unexplained and is not attributed to any subsystem.

# pipa-kernel-6.12 Bringup for Xiaomi pad 6

Research and bring-up work for a Linux 6.12 kernel (Android Common Kernel `android16-6.12-lts`) on the **Xiaomi Pad 6 ("pipa", Qualcomm SM8250 / kona)**.

**Status: PAUSED. Nothing here has booted on the device yet.** The last kernel-only temporary boot (`fastboot boot`) was accepted by the bootloader but produced a black screen with no USB device and no attributable 6.12 kernel log. The cause is unknown. Do not treat any part of this repository as stable, working, or device-tested.

## What is here

| Path | Content |
|---|---|
| `docs/` | Audit, contract, board values, rollback procedure, C3 evidence, base pin, M1 test sheet |
| `configs/` | GKI reference config + pipa fragment + debug fragment |
| `patches/` | Kernel patches for the pinned ACK source (git-am ready) |
| `repo-patches/` | Patches against this repository |
| `scripts/` | Release-config and protected-path CI gates |
| `.github/workflows/` | GitHub Actions: ACK build and private kernel-only packaging |

## Key documents

- `docs/CONTRACT.md` - kernel/userspace contract derived from the official ROM (hardware truth) and the port ROM (runtime target).
- `docs/AUDIT.md` - audit of the public mengguizzz pipa tree (untrusted reference).
- `docs/C1_BOARD_VALUES.md` - board values extracted from the official Xiaomi ROM, with source levels.
- `docs/ROLLBACK.md`, `docs/M1_TEST_SHEET.md` - recovery and testing procedure.
- `docs/BASE.md`, `docs/C3_EVIDENCE.md` - pinned base and evidence from the port's running kernel.

## Credits

This work builds on the work of others:

- **Android Common Kernel / AOSP** (Google) - the GKI base, boot-image tooling and documentation.
- **Mainline Linux SM8250 support** - `sm8250.dtsi`, `sm8250-xiaomi-pipa.dts` and the Qualcomm platform drivers.
- **Xiaomi Kernel Open Source** (`MiCode/Xiaomi_Kernel_OpenSource`, branch `pipa-t-oss`) - the downstream 4.19 pipa kernel sources.
- **LineageOS and the Xiaomi SM8250 kernel community** - 4.19 SM8250 kernel work and device bring-up references.
- **mengguizzz** (`xiaomi-pipa-mainline-android_ack6.12.x`) - audited reference for KGSL and pipa adaptation ideas.
- **MIO-KITCHEN / ColdWindScholar erofs-utils** - Windows EROFS extraction tooling used to inspect ROM images.
- **KernelSU, KernelSU-Next, SukiSU-Ultra, SUSFS** - root solutions planned as optional build variants.

No proprietary firmware, boot images, vendor blobs or ROM contents are distributed in this repository. The official and port ROMs were used only for local research.

## Licence

Kernel-derived content is licensed under **GPL-2.0-only**. Documentation is provided as-is for research. Third-party code keeps its original copyright and licence.

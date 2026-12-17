# pipa-kernel-6.12 bring-up for Xiaomi Pad 6

Bring-up of a Linux 6.12 kernel (Android Common Kernel `android16-6.12-lts`) on the **Xiaomi Pad 6 ("pipa", Qualcomm SM8250 / kona)**, running the C2 Android 17 / HyperOS 4 port ROM on slot B.

**Status: ACTIVE - the kernel boots the tablet to a working Android UI.** Verified working: boot to `sys.boot_completed` (43-62 s), touch, Wi-Fi, GPU rendering (Vulkan), battery/charging data (PD fast charge negotiates 9 V / 3 A), backlight control, Bluetooth adapter. **Not stable yet**: ADSP/sensors (orientation), camera and video, display-stack scattering/stuck frames/flicker, KGSL TTBR0 desync (mitigated). Do not treat this repository as a stable release.

Current state, flashed images and rollback info: `docs/STATUS.md`.

## What is here

| Path | Content |
|---|---|
| `docs/` | Contract, audit, board values, boot log, status, bug sweep, Coco 4.19-vs-6.12 analysis, KGSL plans |
| `configs/` | GKI reference config, parity base config, pipa fragment |
| `patches/` | Kernel patches for the pinned ACK source (git-am ready) |
| `repo-patches/` | Patches against this repository |
| `scripts/` | CI gates plus kernel helpers (`repack-boot.py`, `extract-kernel.py`) |
| `.github/workflows/` | `ack-build` (on push to main), `parity-build`, `validate` |

## Build pipeline

`ack-build` runs on every push to `main`: it fetches the pinned ACK, wires in KernelSU v3.3.2, configures `gki_defconfig` + `parity.config` base + `pipa.fragment`, applies `patches/`, runs the protected-path and release-config gates, builds `Image` + DTBs.

Because `gh` is not always available, the workflow also publishes the built `Image`, `pipa.config` and `SHA256SUMS` to the `ci-output` branch (`git fetch origin ci-output`) instead of relying on artifact downloads.

## Key documents

- `docs/STATUS.md` - current flashed stack (with SHA-256), fixed and open issues, working aids.
- `docs/BOOT_LOG.md` - chronological ATT record of every test, fix, failure and rollback.
- `docs/BUG_SWEEP.md` - full-tablet sweep: Settings tour, crash-looping services, dead features.
- `docs/COCO_419_VS_612.md` - what the 4.19 stack provided that 6.12 still lacks (driver-level).
- `docs/CONTRACT.md`, `docs/AUDIT.md`, `docs/BASE.md`, `docs/C3_EVIDENCE.md` - original kernel/userspace contract and reference audit.
- `docs/MENGGUIZZZ_REFERENCE.md` - comparison with mengguizzz's public release.
- `docs/ROLLBACK.md`, `docs/M1_TEST_SHEET.md` - recovery and testing procedure.

## Credits

This work builds on the work of others:

- **Android Common Kernel / AOSP** (Google) - the GKI base, boot-image tooling and documentation.
- **Mainline Linux SM8250 support** - `sm8250.dtsi`, `sm8250-xiaomi-pipa.dts` and the Qualcomm platform drivers.
- **Xiaomi Kernel Open Source** (`MiCode/Xiaomi_Kernel_OpenSource`, branch `pipa-t-oss`) - the downstream 4.19 pipa kernel sources.
- **LineageOS and the Xiaomi SM8250 kernel community** - 4.19 SM8250 kernel work and device bring-up references.
- **mengguizzz** (`xiaomi-pipa-mainline-android_ack6.12.x`) - audited reference for KGSL and pipa adaptation ideas.
- **MIO-KITCHEN / ColdWindScholar erofs-utils** - Windows EROFS extraction tooling used to inspect ROM images.
- **KernelSU** - root solution integrated into the build.

No proprietary firmware, boot images, vendor blobs or ROM contents are distributed in this repository. The official and port ROMs were used only for local research.

## Licence

Kernel-derived content is licensed under **GPL-2.0-only**. Documentation is provided as-is for research. Third-party code keeps its original copyright and licence.

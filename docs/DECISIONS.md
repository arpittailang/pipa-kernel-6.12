# DECISIONS

Standing approvals and policy records for the boot-parity milestone.
Only the user can change these. "May be considered" is never approval to implement.

## 2026-12-15 - boot-parity milestone (temporary)

- Goal: reach a successful boot and stable Android 17 on pipa with a 6.12 kernel,
  first by reproducing the upstream author's working configuration (parity), then
  by minimising differences.
- Baseline approved: `mengguizzz/xiaomi-pipa-mainline-android_ack6.12.x`,
  including its core edits and built-in KGSL. The earlier
  no-protected-core/no-KMI rule is **suspended for this milestone only** and is not
  removed permanently.
- Device commands: the user runs all fastboot/recovery commands. The agent never
  runs device commands.
- Flashing is allowed only to the INACTIVE slot, after backups of boot, dtbo,
  vendor_boot, vbmeta and persist. Backup confirmation is recorded in
  `docs/BOOT_TEST.md`.
- Success requires the user's pasted evidence (lockscreen boot or pstore/logs).
  Nothing is called "stable" before that.
- The previous black-screen test remains unexplained; no subsystem is blamed.

## Baseline pins

- Upstream commit: `dc423ac5e0cd1c7a963ab5974c6ef1925aa660f0`
  (`main`, 2026-12-14T11:13:49Z; the release is not tied to a commit).
- Released images: `14.12.2026-r1` - boot-no_ksu.img
  `0efd90c0685b1ce688b07b744203622b3a51c0d150dddcaa4e9346feac94265e`,
  dtbo.img `b4eea024e62fca99b1b3868c966b173cbde7e6f3c42b1666f3b82af9cf3e9e82`,
  vendor_boot.img `5e521ac5dd20f65db270f6dd57063981d79ba672c1e63ec85f3f51d9cf88563a`.
- Author's config: `configs/parity.config` (IKCONFIG from the released Image).
- Author's toolchain: Ubuntu clang 20.1.8 + LLD 20.1.8.

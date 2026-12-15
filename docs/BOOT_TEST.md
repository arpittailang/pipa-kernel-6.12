# BOOT TEST - pipa 6.12 boot parity

One test sheet for the boot-parity milestone. You run every command; the agent
never runs device commands. Labels: **VERIFIED** (read from a pinned source or
artifact), **USER-REPORTED**, **INFERRED**, **UNKNOWN**.

The previous black-screen test remains **unexplained**. A DTB mismatch is a
hypothesis only; this sheet does not attribute the black screen to any
subsystem.

## 0. Reference baseline

| Item | Author's value | Ours (current repo) | Action |
|---|---|---|---|
| Baseline commit | `dc423ac5e0cd1c7a963ab5974c6ef1925aa660f0` (main at release time; release not tied to a commit) | n/a | Pin in CI input |
| boot-no_ksu.img | `0efd90c0...feac94265e` (53,243,904 B) | n/a | CI verifies hash |
| dtbo.img | `b4eea024...f9cf3e9e82` (33,554,432 B) | n/a | CI ships unmodified |
| vendor_boot.img | `5e521ac5...d9cf88563a` (245,760 B) | n/a | CI ships unmodified |
| Compiler | Ubuntu clang 20.1.8 + LLD 20.1.8 | Ubuntu clang 18.1.3 (CI apt) | CI installs LLVM 20 |
| Config | `configs/parity.config` (IKCONFIG, 239,985 B) | pre-KGSL `pipa.config` | CI builds his config |
| Localversion | `-android16-6-g3a452cfdd7ca-ab2026120101-4k` | `-4k` | Parity keeps his |
| LTO | thin LTO | none | Parity keeps his |
| KGSL / SMMU | `QCOM_KGSL=y`, `ARM_SMMU=y` | not set in the pre-KGSL artifact | Parity keeps his |
| Display | `DRM_MSM=y` (display-only, MDSS/DPU/DSI) | not set | Parity keeps his |
| Module signing | SHA512, `MODULE_SIG_FORCE=y`, his key | SHA1, force off | CI uses **our** key, same algorithm |
| boot.img cmdline | empty (v3) | empty | Match |
| vendor_boot cmdline | includes `firmware_class.path=/vendor/firmware` | C2 vendor_boot has no firmware path | Parity uses his vendor_boot |
| Page size | 4 KiB | 4 KiB | Match |
| Kernel image | gzip Image inside boot.img | CI uploads uncompressed Image | CI gzips before repack |

The author's kernel booting is **USER-REPORTED** (your confirmation,
2026-12-15). No pasted log exists in the repo yet.

## 1. Backup confirmation

Standing approval says flashing only to the inactive slot after backups.
Confirm before any write, tick each line:

- [ ] boot_a / boot_b
- [ ] dtbo_a / dtbo_b
- [ ] vendor_boot_a / vendor_boot_b
- [ ] vbmeta_a / vbmeta_b (and vbmeta_system/vendor if present)
- [ ] persist
- [ ] vendor / odm / vendor_dlkm (or the full `super`) - **required before Stage C**

You stated boot, dtbo, vendor_boot, vbmeta and persist backups are done. The
vendor/odm/vendor_dlkm (or super) backup must be confirmed before Stage C.
Note: the C2 super layout that was parsed has no vendor_dlkm logical partition
(`odm_b, vendor_b, system_b, system_ext_b, product_b` only), so confirm on the
device whether vendor_dlkm is a separate partition.

## 2. Pre-flight (run first)

```sh
fastboot devices
fastboot getvar current-slot
fastboot getvar product
fastboot getvar unlocked
```

Record the current slot (call it SLOT_OLD; the other slot is SLOT_NEW).
On the PC, note whether the device is visible: __________.
Keep your 4.19 + KSU fallback image at hand.

## 3. Stage A1 - boot the author's boot.img, no writes

Uses the currently flashed vendor_boot/dtbo (his set cannot be applied by
`fastboot boot`).

```sh
fastboot boot boot-no_ksu.img
```

| What I saw | Duration | PC saw USB? | Meaning | Next action |
|---|---|---|---|---|
| Lockscreen | ___ | ___ | Baseline kernel boots with the flashed vendor set | Go to Stage B |
| Boot animation loop | ___ | ___ | Module signature mismatch (his vendor_dlkm) or vendor mismatch | Wait 10 min, then 8; report |
| Black screen | ___ | ___ | Early kernel/display/DTB issue; cause unknown | Wait 60 s, then 8; report |
| Returns to fastboot | ___ | ___ | Bootloader rejected the image | Report; skip to Stage A2/C |

## 4. Stage A2 - matched set on the INACTIVE slot (writes, optional)

Only if A1 is inconclusive and you want to confirm the baseline on your unit
with his matched dtbo + vendor_boot + boot.

```sh
fastboot flash dtbo_${SLOT_NEW} dtbo.img
fastboot flash vendor_boot_${SLOT_NEW} vendor_boot.img
fastboot flash boot_${SLOT_NEW} boot-no_ksu.img
fastboot --set-active=${SLOT_NEW}
fastboot reboot
```

Rollback: `fastboot --set-active=${SLOT_OLD}; fastboot reboot`.
Same outcome table as A1. If lockscreen is reached here, the baseline is
confirmed on your unit; switch back to SLOT_OLD for Stage B/C or continue.

## 5. Stage B - boot our rebuilt boot.img, no writes

```sh
fastboot boot boot-parity.img
```

Same outcome table. If the bootloader refuses `fastboot boot`, skip to Stage C.

## 6. Stage C - full parity set on the INACTIVE slot (writes)

Only after: backups ticked, SLOT_NEW identified, and an explicit "go".

```sh
# 1. kernel + DTB set (his dtbo/vendor_boot, our boot)
fastboot flash dtbo_${SLOT_NEW} dtbo.img
fastboot flash vendor_boot_${SLOT_NEW} vendor_boot.img
fastboot flash boot_${SLOT_NEW} boot-parity.img

# 2. vendor/odm/vendor_dlkm are logical partitions: use fastbootd
fastboot reboot fastboot          # wait for the fastbootd screen
fastboot getvar is-userspace       # expect: yes
fastboot flash vendor_${SLOT_NEW} vendor.img
fastboot flash odm_${SLOT_NEW} odm.img
fastboot flash vendor_dlkm_${SLOT_NEW} vendor_dlkm.img

# 3. AVB (only if the bootloader rejects the images)
#    Option 1: the port's own vbmeta from the ROM package (recommended first)
fastboot -S 8M flash vbmeta_${SLOT_NEW} vbmeta.img
#    Option 2: AOSP-documented verification disable (changes security state)
# fastboot --disable-verity --disable-verification flash vbmeta_${SLOT_NEW} vbmeta.img

fastboot --set-active=${SLOT_NEW}
fastboot reboot
```

Dynamic-partition notes: `vendor`, `odm`, `vendor_dlkm` are logical partitions
inside (or beside) `super`; they can only be flashed in fastbootd, not in the
bootloader. Never `fastboot flash super` unless you intend to replace every
logical partition. `vbmeta` is not slot-shared; flash the slot you boot.

Rollback (from the bootloader, even if Android fails):

```sh
fastboot --set-active=${SLOT_OLD}
fastboot reboot
```

Or restore from backups in recovery (`dd` back to each by-name partition) if a
slot-level switch is not enough.

Outcome table:

| What I saw | Duration | PC saw USB? | Meaning | Next action |
|---|---|---|---|---|
| Lockscreen | ___ | ___ | Parity boot achieved - paste evidence | Stop; report |
| Boot animation loop | ___ | ___ | Likely vendor_dlkm signature mismatch or vendor mismatch | 8; report |
| Black screen | ___ | ___ | Cause unknown | 8; report |
| Bootloader reboot | ___ | ___ | AVB/dtbo/boot rejection | Flash vbmeta option; report |
| Crash dump / recovery | ___ | ___ | Kernel panic | 8; report |

## 7. Branch handling

- **Lockscreen reached**: stop. Paste the evidence (screenshot/description,
  uptime, `dmesg` if you can get it). The agent does not call it stable.
- **Boot animation loop** (author's signature-mismatch symptom): confirm the
  band that produced vendor_dlkm is the one in `vendor_dlkm.img` and that the
  kernel in `boot-parity.img` is the one with our signing key. Do not reuse his
  vendor_dlkm.
- **Black screen**: wait 60 s, note USB visibility, then force-reboot to
  recovery and pull pstore (section 8). Do not conclude a cause.
- **Bootloader reboot**: usually AVB or an image-format rejection. Try the
  vbmeta option, or restore the old slot.

## 8. Pulling pstore / last_kmsg BEFORE it is overwritten

In the recovery terminal (OrangeFox), before flashing or booting anything else:

```sh
mount -t pstore pstore /sys/fs/pstore 2>/dev/null || true
ls -l /sys/fs/pstore/
mkdir -p /external_sd/kgsl_backup/pstore
cp /sys/fs/pstore/* /external_sd/kgsl_backup/pstore/ 2>/dev/null || true
sync
cat /proc/last_kmsg 2>/dev/null | head -100
```

Limits: if the kernel panicked before the ramoops/pstore backend was registered
(for example a DTB or decompression failure), there is **no record** to pull.
If the device is completely dead (no fastboot, no recovery), the ramoops region
may still hold the log, but you need recovery to read it. Copy the files off the
device before rebooting again; a second boot can overwrite them.

## 9. What to paste back per stage

1. What appeared on the screen and for how long.
2. Whether the PC saw a USB device (fastboot or other), noted before the test.
3. pstore files or `/proc/last_kmsg` if recovery was reachable.
4. The exact commands run.

The agent will diagnose only from that evidence and give one minimal fix patch.

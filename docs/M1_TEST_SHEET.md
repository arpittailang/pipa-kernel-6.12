# M1 test sheet - boot-only image (no adb)

All results are UNTESTED until you send them back.

## Before you start

- Battery >= 50%.
- Backups of boot, vendor_boot, dtbo, vendor_dlkm are verified.
- `fastboot devices` works.
- Nothing is flashed: rollback is a normal reboot.

## Test

```
fastboot boot boot.img
```

(On this bootloader, confirm `fastboot getvar current-slot` first if the device is A/B; the official ROM is slot A only.)

### Outcomes

| What you see | Meaning | What to do |
|---|---|---|
| Stays on the bootlogo, no change for > 2 min | Kernel did not reach init / no console output. Most likely early boot (UART, UFS, regulators) | Hold power to reboot; pull pstore (below) |
| Reboots to bootloader / fastboot | Kernel panicked or watchdog fired | Pull pstore |
| Boot animation | Kernel booted, Android userspace started; some later driver failed | Let it run 5 min, then pstore |
| Lockscreen | Full M1 success | Report and continue |
| Boots then black screen | Kernel up, display/framebuffer problem | Report |
| No USB device on the PC | Gadget/first-stage not reached | Report |
| Device appears as MTP / adb | USB gadget came up (adb may be unavailable by policy) | Report what Device Manager / `lsusb` shows |

Also report: does the PC show any new USB device (name/VID:PID), and does the device show the charging screen?

## pstore after a failed boot (OrangeFox)

1. Reboot to OrangeFox recovery.
2. The ramoops region is exposed at `/sys/fs/pstore` (mount if needed: `mount -t pstore pstore /sys/fs/pstore`).
3. Copy `console-ramoops-0`, `pmsg-ramoops-0` and `dmesg-ramoops-0` (if present) to the SD card or USB storage.
4. Send the files plus a photo of the screen.

If `/sys/fs/pstore` is empty, the RAM was not preserved (a cold power cycle can clear it) - retry the boot and go straight to recovery without power-cycling.

## What to send back

- Result from the outcomes table.
- USB device name (or "none").
- All pstore files.
- The exact image SHA256 you booted (`SHA256SUMS` line).
- If it reaches the lockscreen: a bugreport is not possible without adb; send a screenshot instead.

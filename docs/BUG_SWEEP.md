# Pipa 6.12 port - full bug sweep

Date: 2026-12-17 (device RTC is wrong, timestamps relative)
Device: Xiaomi Pad 6 (pipa), C2 Android 17 system, 6.12.119 port kernel (ATT85 debug image)
Stack: boot_b ATT85 combined image, vendor_boot_b ATT85 (console fix), vendor_b ATT95 (battery + backlight + debug probe)
Method: adb only (shell uid), plus the root probe service (seclabel su) for kernel access. No writes during the sweep.

## Verified working

- Boot to UI: sys.boot_completed=1 in 43-62 s (was 78.9 s before the console fix).
- Touch: NVTCapacitiveTouchScreen and NVTCapacitivePen registered.
- Wi-Fi: enabled, scanning.
- GPU: Vulkan renders (Impeller), KGSL fault storm mitigated.
- Battery: present, 95 %, Charging, Good, 4.352 V, 23.2 C, USB powered (was present=false level=0 before ATT89).
- Backlight: composer drives brightness (ktz8866 logs), no AVC denials (before ATT92: repeated denials, panel could not be re-lit).
- Bluetooth: adapter State ON.
- Composer3 service registered; 316 packages installed.
- Settings tour: 29 of 30 standard pages open cleanly (Status: ok, same Settings pid - no crashes).

## Settings tour details

Tested actions: SETTINGS, WIFI, BLUETOOTH, BATTERY_SAVER, APPLICATION, LOCATION, DISPLAY, SOUND, STORAGE, SECURITY, PRIVACY, LOCALE, INPUT_METHOD, DATE, ACCESSIBILITY, DEVICE_INFO, DEVELOPMENT, AIRPLANE, NFC, CAST, SYNC, USER, ZEN_MODE, NOTIFICATIONS, MANAGE_ALL_APPLICATIONS, HOME, WIFI_IP, VPN, MEMORY_CARD.

- Only `android.settings.DATA_USAGE_SETTINGS` did not resolve. The activity exists (com.android.settings.Settings$DataUsageSummaryActivity), so this is an intent-filter difference, not a broken app.
- No Settings crash or ANR during the tour.

## Crash loops (init service census over ~5.4 h uptime)

| service | restarts | exit | cause |
|---|---|---|---|
| vendor.camera-provider-2-4 | 76 | SIGABRT | CamX::HwEnvironment fatal - no camera kernel driver (CONFIG_VIDEO_QCOM_CAMSS off, camera.ko not shipped) |
| vendor.hvdcp_opti | 76 | SIGSEGV | closed charger daemon expects the stock smb5 charger sysfs; mainline charger driver does not provide it |
| vendor.qrtr-ns | 76 | status 1 | no QRTR transports (/dev/qrtr* absent) - ADSP/modem remoteprocs are not running |
| display-color-hal-1-0 | 76 | status 1 | vendor.display.color@1.5::IDisplayColor/default is not in the VINTF manifest, so the HAL cannot register |
| hyperos4-eye-comfort | 76 | status 0 | process exits cleanly and init restarts it (rc restart_period) |
| pipa-charge-thermal | 19 | status 1 | port helper script exits when no "battery" thermal cooling node exists |

## Missing hardware / dead features

- Sensors: "No Sensors on the device" - ADSP never boots (`/sys/kernel/boot_adsp` wait times out 5 s at boot, `# CONFIG_QCOM_Q6V5_ADSP is not set`). Orientation/auto-rotate cannot work; settings accelerometer_rotation=1 has no effect. This is also why qrtr-ns and the sensors daemons (sscrpcd) loop.
- Camera/video: 0 camera devices, /dev/video* absent, venus modules (=m) not shipped. The camera app itself launches, but there is no hardware behind it. Video recording/decoding is dead.
- GNSS: only the passive location provider exists.
- ADSP/CDSP/SLPI remoteprocs: not running.

## Display / UI

- SurfaceFlinger: repeated `presentOrValidateDisplay 0 presentFence:-1` and `chooseCompositionStrategy failed ... BAD_PARAMETER` bursts (clustered around boot). drm_hwcomposer source is not available in the workspace for a deeper fix.
- Shade/status bar: content renders when the keyguard is dismissed (QS tiles WLAN/Mobile data/Smart Hub/Edit present), but background blur is unsupported (backgroundBlurRadius=0 on all layers), matching the "transparent" look. MI HWC extension service (IMiHwcExtension) is not running and SF is denied find on it.
- Power menu: lives inside the shade UI and is not usable in practice; no reliable on-device shutdown. From a PC: `adb reboot -p` powers the tablet off.
- Refresh rate pinned to 120 Hz via settings (flicker test; panel otherwise switches 60/90/120/144).

## Notes

- The MI logo "scrolling text" was the kernel console on the panel; fixed by removing console=tty0 from vendor_boot (ATT85).
- Kernel taint W during GPU wake comes from the debug patch's own self-test (a synthetic protect-table entry with reg=0 always fails the predicate) - noise, not a hardware fault.
- `screencap` output may not represent the visible UI (the captured PNG matched the size of a known all-black capture).
- Root for debugging is available through the ATT91 probe service (`setprop debug.att93.start 1`, runs /data/local/tmp/att93-probe.sh as u:r:su:s0). No KSU manager install is needed for that; meta-overlayfs is not installed.
- `gh` CLI is not on PATH on this host; `git` is available.

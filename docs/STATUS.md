# PIPA 6.12 PORT - STATUS REPORT (2026-12-17, updated after v6 bring-up)

Xiaomi Pad 6 (pipa) running HyperOS 4 / Android 17 userspace on an ACK 6.12 kernel.
Kernel repo: arpittailang/pipa-kernel-6.12 (this repo). Full history: docs/BOOT_LOG.md.

## Latest milestone (v6 ROM, VERIFIED on device)

- v6 vendor image boots (51 s) with display working and the media stack auto-loaded:
  venus decoder/encoder (/dev/video0-1), camera core (video2-3, 13 subdevs),
  camera.ko + venus modules loaded at boot by pipa-boot-bake.
- Kernel (build 37, e99a3fa): CP-hang fix verified - 0 protected-mode errors, 0 GPU
  hangs, 0 GPU faults (previously 32/32/46 per boot), touch survives screen blanks.

## Working

- Boot on the release kernel (boot_b), ~53-60 s, stable daily use.
- Display/touch/rotation engine (manual rotation verified), DSI/DSC config clean.
- Wi-Fi (ath11k embedded firmware), Bluetooth ON, USB adb/fastboot/fastbootd.
- Battery readings via the health HAL fix; vendor write path fixed (see BOOT_LOG).
- Flash/rollback workflow: slot B only, backups + SHA-256, verified readback.

## Open issues (severity / status)

1. UI scattering, shaking text, random artifacts (HIGH) - OPEN
   Composer presents intermittently fail (presentOrValidate errors), KGSL context-switch
   capture showed TTBR0 mismatches - later shown to be a racy observation, not a real desync.
   Settings ANRs trace to RenderThread blocked in ioctl_kgsl_cmdstream_waittimestampevent
   (GPU not retiring timestamps). Root cause still open.
2. Black screen on every parity build (HIGH) - IN PROGRESS
   CI-built kernels boot (adb fine, boot_completed=1) but compose black frames (screencap
   all-zero while display is ON, DSI PLL(0) lock failed). The release kernel displays fine.
   The GPU bank-bit patch was A/B tested and exonerated (pre-hbb build is black too).
   Experiment running: parity build without the ADSP config fragment (run 34, 7c73c2e).
   If still black: rebuild from the release source commit 5cfb321e.
3. Control Center not touchable (HIGH) - ROOT-CAUSED, blocked
   When the CC opens, SystemUI gives the NotificationShade window an explicit EMPTY
   touchable region (mTouchableInsets=REGION, SkRegion()) - wifi/tiles can never be tapped.
   Notification shade (middle swipe) is touchable. Classic-style workaround is force-
   rewritten (use_control_panel=1 enforced). Needs a SystemUI-side (closed source) fix.
4. No blur / "glass effect" (MEDIUM) - NOT FIXABLE at present
   SystemUI never requests blur (backgroundBlurRadius=0 on all layers); the QTI composer
   cannot compose blur. Fallback applied: settings global disable_window_blurs=1.
5. Auto-rotate/orientation (HIGH) - BLOCKED on sensors
   Display rotates fine when set manually; there are no sensors to drive auto-rotate.
6. Sensors (HIGH) - BLOCKED, major port
   ADSP can be brought up (embedded firmware in ramdisk -> remoteproc running,
   /dev/fastrpc-adsp exists). But HyperOS4 vendor libadsprpc.so speaks the downstream
   ABI; the mainline fastrpc driver answers ENOTTY. The downstream driver source was
   located (MiCode/Xiaomi_Kernel_OpenSource pipa-t-oss drivers/char/adsprpc.c, 4949 lines)
   and depends on legacy ion, subsystem_restart, service-locator, msm_dma_iommu_mapping.
   Porting it is a multi-session kernel project.
7. Camera (MEDIUM) - PARTIAL PROGRESS
   menguizzz camera.ko + CI venus modules load cleanly (sig enforcement disabled);
   Spectra initializes, /dev/video0-1, media0-1, 13 subdevs, provider runs.
   dumpsys media.camera: 0 devices - the sensor/userspace layer is not complete.
8. Mi Video / video playback (MEDIUM) - OPEN
   Mi Video crashed (SIGSEGV in Adreno GL driver memcpy during HWUI draw) and ANR'd.
   venus-core/dec/enc modules now load; playback untested on a displaying kernel.
9. Dolby / miui.misound crash (LOW) - OPEN
   AudioEffect init fails (ec7178ec-... error -3), audio_hw_socket connection refused.
10. GPU timestamp stalls / adreno crashes (HIGH) - OPEN, folded into #1.
    The highest-bank-bit DT property (16) is not parsed by the driver; the working kernel
    effectively runs bank bit 0. The fix patch was built but its benefit is unproven -
    to be re-evaluated after the black-screen regression is solved.

## Kernel/CI pipeline

- CI builds Image + modules from mengguizzz's ack6.12 tree (dc423ac default) with the
  release IKCONFIG config, publishes Image and selected signed modules to the ci-output
  branch. KernelSU disabled (modpost), module signature enforcement currently disabled
  for bring-up, external camera driver build still fails (asm/compiler.h) and is
  tolerated; the author's prebuilt camera.ko is used instead.
- Latest good ci-output: 59782595 (run 33) - displayed black; module loading verified.

## Next steps

1. Finish the black-screen isolation (run 34; then release-commit rebuild if needed).
2. Re-verify camera enumeration and venus playback on a displaying kernel.
3. Control center: look for a MIUI-side setting/overlay that changes the shade touch
   region; otherwise accept as closed-source limitation.
4. Sensors: scope the downstream adsprpc port (driver + ion/dma-buf adapters).

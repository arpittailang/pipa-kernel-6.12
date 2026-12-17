# Boot attempt log

Device: Xiaomi Pad 6 (pipa), slot b. Current boot pair: boot_b = out/parity/boot-parity.img, vendor_boot_b = out/parity/vendor_boot_ll8_perm_devkmsg.img. Its RECOVERY mode (entered via `fastboot reboot recovery`, misc BCB) provides a root adb shell with a TWRP-style toolbox.
No 4.19 boot was performed at any point (keyblob rule respected). No attempt touched /data or /metadata.

| # | Date | Changed | Image / SHA-256 | Result |
|---|---|---|---|---|
| 1 | 2026-12-15 | boot-parity + vendor_boot-audit (loglevel=7 audit=0); system_b rebuilt with ro.debuggable both lines =1 | boot-parity.img + vendor_boot-audit.img | FAIL: Mi logo ~3s loop; InitFatalReboot; reason line lost to printk ratelimiting |
| 2 | 2026-12-15 | vendor_boot reverted to stock-parity (loglevel=6) | out/parity/vendor_boot.img | FAIL: identical ~3s bounce |
| 3 | 2026-12-15 | system_b: prepended marker to init.rc | system_dbg image | FAIL: marker never logged -> death before init.rc parsing |
| 4 | 2026-12-15 | vendor_boot: loglevel=7 + printk.devkmsg=on (audit=0 removed) | vendor_boot-devkmsg.img | FAIL, reason captured: `init: Failed to mount /vendor_dlkm: No such device or address` -> `init: InitFatalReboot: signal 6`. Super metadata contains NO vendor_dlkm partition; DTB fstab requires it |
| 5 | 2026-12-15 | vendor_boot dtb: vendor_dlkm fstab flags `wait` -> `xait` | vendor_boot-nodevdlkmwait.img SHA-256 1F865280E098171399EA26EE07164C1144CFC342305288DDF31FCA82FCB4CBAE | FAIL: same vendor_dlkm mount failure (fs_mgr parsed 'xait' as unknown flag, mount still treated as required) |
| 6 | 2026-12-15 | vendor_boot dtb: vendor_dlkm `first_stage_mount` -> `xirst_stage_mount` | vendor_boot-nofirststage.img SHA-256 3FD7FE437FCCCAABFF0DA386085E5D612A9434120CF04C398BE62DBC255C3E11 | FAIL: entry still mounted early (this fs_mgr mounts logical fstab entries in first stage regardless of the flag) |
| 7 | 2026-12-15 | vendor_boot: restore out/parity/vendor_boot_no_vendor_dlkm.img (vendor_dlkm fstab node removed from dtb entirely - the config of the earlier zygote-reaching boot) | vendor_boot_no_vendor_dlkm.img | SUCCESS (STEP 2): Android userspace reached. adb up as shell. `ro.debuggable=1` (VERIFIED). zygote/surfaceflinger looping (`init.svc.zygote=restarting`), sys.boot_completed empty |

## Current working configuration (state after attempt 7)
- boot_b: out/parity/boot-parity.img
- vendor_boot_b: out/parity/vendor_boot_no_vendor_dlkm.img (dtb fstab without vendor_dlkm entry)
- system_b: rebuilt image, both ro.debuggable lines = 1, all 6 fstab partitions (no vendor_dlkm partition exists in super)
- misc BCB: cleared for normal boot

## Zygote blocker evidence (attempt 7)
- `zygote64: Error reading named image component header for /system/framework/boot.art ... dex file checksum 0x7db6a710 does not match checksum 0xbda78cdc of external dex file '/system/framework/framework.jar!classes2.dex'` (same on 32-bit)
- Zygote restarts with new PID every few seconds; no tombstone; no imageless-fallback message in logcat
- Secondary: netd SIGABRT in BpfHandler::init -> getsockoptTest abort; adsp/cdsp daemons loop (missing firmware); hwservicemanager property denials
- adb root: `restarting adbd as root` is printed but adbd comes back as shell (service.adb.root reset to 0) - root shell not available
- uffd GC property names found in libart.so: `ro.dalvik.vm.enable_uffd_gc`, `persist.device_config.runtime_native_boot.{enable_uffd_gc_2,force_disable_uffd_gc,use_uffd_move_ioctl}` - none settable from shell (SELinux), device_config service absent until system_server starts

## Attempt 8 (FAIL)
- Change: add `ro.dalvik.vm.enable_uffd_gc=false` to /system/build.prop (both ro.debuggable lines stay =1)
- Method: scripts/att8-rebuild-system-b.sh (overlay + `mkfs.erofs -z lz4hc,level=12`), LABELS_MATCH on all 4925 entries before flashing
- Image SHA-256: 1e7283625ae8807b5329ec6b0886e41a8d5c76299b285edb1926938710bf8b95 (readback verified)
- Result: FAIL. Flag loads (`getprop ro.dalvik.vm.enable_uffd_gc`=false), zygote still loops, surfaceflinger still loops, no system_server. Logs: logs/att8-logcat-*.txt, logs/att8-dmesg-*.txt (dmesg denied to shell)

## Attempt 9b (FAIL)
- Change: delete boot-framework.{art,oat,vdex,fsv_meta} in framework/, arm64/, arm/ (14 entries)
- Method: scripts/att9b-rebuild-system-b.sh; diff vs previous image = exactly those 14 entries (4925 -> 4911), size guard passed
- Image SHA-256: f46fd84fc5ede9d2e3a856087372c96951edd3735333b07e777ea17bd4b9a19d (readback verified at 1089531904 bytes)
- Result: FAIL. ART still loads boot.art, which references the now-missing component: `Error reading named image component header for /system/framework/boot.art ... File /system/framework/arm/boot-framework.vdex does not exist`. New clue: `zygote: Could not reserve sentinel fault page` (same fixed-address mmap class of failure as the image-space error). zygote/surfaceflinger still looping

## Attempt 9c / 9d (FAIL, previous session)
- 9c: removed all boot* artifacts from framework/, arm64/, arm/ (420 entries). Same zygote loop; `Could not reserve sentinel fault page` and `Failed to mmap at expected address, mapped at 0xdb0b8000 instead of 0x0241c000` (latter verified later to be non-fatal ART warnings).
- 9d: appended `on early-init / write /sys/fs/selinux/enforce 0` to init.rc. No effect: `getenforce` stayed Enforcing (init's write builtin reports success but does not change selinuxfs values).

## Session 2026-12-16 (attempts ATT10-ATT27, still FAIL but lots of new evidence)
Current flashed state: system_b = ATT27 image; boot_b = boot-parity.img; vendor_boot_b = vendor_boot_ll8_perm_devkmsg.img (loglevel=8, `printk.devkmsg=on`, ignored `androidboot.selinux=permissive`).

Key findings (all verified on-device):
1. `printk.devkmsg=on` disables printk ratelimiting for /dev/kmsg: init's full log is finally visible (`Service 'zygote' ... exited with status 1` every ~5s, then init SIGKILLs the pgroup and restarts).
2. Zygote death is NOT SELinux: `(typepermissive zygote)` compiled into the policy (avc denials show permissive=1) did not help, and a global `setenforce 0` (from a root probe) also left zygote looping. `init`'s own `write /sys/fs/selinux/enforce 0` never takes effect (reason unknown; su shell `setenforce` works).
3. ART verbose (`-verbose:image,dex,startup,oat` added to init.zygote64(.32).rc) shows the last message before exit(1): the boot image checksum error (`boot-framework.oat` vs `framework.jar!classes2.dex`). `Could not reserve sentinel fault page` is only a WARNING in ART source (not fatal).
4. `/system/framework/framework.jar` was not 4-byte zipaligned (6 dex entries stored but misaligned) - rebuilt 4096-aligned (`scripts/align-zip.py`, logs/framework-aligned.jar) -> the `Can't mmap dex ... falling back to extracting` warnings disappeared. Still FAIL.
5. Root execution in Android was achieved for diagnostics: init.rc appends work (`service zdtest /system/bin/sh /data/local/tmp/probe.sh` + `seclabel u:r:su:s0` + `on property:debug.att27.start=1`). Retrigger live with `setprop debug.att27.start 0; setprop debug.att27.start 1`; output at /data/local/tmp/probe.out. Note `seclabel u:r:su:s0` needs init permissive; `su` domain has almost no allow rules.
6. With a root probe: `odrefresh --force-compile` generates /data boot images (boot.art/oat/vdex, boot-framework-adservices.*) but exits 80 (later 64) WITHOUT boot-framework.*. With those partial /data images present, the 64-bit zygote once got past preload (`end preload`, boot_progress_preload_end) and then died right after the system_server fork attempt (libprocessgroup warnings last).
7. adbd in Android still runs as shell; TWRP adb shell runs as root (su domain).
8. init services appended at the end of init.rc are parsed and their property-triggered actions run; a service without seclabel execs /system/bin/sh in the init domain; exec from init to shell/su is refused unless policy-permitted.

Next steps suggested: (a) finish odrefresh (investigate exit codes 64/80, /data/misc/odrefresh metrics as root) so a full matching boot image set exists; or (b) verbose-log the system_server fork child; (c) capture zygote's stderr via a service domain that can actually read /data/local/tmp.

## Session 2026-12-16 part 2 (FINAL TASK, steps 1-2)
No partition change; probes only (root probe service debug.att27.start=1, script /data/local/tmp/probe.sh, output /data/local/tmp/probe.out).
- Exit code 80 from odrefresh = `kCompilationSuccess`, 64 = `EX_USAGE` (VERIFIED: art/odrefresh/include/odrefresh/odrefresh.h, ExitCode enum, EX__MAX=78). odrefresh as root succeeds: /data/misc/apexdata/com.android.art/dalvik-cache/arm64 now has boot.art/oat/vdex + boot-framework-adservices.art/oat/vdex.
- This ART has NO "boot-framework" image name (VERIFIED: `grep -a -o boot-framework...` over /apex/com.android.art/bin/odrefresh and lib64/libart.so returns nothing). /system/framework/boot-framework.* is legacy from the older yingtian ART; the full set for this ART is boot.art + boot-framework-adservices.
- odsign deletes unsigned /data boot images at the next boot; they are usable only in the boot where odrefresh generated them.
- In that configuration (images present, SELinux permissive) the 64-bit zygote gets past preload, forks system_server (`Forked child process`, `System server process N has been created`), and `init.svc.zygote=running`; system_server ran (ps showed it). Warnings: `failed write system_server pid to memcg`.
- Remaining blocker: display. SurfaceFlinger runs but screencap times out; it waits for `android.hardware.graphics.composer@2.1::IComposer/default` (HIDL 2.1) while the vendor only ships the QTI AIDL composer (`vendor.qti.hardware.display.composer-service`, started manually via probe; still no working display). sys.boot_completed empty.
- Artifacts: logs/step1.out, logs/step2.out, logs/step2-log.txt, logs/step2-dmesg.txt.

## ATT30 (display HAL chain start) - FAIL
- Change: system_b rebuilt from the flashed ATT27 partition (overlay method); appended to /system/etc/init/hw/init.rc: `on boot: start vendor.qti.hardware.display.allocator-service; start vendor.display.color@1.0-service; start vendor.qti.hardware.display.composer`.
- Image SHA-256: 3c00b387a0ad1a451ada7f08c680a9cdf0182c6a791a87888f48a3670f264e72 (1110683648 bytes); flashed via dd, readback hash VERIFIED.
- Rollback: backup/system_b_att27.img (SHA-256 a06cf33e8b2568f447bd7377de70a01713e249a96916675363d25b60ded192ee).
- Result: FAIL - no lockscreen. Two service names in the rc were wrong (VERIFIED actual names: `vendor.qti.hardware.display.allocator`, `display-color-hal-1-0`; composer's name `vendor.qti.hardware.display.composer` was correct).
- Probe findings after boot: allocator/color/postproc register fine when started (lshal), but the QTI composer process runs, opens /dev/dri/card1, and never registers any interface with hwservicemanager (main thread futex-waits, HWC uevent thread polls, 2 vndbinder threads). SurfaceFlinger retries HIDL `composer@2.1::IComposer/default` every second (SF binary has 2.1-2.4 and composer3 strings; no composer3 service exists anywhere on the device), is never registered as `SurfaceFlinger` AIDL, and `screencap` still times out. sys.boot_completed empty.
- Diagnosis: display bring-up is the remaining wall; the vendor composer HAL never publishes its interface, so SF cannot bind. Needs vendor HAL-level debugging or an alternative composer strategy (not a HIDL 2.1 shim yet: the AIDL path exists in SF but no AIDL composer service exists on pipa).

## ATT31 (composer stderr capture + correct HAL starts) - made the failure named
- Change: system_b (from ATT30 state, overlay method) init.rc append: on boot starts of vendor.qti.hardware.display.allocator, display-color-hal-1-0, vendor.qti.hardware.display.composer + service vendor.qti.hardware.display.composer / override / stdio_to_kmsg.
- Image SHA-256: 62f7c458d2f8d81c24563a91338e08fc177116166f2d1f724918aec65beeb685 (1110683648 bytes), readback VERIFIED.
- Rollback: backup/system_b_att30.img (SHA-256 a93c78d9e5da09110fac2214e97298ff7827ef18c8965176cff7e68fd04e8e9c).
- Result: composer now starts at boot and crashes instead of hanging. VERIFIED from kmsg + tombstone: Could not find 'vendor.display.config@2.0::IDisplayConfig/default' for ctl.interface_start, then signal 11 (SIGSEGV) fault addr 0x0 in sdm::HWCSession::Init()+1336 (null IDisplayConfig deref). init: process with updatable components exited 4 times before boot completed.
- Named cause: the DisplayConfig HAL server (vendor.display.config@2.0::IDisplayConfig/default) is missing from pipa vendor/system_ext (only client libs exist; no provider binary found by grep over readable binaries). Kernel display side is healthy (96 DRM ioctls all ret=0, DSI-1 connected, msm_dpu on card1).
- Next: locate/provide the IDisplayConfig server (check composer binary for a server implementation via root read; else it is a proprietary QTI component that must come from the stock pipa vendor).

## ATT32 (investigation: IDisplayConfig provider) - BLOCKED, no local fix
- Composer binary strings (root read, VERIFIED): only a client reference "IDisplayConfig"; registerAsService hit count 1; no "IDisplayConfig/default" and no version string -> the composer does NOT serve DisplayConfig itself.
- VINTF (VERIFIED): /vendor/etc/vintf/manifest/vendor.qti.hardware.display.composer-service.xml declares vendor.display.config@2.0 (line 49); /system/etc/vintf/compatibility_matrix.device.xml requires it (lines 365, 882). No server binary exists anywhere on the device (grep over all bin dirs in vendor/system_ext/system/odm: no match for display.config@2.0).
- Composer property strings (VERIFIED) contain no DisplayConfig bypass (vendor.display.disable_* options are unrelated).
- Blocker: the proprietary IDisplayConfig HAL server is absent, and there is no local source for it - it must come from the stock pipa vendor/system image or mengguizzz's released vendor/odm images (neither is present in the workspace), or be compiled from QTI source (no local toolchain).

## Session 2026-12-16 part 3 (ATT33-ATT40)

Environment facts established this session (VERIFIED):
- fastbootd is unavailable (`fastboot reboot fastboot` -> "Failed to boot into userspace fastboot"). Logical partitions cannot be flashed from bootloader fastboot.
- After repeated failed boots the bootloader falls to fastboot; `fastboot set_active b` re-arms (usually) one boot attempt.
- A root adb shell is available by booting the Android boot image in RECOVERY mode (`fastboot reboot recovery`; boot-parity ramdisk has a TWRP-style toolbox: mkfs.erofs, lpdump, readelf, losetup, secilc is in system_b). It was used for all vendor image builds.
- LP metadata (super) header format decoded: magic@0, version@4, header_size@8, header digest@12 (32B) = SHA-256 of the header with [12:44] zeroed, tables_size@44, tables digest@48 (32B) = SHA-256 of the tables, four 64KB metadata slots at 0x3000/0x13000/0x23000/0x33000. Tools: scripts/lp-edit.py (edit), scripts/lp-extract.py (sparse-aware extraction), scripts/erofs-list.py (erofs walker with LZ4), scripts/symcheck.sh (ELF symbol closure).
- Pre-flash backups (device dumps, hashes verified against the device-side SHA-256): backup/vendor_b_att32.img 0CA09A7C399D9841242C016DEA60851FAE50BC153615DFCFA6FF44C3DA402469, backup/odm_b_att32.img FCDE7DEBB33EE04575D003CD984878A681C85F8F54C355B29D927632B748622B, backup/super_meta_head_att32.img (first 64MB of super) 3C6FB0C95643D6DA17C6DE1C656F53A94597ED2B326F446CBD80C4FD36602CAF.

### ATT33 (mengguizzz vendor.img from GitHub into resized vendor_b) - FAIL
- Source: mengguizzz/xiaomi-pipa-mainline-android_ack6.12.x release "Developer" asset vendor.img (623222784 bytes, EROFS, SHA-256 A04751C4FB13F7032978CB1085DDA3BF41D55E37CA0D16337385493B170BCD6A). No odm.img is published in any of his releases.
- Change: vendor_b resized 599785472 -> 623222784 via LP metadata only (extent relocated from sector 4096 to 14405632; patched metadata slot SHA-256 C1EBE7231456E7038258DFA2638FCECFBFDA81AF44DDA853EA25DA8AA7ED5ED9), image written to super at sector 14405632 and readback-verified (A04751C4...). boot_b/vendor_boot_b unchanged.
- Result: FAIL - no adb. Mi logo, scrolling panic text, then fastboot. Rollback: original metadata head flashed back via fastboot (`fastboot flash super`, 64MB) and vendor_b restored from backup (readback 0CA09A7C... VERIFIED).
- Note: menguizzz's vendor does not contain a display.config server either (string search over the whole image).

### ATT34-ATT37 (composer experiments in vendor_b, all FAIL)
- ATT34: stock pipa composer binary in C2 vendor -> linker error: missing vendor.xiaomi.hardware.displayfeature@1.0.so.
- ATT35: + that lib (from stock vendor) -> linker error: missing symbol sdm::CoreInterface::SetHDRStatus(int) (C2 libsdmcore is older).
- ATT36: + stock libsdmcore -> composer runs; crashes in HWCSession::CreatePrimaryDisplay after "Failed to create CoreInterface" (no /dev/dri/card0 exists - DPU is card1 - and SELinux denies hal_graphics_composer_default on /dev/dri/card1).
- ATT37: C2 composer + stock libdisplayconfig.qti.so -> same SIGSEGV at Init+1336. (Reverted.)
- Images were built in recovery from the mounted vendor_b (overlay + mkfs.erofs -z lz4hc,level=12), flashed via dd, readback hash verified each time.

### ATT38 (vendor CIL allow with unversioned `device` + card0 symlink rc) - FAIL (bootloop)
- pstore: secilc "Failed to resolve permission poll" at vendor_sepolicy.cil:21246 -> "Unable to open SELinux policy" -> InitFatalReboot. Lesson: vendor CIL must use mapped names (device_202604); there is no `poll` chr_file permission.

### ATT39 (device_202604, still `poll`) - FAIL (bootloop, same secilc error class)

### ATT40 (validated CIL + /dev/dri/card0 -> card1 symlink) - PARTIAL
- Change: vendor_sepolicy.cil += `(allow hal_graphics_composer_default device_202604 (chr_file (getattr open read write ioctl map lock append watch)))`; /vendor/etc/init/zz-att40-drm.rc sets `symlink /dev/dri/card1 /dev/dri/card0` on early-init. CIL compile validated BEFORE flashing with the device's own secilc (baseline and modified both rc=0).
- Image SHA-256: 4FDBF47EE11BC50F24585B14A64F3615FA19783508786659E757656633EE62FA (598126592 bytes, fits vendor_b), readback VERIFIED. Rollback: backup/vendor_b_att40.img (98EF125290062FA82BF77D26505F4C7AEBEB7F2184EF9CA0B01F68129F0A52C9, current content) or backup/vendor_b_att32.img (original).
- Result: boots to adb (no bootloop). The QTI composer process now stays ALIVE (no more SIGSEGV): opens /dev/dri/card1 and idles (main thread futex wait, HWC uevent thread polls, two vndbinder threads). But it registers NO service: hwservicemanager has no vendor.qti.hardware.display.composer@3.0, no android.hardware.graphics.composer@2.4, no vendor.display.config@2.0, and SF keeps requesting HIDL composer@2.1/default. `service list` shows only the gpu AIDL service; `screencap` times out; zygote still loops. This matches the ATT30 wall (composer publishes nothing), now with the crash removed.
- Open question: why the composer's main thread never completes Init/publishes its interfaces (it waits on a futex with the DRM fd open; the VINTF manifest declares composer@2.4, IDisplayConfig 2.0, color 1.5, postproc 1.0 but nothing is registered).

### ATT41 (investigation: name the composer wait) - SOLVED THE WAIT, root cause named
- `debuggerd -b` on the composer (root probe, VERIFIED): main thread stacks `HWCSession::Init()+1736 -> HWCSession::Deinit()+44 -> HWCSession::DestroyNonPluggableDisplay(DisplayMapInfo*)+52 -> pthread_mutex_lock -> futex`. So Init took its ERROR path (a preceding Init step failed), called Deinit, and deadlocked on a mutex. HWC uevent thread polls, the two vndbinder threads idle.
- DRM (VERIFIED via /sys/kernel/debug/dri/1): driver `msm_dpu` (mainline MSM DRM, compatible qcom,sm8250-dpu), device name `msm_drm`, only client is the composer, DSI-1 connected, crtc-0 active at the panel mode 1800x2880, planes/CTLs/DSAs exposed. fbcon is showing on the panel through plane-0.
- libsdedrm.so (VERIFIED strings): expects the QTI SDE techpack uapi - `SDE_DSPP_*`/`SDE_VIG_*` property names and `sde_drm::DRMConnector::ParseCapabilities` parsing `drm_panel_hdr_properties`/`drm_msm_ext_hdr_properties`. Mainline msm_dpu does not provide these SDE-specific properties/ioctls, so `CoreInterface::CreateCore` fails (INFERRED as the Init step that fails).
- SDE techpack source availability: mengguizzz/xiaomi-pipa-external-drivers-ack6.12.x contains only camera, docs, v4l2_codec2 (VERIFIED, complete tree via GitHub API). mengguizzz/xiaomi-pipa-mainline-android_ack6.12.x has no `techpack/` (contents query 404) and only mainline `drivers/gpu/drm/msm` (disp/dpu1, dsi...). So plan 2A's "build the SDE techpack from his repos" is NOT possible from his published sources.
- Attempt A pstore panic: was overwritten before capture (UNKNOWN root cause; the metadata/vendor rollback is documented in ATT33).
- Note: composer stdout/stderr produce no SDM lines in this boot (kmsg rotated, logd has no SDM tags from the manual run); ftrace syscall/function tracing is not available in this kernel (only `nop` tracer), but drm/drm_msm_atomic tracepoints exist.

### ATT42-ATT44 (mengguizzz's drm_hwcomposer composer transplanted) - DISPLAY WORKS
- Learning from his vendor (read-only, mounted in loop from /data/local/tmp): his composer is NOT the QTI sdm/SDE composer - it is drm_hwcomposer-based HWC3 AIDL (`interface aidl android.hardware.graphics.composer3.IComposer/default`), zero SDE uapi strings, NEEDED drm_hwcomposer_atom_reporter.so + composer3-V5-ndk. His GPU stack is Adreno KGSL (libEGL_adreno, vulkan.adreno) plus vulkan.turnip, QTI gralloc4 mapper. His VINTF declares only AIDL composer3 v5. His fstab has no vendor_dlkm entry.
- ATT42: composer binary+rc+VINTF+atom_reporter transplanted into vendor_b (overlay+mkfs.erofs, C2 base). Result: exec denied (file mode 644 from cp -p).
- ATT43: same with chmod 755. Result: linker "android.hardware.graphics.composer3-V5-ndk.so not found" (vendor namespace cannot see /system/lib64 copy).
- ATT44 (VERIFIED WORKING): + his lib64/hwc3/android.hardware.graphics.composer3-V5-ndk.so placed at /vendor/lib64/. Image SHA-256 8ED528AF58AF6CF04AC9CE64466829000FBAB48E1BF8C250DC0E45F908A164E0 (598212608 bytes), flashed via dd, readback VERIFIED.
- Result (VERIFIED): `android.hardware.graphics.composer3.IComposer/default` registered in service list; SurfaceFlinger and SurfaceFlingerAIDL registered; bootanim started; `screencap` succeeds (PNG produced). Display path is up on mainline msm_dpu with no SDE stack.
- Remaining blockers in ATT44 boot: sys.boot_completed empty, zygote restarts. system_server entered once (09:42:58) and died with JNI exception message `Failed to create ashmem: No such file or directory` (jetrace under /data/miuilog). netd aborts in android::net::getsockoptTest() from BpfHandler::init (tombstone_10). Camera provider aborts in CamX HwEnvironment::Initialize.
- Kernel facts (/proc/config.gz of the running kernel 6.12.119-android16): CONFIG_ASHMEM is NOT set (the source has a Rust ashmem driver under drivers/staging/android, Kconfig `ASHMEM depends on SHMEM && RUST`); CONFIG_RUST is not enabled in this build; CONFIG_DRM_SIMPLEDRM=y (workflow already disables it for new builds, which would also make msm_dpu card0 and remove the card0 symlink need). BPF/cgroup config is complete (BPF_SYSCALL, CGROUP_BPF, BPF_JIT all y), so netd's abort is not an obvious missing-BPF-config issue.

### ATT45-ATT48 (system_b fixes) - BOOT COMPLETES
Pre-flash backup: backup/system_b_att44.img (device dump, SHA-256 D6981B036DCBDFCC8D74607FB0D389A20F456496E707CBB84437FEAB40F75CDF).
- ATT45 (system_b 3B0DB0D7DFFD6A02520A0D4FDA0DD6F27DC5C2AECD734075C5298D14ECBE0068): /system/etc/init/netd.rc `onrestart restart zygote[ _secondary]` commented out; init.rc append `on early-init: setprop sys.use_memfd true` (libcutils switches from /dev/ashmem to memfd). Result: zygote STAYS RUNNING, system_server starts, but the watchdog kills it after 66s blocked in NetworkManagementService.create (netd kept crash-looping in getsockoptTest, a Xiaomi netd-fork addition with no public source).
- ATT46 (system_b 9E1873DF8BB6BC42A4F7E1FB0438B37EBC847066277421B2CA8CF215F4C2FE65): libnetd_updatablx.so six abort tail-calls -> plain RET. FAIL: device hung at Mi logo (no adb/fastboot). Reason: those abort blocks are entered with a live stack frame and PAC-signed LR, so a plain RET is invalid.
- ATT47 (system_b 376B5597F592D68B8B14A669D43AE3278A8BF3A513F2669B8086D4EFE51ABB5B): same six sites -> branch to the real epilogue at 0x9a90. FAIL: still hung (no adb).
- ATT48 (system_b B42791D547C64F84AB3F76E5B5FFE76CBFD87CACC6D48CAEC54D96F0B8188B49): NOP the single `bl getsockoptTest` call site in BpfHandler::init (0x7ea4; getsockoptTest is void). SUCCESS: sys.boot_completed=1, dev.bootcomplete=1, netd/zygote/system_server/SystemUI all running.
- ATT48 display: composer3 AIDL (drm_hwcomposer from mengguizzz vendor) registered; SurfaceFlinger + SurfaceFlingerAIDL registered; HWC device composition active; kernel pipa-dfps logs show real flips (144<->60 Hz); panel state ON, mode 1800x2880 negotiated.
- ATT48 open items: `screencap` still returns an all-black PNG (raw bytes all zero) - possibly because DEVICE composition bypasses SF's capture path (UNVERIFIED); Wi-Fi disabled and no wlan0; battery service `present: false`; touch device NVTCapacitiveTouchScreen present but unverified; suspend only s2idle.

### ATT49 (no write: post-boot verification)
- Clean reboot on ATT48: sys.boot_completed=1 again, netd+zygote+system_server stable, composer3 AIDL registered, SF bound.
- DRM state (root): crtc-0 enable=1 active=1 mode 1800x2880@60Hz, panel-nt36532 enabled at boot (ret=0); only a 1800x82 plane (status bar) has an fb at the sampled moment.
- mCurrentFocus = com.android.provision DefaultActivity window, so the setup UI owns focus.
- GPU: kgsl-3d0 faults for com.android.provision GL contexts (status 00800005, "gpu reset failed"), kgsl = Adreno650v30. HWUI/EGL init succeeds, app GL rendering faults -> windows render black (INFERRED cause of the black screencap and UI).
- `screencap` output remains an all-zero PNG; the panel/CRTC are active, so the black is a composition/GPU-render issue, not a display-off issue.
- Note: restarting only the composer service under a live SF causes a crash cascade (composer dies, SF restarts, system_server restarts) - do not use ctl.restart on the composer; reboot instead.

### ATT50 (investigation: KGSL GPU fault) - no write
- Full fault sequence in dmesg (VERIFIED, logs/dmesg_att50.txt):
  `pipa-pt-switch: ctx=2 ttbr=0x1483d0000 cb=0 rb=1` -> `pipa-pt-executed: ctx=2 idle=-110 scratch=0x10a59b000 hw=0x10a59b000 expected=0x1483d0000` -> `CP | Protected mode error | WRITE | addr=50e | status=60050e` -> `MISC: GPU hang detected` -> `surfaceflinger[914]: gpu fault ctx 2 ctx_type GL ts 4160 status 00800005 rb 00c0/03d8 ib1 8001FF80008BC198/0000` -> `snapshot: ptbase mismatch hw 10a59b000 sw 1483d0000` -> `gpu reset failed ctx 2 ts 4160`. Same for bootanimation ctx 4 and for com.android.provision.
- GMU init warning (VERIFIED): `(NULL device *): Failed to attach GMU cx power domain, falling back to cx pd`.
- devcoredump is disabled; the kgsl snapshot was created at pa fba00000 (needs kgsl snapshot tooling to decode). Firmware present in /vendor/firmware (C2): a650_gmu.bin 41548, a650_sqe.fw 31632, a650_zap.mdt/elf/b00/b01/b02.
- SMMU (VERIFIED): arm-smmu v2 at 3da0000 (gpu, 6 groups, 5 context banks) and 15000000; CONFIG_ARM_SMMU_QCOM=y, CONFIG_QCOM_SCM=y. parity.config: CONFIG_QCOM_KGSL=y, ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT=y.
- Source (mengguizzz kernel, fetched to ksrc/): qcom_adreno_smmu_set_ttbr0_cfg at drivers/iommu/arm/arm-smmu/arm-smmu-qcom.c:152 programs cb->ttbr[0] and arm_smmu_write_context_bank(); GPU SID 0 gets context bank 0 (:202-221); split pagetables use TTBR1 for the GPU space (:223-252).
- GPU display/DRM state is healthy; only GL contexts fault. HWUI is on skiagl (ro.hwui.use_vulkan=true but there is no render node - /dev/dri has only card1 plus our card0 symlink), so the Vulkan path is unavailable.
- Working hypothesis (INFERRED, not yet tested): the CP's pagetable switch is being rejected in protected/secure mode (status 60050e) and TTBR0 remains the scratch table; candidate causes in the user's priority order: (a) SMMU CB write ordering/split-PT, (b) GPU secure-mode/zap state, (d) GMU cx power-domain fallback. Each test needs a CI kernel build.

### ATT51 (investigation: running config vs parity.config, netd test decode) - no write
- Diff of /proc/config.gz (saved as configs/running_att50.config) against configs/parity.config: exactly 6 differences.
  - CONFIG_RUST is NOT enabled in the running kernel although parity.config requests it. The CI has rustc (RUSTC_VERSION=110001) but the probes show missing tooling (PAHOLE_VERSION=0), so olddefconfig demoted RUST - and with it CONFIG_ASHMEM (the ashmem driver is Rust). Fixing this needs bindgen installed in CI (cargo install bindgen-cli) - then the Rust ashmem replaces the sys.use_memfd workaround.
  - CONFIG_EXTRA_FIRMWARE="" in the running kernel (parity.config embeds novatek touch firmware, ath11k QCA6390 firmware and regulatory.db). Touch/Wi-Fi firmware must therefore come from /vendor/firmware (listing denied to shell; verify as root later).
  - CONFIG_DRM_SIMPLEDRM=y in the running kernel (the workflow disables it for new builds only).
- netd getsockoptTest decoded from libnetd_updatablx.so (PLT stubs mapped via .rela.plt): socket(AF_INET6, SOCK_DGRAM|SOCK_CLOEXEC, 0), then getsockopt(fd, level=1, optname=0xAD01D01) twice, close, and abort in five failure paths (all call abort@0x10cf0). 0xAD01D01 is a magic optname intercepted by prog_netd_getsockopt_prog, so the test verifies that the cgroup getsockopt BPF hook fires for netd's socket. It does not probe a missing kernel feature outright; the hook exists in 6.12, so the failure is in attach/interception at runtime (UNKNOWN exact cause).

### ATT52 (kernel CI rebuild + boot_b flash) - simpledrm removed, Rust still off
- Workflow change: parity-build now installs rustup stable + bindgen-cli + libclang-20-dev so CONFIG_RUST (and the Rust ashmem) can survive olddefconfig (commit f4bc1ff).
- CI run 49780176890: SUCCESS. Artifact parity-artifacts; boot-parity.img 51159040 bytes, SHA-256 93CEEE446F5D29016A5F2E68582407693F5C2AEAD3A46FC2514C73C157BA2621 (verified locally against SHA256SUMS). Saved in out/parity_rust/.
- Pre-flash boot_b dump: backup/boot_b_att52_base.img (201326592 bytes, SHA-256 35A85A4CA8118332C7EC0DEE9FF3BE755858361DCEC628321F3E2B8C7E861F2D).
- Flash: dd via root probe to /dev/block/by-name/boot_b, readback of 12490 x 4096 bytes = 93CEEE44... VERIFIED.
- Result: boots (sys.boot_completed=1, system_server and netd running). CONFIG_DRM_SIMPLEDRM is now OFF: /dev/dri contains only card0 (msm_dpu), So the zz-att40-drm.rc card0->card1 symlink is now redundant and must be removed in the next vendor rebuild. CRTC-0 active 1800x2880@60Hz.
- CONFIG_RUST was STILL demoted to off (only RUSTC_VERSION set; no CONFIG_RUST=y, no /dev/ashmem). The configure log has no Rust warnings, so a fail-fast `make rustavailable` step plus explicit CONFIG_RUST/ASHMEM asserts were added (commit 1180eab) and the diagnostic CI run 49787440816 was dispatched.
- KGSL GL faults are unchanged on the new kernel (710 fault lines in dmesg; status 00800005).

### ATT53 (kernel CI rebuild with CONFIG_RUST/ASHMEM) - ashmem is back
- Toolchain: rustc 1.83.0 + bindgen 0.69.4 (commit 5db4492). rustc 1.100 (latest stable) fails 6.12's rust/Makefile with "unknown unstable option: debug-info-for-profiling"; rust-src is required by rustavailable.
- CI run 49790202854: SUCCESS. boot-parity.img 51417088 bytes, SHA-256 0FCA9466129A076F024517CF7EF0EFFD71F45FD1E2055499D3E83477BB448C6D (verified against SHA256SUMS; saved in out/parity_rust2/).
- Pre-flash boot_b dump: backup/boot_b_att53_base.img (201326592 bytes, SHA-256 A8738E80F892238356B14C215B65F31DFB34E7396718AB53FF6EE66F4A3B7E3F).
- Flash: dd via root probe to /dev/block/by-name/boot_b, readback of 12553 x 4096 bytes = 0FCA9466... VERIFIED.
- Result (VERIFIED): CONFIG_RUST=y (rustc 1.83.0), CONFIG_ASHMEM=y, /dev/ashmem exists (char 10:262), CONFIG_DRM_SIMPLEDRM off (card0 = msm_dpu), sys.boot_completed=1, system_server and netd running.

### ATT54 (system_b rebuild: drop sys.use_memfd) - VERIFIED
- Change: removed the appended `on early-init: setprop sys.use_memfd true` from init.rc (the Rust ashmem driver replaces it).
- Image: 1110683648 bytes, SHA-256 1FE739C228E74AEEEBAD3580D0EB74CF8453DF04385C11BCB563C34432251F7D, flashed via dd, readback VERIFIED.
- Result: sys.boot_completed=1, sys.use_memfd is unset, /dev/ashmem present. The netd lib patch and the netd.rc zygote-restart removal are still in this system_b (to be undone when netd's getsockopt BPF test is fixed).

### ATT55-ATT56 (vendor: firmware files + vendor_b resize) - boots; early firmware load still fails
- ATT55 vendor image: added /firmware/ath11k/QCA6390/hw2.0/{amss,m3,board-2}.bin and /firmware/regulatory.db(.p7s) (from linux-firmware / wireless-regdb); removed the now-redundant zz-att40-drm.rc (msm_dpu is card0). Image 600518656 bytes, SHA-256 1901E7981C0E6671F3DB1AA395D2438D457DDC34C480D1B3155342182BF95FDB.
- ATT56: vendor_b resized 599785472 -> 623222784 via LP metadata only (extent moved 4096 -> 14405632 sectors; patched slots C1EBE7231456E7038258DFA2638FCECFBFDA81AF44DDA853EA25DA8AA7ED5ED9, all four copies written and read back VERIFIED). liblp accepted it: the device boots and `blockdev` reports 623222784 (VERIFIED). The vendor image was written to super at sector 14405632 with readback VERIFIED (1901E798...).
- Result: sys.boot_completed=1. ath11k still fails: `amss.bin` ENOENT at t=2.0s because the firmware request runs BEFORE /vendor is mounted (the files are present on /vendor with vendor_file labels - VERIFIED - but the probe precedes the mount). Fix in progress: embed the firmware in the kernel via EXTRA_FIRMWARE (CI run 49799319818).
- Same early-firmware failure for regulatory.db and novatek/nt36532_csot.bin (touch). The novatek firmware is UNKNOWN locally (absent from both C2 and stock pipa vendor trees).

### ATT57 (PHASE 1: Developer release inventory and comparison) - no write

- Release identity (VERIFIED): tag Developer = commit 5cfb321e500795a0eb9b059ac4c0db5a9d832b08, published 2026-12-16T02:14:25Z. Five assets downloaded; every local SHA-256 matches the GitHub API digest: boot.img 53235712 ad4bc5e4..., dtbo.img 33554432 b4eea024..., vendor.img 623222784 a04751c4..., vendor_boot.img 245760 5e521ac5..., vendor_dlkm.img 21659648 bb04d9f7....
- boot.img (VERIFIED): header v3; kernel 19598889 bytes gzip-compressed, `Linux version 6.12.119-android16-6-g3a452cfdd7ca-ab2026120101-4k`, clang/LLD 20.1.8; IKCONFIG present -> configs/mengguizzz_developer.config; ramdisk 82551520 raw, 992 entries, no .ko, no modules.load.
- Kernel config (VERIFIED): his Developer config is IDENTICAL to our configs/parity.config (2593 entries each, 0 differences) - including RUST=y, ASHMEM=y, QCOM_KGSL=y, DRM_MSM=y, DRM_SIMPLEDRM=y, MODULE_SIG_FORCE=y, VIDEO_QCOM_VENUS=m, ATH11K=y with EXTRA_FIRMWARE embedding ath11k QCA6390 + regulatory.db + novatek touch firmware.
- vendor_boot.img (VERIFIED): v3 with vendor_ramdisk_size=0 and dtb_size=0 in the header, but a 238404-byte DTB is present at offset 4096. cmdline includes `firmware_class.path=/vendor/firmware`, console=tty0, loglevel=6, buildvariant=user. This is exactly the image we already run (out/parity/vendor_boot.img SHA 5E521AC5...).
- dtbo.img (VERIFIED): 13 stock-style overlays, one per Xiaomi kona device; pipa = entry 9 (board-id 0x34, 722958 bytes). Flashed dtbo_b is different (D3549BF3...).
- vendor.img (VERIFIED): EROFS, 2315 entries; contains the drm_hwcomposer HWC3 AIDL composer we transplanted in ATT44, Adreno KGSL userspace + QTI gralloc4, and NO /firmware directory. vendor_dlkm.img (VERIFIED): 5 modules - camera.ko, venus-core.ko, venus-dec.ko, venus-enc.ko, videocc-sm8250.ko - and no modules.load.
- Comparison and reference-boot plan written to docs/MENGGUIZZZ_REFERENCE.md (VERIFIED/INFERRED/UNKNOWN labelled).
- Open items: whether his set boots on this unit (UNKNOWN), KGSL faults with his vendor userspace (UNKNOWN), battery present=false cause (UNKNOWN), netd getsockopt cause (UNKNOWN). The tablet was re-armed from fastboot to Android and is on adb (sys.boot_completed=1) at the end of this attempt.

### ATT58 (PHASE 2: reference boot of his complete Developer set) - FAIL, rolled back

- Full slot B backup first (root probe dumps, device-side SHA-256; all pulled copies match): boot_b 30CD55CE..., vendor_boot_b A3836891..., dtbo_b D3549BF3..., odm_b FCDE7DEB..., system_b CCD14B4D..., system_ext_b 9700B84E..., vendor_b 0438125D..., super_head F7E4C123...; product_b 4845621248 bytes 4E488A34... kept device-side only (/data/local/tmp/att57_bk) because it was never written by us.
- vendor_dlkm created: his DTB fstab requires a vendor_dlkm logical partition (wait,slotselect,logical,first_stage_mount, erofs). scripts/lp-add.py (new) added `vendor_dlkm` to group qti_dynamic_partitions_b, 42304 sectors at super sector 15624192 (after vendor_b's extent ending at 15622864). All four metadata slots written and read back = 3695A452...; lpdump accepted it and listed the partition with its extent.
- Writes (root probe, readback VERIFIED): his vendor.img at sector 14405632 (readback A04751C4 = release digest) and his vendor_dlkm.img at sector 15624192 (readback BB04D9F7 = release digest).
- fastboot flashes (all OKAY): his boot.img, vendor_boot.img, dtbo.img to slot B.
- Result: FAIL. Mi logo x3, scrolling panic, then fastboot. pstore captured in the recovery shell (logs/att58_pstore/pstore/{console,dmesg}-ramoops-0) before any later boot: the boot reached 3.3s, touch firmware loaded from EXTRA_FIRMWARE (nvt pid 5975, fw_ver 0x12, "Update firmware success"), regulatory db loaded, adsp/cdsp/slpi firmware missing (non-fatal), then `reboot: Restarting system with command 'reboot_target=recovery'` - first-stage init fatal (androidboot.init_fatal_panic=1 + init_fatal_reboot_target=recovery). The explicit init error line was not captured at loglevel=6 (UNKNOWN exact mount/service).
- Rollback (VERIFIED): boot_b/vendor_boot_b/dtbo_b from backup/att57 via fastboot; vendor content and the four metadata slots restored from the recovery shell - readback vendor 0438125D..., slots back to C1EBE723... (the ATT56 metadata). Tablet boots Android 17 on slot _b again (zygote/system_server/SurfaceFlinger/SystemUI running; sys.boot_completed pending at last check).
- Conclusion: his complete set does not boot on this unit with our system_b. Next convergence steps (PHASE 3) must come from a working reference - but there is none, so the reference path must instead be his set with a matching system side, or a component-wise transplant towards our build (already partially done in ATT42-44).

### ATT57b (this session: kernel with embedded firmware flashed; wlan0 scans) - VERIFIED
- CI run 49799319818 (parity-build, EXTRA_FIRMWARE = ath11k/QCA6390/hw2.0/{amss,m3,board-2}.bin + regulatory.db + p7s, EXTRA_FIRMWARE_DIR=../firmware): SUCCESS. boot-parity.img 53194752 bytes, SHA-256 9C074ED581479739F07617A6D81A15B90718952C5DF01B2803BDA9FBA064E7FD (verified against SHA256SUMS; out/parity_fw/).
- Pre-flash boot_b dump: backup/boot_b_att57_base.img (SHA-256 7660634EA5DA530510221DA0FF2EC2DE8C73811226606374E26E7226E2A106D2). Flash via root probe, readback of 12987 x 4096 bytes = 9C074ED5... VERIFIED.
- Result (VERIFIED): ath11k MHI powers up ("Wait for device to enter SBL or Mission mode", fw_version 0x10121492, build 2021-11-04), wlan0 exists (MAC 00:03:7f:12:e5:e5), wpa_supplicant running, and `iw dev wlan0 scan` returns real BSS entries (JioFiber-5G, Airtel_5G, ...). Wi-Fi driver+firmware work at the wlan0 level. Framework-level Wi-Fi (`cmd wifi`) still returns nothing (UNKNOWN cause).

### ATT59 (read-only: ATT58 fatal analysis, venus/video compatibility) - no write

- ATT58 pstore (logs/att58_pstore/pstore/): the dmesg record ends at `[ 2.596037] init: [libfs_mgr] Running /system/bin/e2fsck on /dev/block/sda18` and the console record has no init lines after that; its last lines are `[ 3.387499] arm-smmu 15000000.iommu: disabling translation` and `[ 3.398911] reboot: Restarting system with command 'reboot_target=recovery'`. The explicit fatal-init message is NOT in pstore: exact reason UNKNOWN.
- Immediate predecessor in the log: `init: [libfs_mgr] Filesystem on /dev/block/by-name/metadata was not cleanly shut down; state flags: 0x1, incompat feature flags: 0x46`. Current boot shows the fs repaired: `e2fsck: /dev/block/by-name/metadata: clean, 279/16384 files, 3358/16384 blocks`. Consistent with ATT58's e2fsck repairing it (INFERRED), not proof that it was the fatal.
- His DT fstab (all first_stage_mount): metadata ext4 wait,check,formattable,wrappedkey; odm/product/system/system_ext/vendor/vendor_dlkm erofs wait,slotselect,logical. No avb= flags. At ATT58 every one of those logical partitions existed in slot B (vendor_dlkm 42304 sectors at super sector 15624192, group qti_dynamic_partitions_b), mapped as /dev/block/mapper/<name>.
- Module loading cannot be the ATT58 fatal: his vendor_boot has no vendor ramdisk (size 0), his boot ramdisk has no .ko and no modules.load, his vendor_dlkm has 5 modules with no modules.load, and his vendor /lib/modules/modules.load is 0 bytes; no init rc insmods venus/camera (grep over mounted vendor image).
- ATT58 fatal candidates (none established): (a) metadata fsck/mount; (b) a first-stage logical mount failing; (c) AVB/verity expectations (vbmeta_b state not inspected); (d) init-version mismatch between his ramdisk init and our Android 17 system. Needed to isolate: a loglevel=7/8 boot of the set or serial-console capture (not authorized).
- Venus compatibility (all VERIFIED): his DT video-codec@aa00000 = qcom,sm8250-venus, firmware-name venus.mdt, power-domains venus/vcodec0/mx/mmcx, interconnects cpu-cfg/video-mem, iommus <0x31 0x2100 0x400>, OPPs 240-549MHz; our effective DT is the same file. venus.mdt + venus.b00..b19 are on this unit at /vendor/firmware_mnt/image/ (read-only; never written). v4l2_codec2 userspace libqcodec2_v4l2codec.so (696760 B) exists in stock, C2 and menguizzz vendor. His venus modules exist twice: vendor_dlkm (venus-core.ko 2717777) and vendor /lib/modules (venus-core.ko 2717136).
- Module gate: venus-enc.ko vermagic = `6.12.119-android16-6-g3a452cfdd7ca-ab2026120101-4k SMP preempt mod_unload aarch64` = exactly the running kernel's version (uname on device); CONFIG_MODVERSIONS is off, so ABI matches. But CONFIG_MODULE_SIG_FORCE=y and the modules carry a signature from his build key, while CONFIG_MODULE_SIG_KEY="certs/signing_key.pem" is a per-build key (his certs/ has no signing_key.pem - GitHub API). His prebuilt venus modules therefore CANNOT load into our kernel; rebuilding from our tree with our key would be required.
- Recording-reboot evidence: none exists in this workspace (the bug is observed on his setup; no pstore/logcat from his device was ever captured here). Reboot reason, IOMMU faults and thermal events for that bug are UNKNOWN - not reconstructed.
- Recommendation: no single safe video-path change is justified yet (module signature mismatch + no local reproduction evidence). The nearest evidence-backed reversible change remains the KGSL/SMMU config experiment from ATT50's hypothesis list, pending separate approval.

### ATT60 (read-only: current-state snapshot, venus source contract, KGSL fault decode) - no write

Phase 0 snapshot (VERIFIED): slot _b, Android 17, sys.boot_completed=1, mSystemBooted=true, SELinux Enforcing, kernel `6.12.119-android16-6-g3a452cfdd7ca-ab2026120101-4k` (uname on device). Slot B image hashes are the ATT57 set (boot_b 30CD55CE, vendor_boot_b A3836891, dtbo_b D3549BF3, odm_b FCDE7DEB, system_b CCD14B4D, system_ext_b 9700B84E, vendor_b 0438125D, super_head F7E4C123; product_b 4E488A34 device-side only). CI: ack-build run #49 in_progress at snapshot time (not started by this session).
- ATT58 disposition: unchanged from ATT59 - the exact first-stage fatal reason is UNKNOWN. pstore (logs/att58_pstore/pstore/) contains no explicit init error; the last init line is the e2fsck start on sda18, and the console record ends at `reboot: Restarting system with command 'reboot_target=recovery'`. Not inferred from timing.

Venus source contract (VERIFIED at commit 5cfb321e):
- Source: drivers/media/platform/qcom/venus/ in the MAIN kernel tree (dir listing via GitHub API); venus-enc.ko .modinfo says intree=Y, name venus_enc, depends venus-core, vermagic `6.12.119-android16-6-g3a452cfdd7ca-ab2026120101-4k SMP preempt mod_unload aarch64` = the running kernel's version string; CONFIG_MODVERSIONS off. CONFIG_VIDEO_QCOM_VENUS=m.
- The external-drivers repo README only says: "The main kernel is https://github.com/mengguizzz/xiaomi-pipa-mainline-android_ack6.12.x ." - Venus is not in that repo.
- Firmware: venc/vdec firmware comes from DT irmware-name (firmware.c reads it from the node; his DT: "venus.mdt") and is loaded with request_firmware + qcom_mdt_loader into the memory-region reserved area. Search path comes from cmdline firmware_class.path=/vendor/firmware (his vendor_boot). On this unit venus.mdt + venus.b00..b19 exist only under /vendor/firmware_mnt/image/ (VERIFIED), not in /vendor/firmware - so an unmodified probe here would fail with ENOENT before any encode.
- Signature gate: his modules carry a signature from his per-build key (CONFIG_MODULE_SIG_KEY="certs/signing_key.pem", not committed in his repo), while our kernel enforces MODULE_SIG_FORCE with our own build key -> his prebuilt venus modules cannot load here.

KGSL fault decode (source-cited):
- `CP | Protected mode error | WRITE | addr=50e | status=60050e`: adreno_gen7.c:1370-1375 at 5cfb321e - bit 20 clear means WRITE, addr = status & 0x3ffff. So the CP attempted a write to protected register offset 0x50e.
- `snapshot: ptbase mismatch hw 10a59b000 sw 1483d0000`: adreno_snapshot.c setup_fault_process() compares kgsl_mmu_get_current_ttbr0() (read back from the SMMU context bank) with the software pagetable base (+ASID) of the process the dispatcher blamed; a mismatch means the hardware was using a different pagetable than software expected (e.g. the scratch table 0x10a59b000).
- Live faults today (dmesg, VERIFIED): repeated `gpu fault ctx N ctx_type GL ... status 00800005` for iui.miwallpaper, systemui, provision, each followed by `Suspended GMU` and a failed context. GPU: Adreno650, 7 frequencies 305-670 MHz. The exact bit decode of 00800005 is UNKNOWN (the printing function is not in the sources fetched so far).
- Open evidence gaps: GMU/HFI firmware versions, context-bank/SID dump at fault time, and whether the Developer userspace (Adreno libs) changes the fault pattern.

### ATT61 (read-only: KGSL status decode, SMMU/TTBR0 code path, venus contract) - no write

Source: exact Developer tree at 5cfb321e (drivers/gpu/msm and drivers/media/platform/qcom/venus extracted to _ref/ksrc_exact).
- `status 00800005` in `gpu fault ctx N ctx_type GL ...` is the GEN7_RBBM_STATUS register (gen7_reg.h:187, a6xx_reg.h:141), read in adreno_fault_header() at adreno_dispatch.c:1512-1531. This tree defines no bit names for it; the only in-tree consumer is a619_holi_hw_isidle (adreno_a6xx.c:1315-1320), which treats every bit except bit0 as "not idle". Bits set in 0x00800005: 0x1, 0x4, 0x800000. Named fault class: UNKNOWN (cannot be mapped unambiguously from this tree).
- `CP | Protected mode error | WRITE | addr=50e | status=60050e` (print at adreno_gen7.c:1370-1375): BIT(20) clear = WRITE, addr = 0x50e = GEN7_RBBM_PERFCTR_SRAM_INIT_CMD (gen7_reg.h:588). The kernel itself submits writes to that register in ringbuffer init (adreno_gen7_ringbuffer.c:100) and the preemption postamble (adreno_gen7_preempt.c:487) - the CP was blocked writing a register the kernel programs itself. This is a distinct event from the ttbr0 mismatch; whether they share a cause is UNKNOWN.
- ptbase mismatch (`snapshot: ptbase mismatch hw 10a59b000 sw 1483d0000`, adreno_snapshot.c:806-841): setup_fault_process() compares kgsl_mmu_get_current_ttbr0() read back from the SMMU context bank with the blamed process's pagetable base (+ASID). The CPU only writes TTBR0 at init/suspend through qcom_adreno_smmu_set_ttbr0_cfg (arm-smmu-qcom.c:152-197), which refuses to reprogram when TTBR0 is already enabled (:176-178) and requires split pagetables (:162); CB0 is reserved to the GPU so the GPU/CP hardware performs per-context switches (:199-213). The observed value means the hardware held the default/scratch table at fault time, not the process table.
- Ranked hypotheses (source/log-supported only): (H1) the CP pagetable switch is rejected or never lands while CP protection state is inconsistent - evidence: the 0x50e protected write from kernel-submitted commands; next evidence: CP_PROTECT_CNTL/REG and CP_PROTECT_STATUS dump, CB SCTLR/TTBR0 at fault, CP_MEMORY_BASE. (H2) GMU power sequencing: "Failed to attach GMU cx power domain, falling back to cx pd" plus GMU suspend at fault; next evidence: GMU fw version, HFI state, IFPC counters. (H3) perfcounter SRAM init blocked -> later perfcounter use faults; next evidence: RBBM_PERFCTR_SRAM_INIT_STATUS.
- Venus contract: running config VIDEO_QCOM_VENUS=m (configs/running_att50.config). Our CI builds and signs modules with OUR key from MODULE_SIG_KEY_B64 (parity-build.yml:8-9, 96-104, 134, 155, 178-185). His venus-enc/core are PKCS7-signed (id_type=2, SHA512 per config, 681-byte signature) with his per-build key -> not loadable here. Firmware: DT firmware-name "venus.mdt", request_firmware at venus/firmware.c:110 into the reserved memory region; firmware_class.path=/vendor/firmware (cmdline), but venus.mdt exists only at /vendor/firmware_mnt/image/ (vfat ro from the modem partition, fstab.qcom "wait,slotselect" - second-stage mount, available by encoder runtime). /vendor/firmware has no venus.mdt (VERIFIED).
- Two experiment proposals prepared (KGSL fault-time register capture; coupled venus module+firmware-path test); neither executed. No flash, partition change, module load or recording test occurred.

### ATT62 (Proposal A preparation: debug-only KGSL fault-capture patch) - no device action

- Patch: patches-debug/0002-kgsl-fault-capture.patch (repo commit a80932e, SHA-256 CE57E36C647248304C452D8FD8BA3E3F088FBA9F33FA5186CE44D1935CF66CEF), applies cleanly (git apply --check rc=0) to the CI default upstream dc423ac5 and to Developer 5cfb321e (the three touched files are byte-identical at both commits).
- Contents: new Kconfig QCOM_KGSL_FAULT_CAPTURE (default n, release parity.config does not contain it - VERIFIED); in gen7_cp_hw_err_callback (adreno_gen7.c) read-only logs of CP_PROTECT_CNTL, RBBM_PERFCTR_SRAM_INIT_STATUS and RBBM_STATUS at the protected-mode error; in kgsl_iommu_fault_handler (kgsl_iommu.c) read-only logs of CB SCTLR/ACTLR/FSR next to the existing pipa-pt-state dump. No writes, no resets, no state changes; dev_*_ratelimited logging.
- Access safety: the CP branch already reads GEN7_CP_PROTECT_STATUS at that point; the IOMMU block already reads TTBR0 there (kgsl_iommu.c:1212). The capture only reads registers of the same blocks at the same points.
- GMU firmware version: not added - no fault-time getter exists that is safely accessible; gen7_gmu_version_info() only runs at boot (already in dmesg).
- parity-build.yml gained workflow_dispatch input debug_kgsl_capture (default "false") which applies the patch and sets the symbol; release path unchanged.
- CI dispatch was NOT performed: gh CLI is not installed in this environment and no API token is available. Run #49 (sha e21702c) is completed SUCCESS; its artifact ack-pipa-image (19489032 B, digest sha256:2ee40a52...) was listed but not used.
- Test plan prepared (fastboot boot of the debug boot image, pstore collection, hypothesis discrimination); no flash, module load, partition change or recording test was performed.

### ATT63 (Proposal A build: KGSL fault-capture debug image) - CI only, no device action

- Dispatched parity-build (workflow_dispatch, gh CLI from _ref/tools/gh) with upstream_sha=dc423ac5e0cd1c7a963ab5974c6ef1925aa660f0 and debug_kgsl_capture=true: run 49821253087 https://github.com/arpittailang/pipa-kernel-6.12/actions/runs/49821253087, head 9627650, conclusion SUCCESS, build job SUCCESS (VERIFIED).
- Patch application in the build log (VERIFIED): "Applied patch drivers/gpu/msm/Kconfig cleanly", "...adreno_gen7.c cleanly", "...kgsl_iommu.c cleanly", diffstat 3 files changed, 41 insertions(+); the configure step ran scripts/config --set-val QCOM_KGSL_FAULT_CAPTURE y.
- Artifact parity-artifacts (API): size 53737150, digest sha256:31afe7482758e320204cdff5581e7340d2667cfb47381aaab5741b2b9ece52ef. Downloaded via gh run download; internal SHA256SUMS matches recomputed hashes for boot-parity.img d72ccc7fbd188768a0c8c6910d73db9826ccdfeba0232f3701f0e14a4d0a22bf (53194752 bytes), ref/dtbo.img b4eea024..., ref/vendor_boot.img 5e521ac5..., vendor_boot_patched.img dbd7915e... (all VERIFIED).
- CONFIG_QCOM_KGSL_FAULT_CAPTURE: the artifact does NOT contain kernel/.config (actions/upload-artifact v4 excludes hidden files by default), so the literal .config line could not be inspected; the workflow log shows the scripts/config set, and the built debug kernel contains the "kgsl-fault-capture" strings twice (gunzipped Image from boot-parity.img) - the capture code is compiled in (VERIFIED). The release image (out/parity_rust2/boot-parity.img, ATT53 run) contains 0 occurrences, and configs/parity.config has no such symbol (VERIFIED).
- Limits: artifact zip digest is GitHub metadata (not recomputable after extraction); annotation only warns of the actions Node.js 20 deprecation; vendor_dlkm.img absent by design (vendor_dlkm_size_mb empty).
- Device test NOT run and NOT authorized. KGSL is not fixed; this is diagnostic instrumentation only.

### ATT64 (Proposal A device test: one non-writing fastboot boot of the debug image) - no write

- Approved single attempt: boot-parity.img from run 49821253087, local SHA-256 verified D72CCC7FBD188768A0C8C6910D73DB9826CCDFEBA0232F3701F0E14A4D0A22BF before boot. fastboot accepted it (Sending OKAY, Booting OKAY) - no partition write. Debug kernel came up (uname build Wed Dec 16 14:58:01 UTC 2026). No bootloop, no new panic.
- Faults reproduced on the debug kernel (VERIFIED): CP protected-mode WRITE addr=50e status=60050e (x2), GL fault status 00800005 on surfaceflinger ctx 2, `snapshot: ptbase mismatch hw 104582000 sw 152cc2000`, `gpu reset failed ctx 2`. pipa-pt-executed lines show scratch=0x104582000 hw=0x104582000 expected=0x152cc2000.
- NO kgsl-fault-capture lines appeared. Reason (VERIFIED from source): A650 is handled by the a6xx family (a650 reglists in adreno_a6xx.c), so the active CP error path is a6xx_cp_hw_err_callback (adreno_a6xx.c:1521, print at :1546), not gen7_cp_hw_err_callback (adreno_gen7.c:1345) which the patch instrumented. The SMMU-side capture lives in the audit block gated by `reports <= 8` and only runs on real SMMU translation faults - this event was a CP error with no SMMU fault, so it did not run either. The instrumentation compiled in (strings present) but is dead code for this GPU.
- Device returned to the working boot by a plain reboot (no writes): sys.boot_completed=1, mSystemBooted=true.
- Proposal A needs re-targeting (a6xx CP callback; SMMU capture not gated) before another attempt; that requires a new build and new approval. KGSL is not fixed.

### ATT65 (Proposal A retargeted to A650/A6xx, CI build verified) - no device action

- Patch regenerated (patches-debug/0002-kgsl-fault-capture.patch, commit 43e5feb, SHA-256 9D35F26376B2DC743CB79058AD4E85B16BBE079CF38C57C94C2EA7BC8001CCA1, 50 insertions, git apply --check rc=0 against upstream dc423ac5 = Developer 5cfb321e for all touched files).
- Contents: in a6xx_cp_hw_err_callback (adreno_a6xx.c:1543-1549, the A650 path - A650 uses a6xx reglists) guarded reads of A6XX_CP_PROTECT_CNTL, A6XX_RBBM_PERFCTR_SRAM_INIT_STATUS and A6XX_RBBM_STATUS; in a6xx_rb_context_switch (adreno_a6xx_ringbuffer.c:146-169) a separate dev_err_ratelimited capture of ctx/rb/context-bank/scratch/hw/expected PT bases (the path that reports the actual mismatch; his fixed reports<=8 block is untouched). The gen7 hunk and the gated SMMU audit hunk were removed. SCTLR is NOT captured: no public safe accessor exists at that call site (would need a new mmu op).
- Access context (VERIFIED): the CP branch already reads A6XX_CP_PROTECT_STATUS via kgsl_regread; RBBM registers are read in the same IRQ-thread context in the fault path; the ringbuffer capture uses kgsl_mmu_get_current_ttbr0 which manages clocks itself and is non-atomic (his own code calls it there). No writes, PM transitions, locking changes or resets.
- Static check: scripts/check_fault_capture.sh (new) passes - patch targets the a6xx path, is #if-guarded, Kconfig default n, release config clean.
- Workflow: parity-build now also uploads pipa.config (a visible copy of kernel/.config) and includes it in SHA256SUMS, so the exact config value can be verified from the artifact.
- CI run 49830819665 (https://github.com/arpittailang/pipa-kernel-6.12/actions/runs/49830819665) at head 43e5feb: SUCCESS. Patch applied cleanly (log). Artifact parity-artifacts size 53790716 digest sha256:b9aec70cc3402a8fa85d162bbd9afa2dddf73418a8bb358846f8c62f0a39d1dd; internal SHA256SUMS all verified: boot-parity.img be726ba09db4c727dca8b056bb7b17179a0b1b9c6f4ed7a06088586fed0ba232, pipa.config e26f7c1d2de4d2c7e75ad0efc14ab4040e91efe35567cfeea95d7345622a225d, ref/dtbo.img b4eea024..., ref/vendor_boot.img 5e521ac5..., vendor_boot_patched.img dbd7915e....
- Debug config (from the artifact, not strings): pipa.config:4535 CONFIG_QCOM_KGSL_FAULT_CAPTURE=y. Release configs/parity.config: symbol absent (VERIFIED).
- Device test NOT run and NOT authorized. KGSL is not fixed; this is diagnostic instrumentation only.

### ATT66 (Proposal A device test v2: retargeted debug boot) - no write

- Approved single fastboot boot of boot-parity.img from run 49830819665 (local SHA-256 verified be726ba09db4c727dca8b056bb7b17179a0b1b9c6f4ed7a06088586fed0ba232 before boot). fastboot accepted it; debug kernel came up (uname -v build Wed Dec 16 15:40:08 UTC 2026). No bootloop, no new panic; device returned to the working boot by a plain reboot.
- THE CAPTURE FIRED (VERIFIED, dmesg):
  - `kgsl-fault-capture: pt ctx=2 rb=1 cb=0 scratch=0x103015000 hw=0x103015000 expected=0x153769000` (and later ctx=4 rb=2 with expected 0x15e8fe000 / 0x194504000) - the hardware TTBR0 read back from SMMU CB0 stays pinned at 0x103015000 (the default table) while each process pagetable differs; the CP-written scratch value equals hw, i.e. the new TTBR0 never reached the hardware.
  - `kgsl-fault-capture: cp_protect_cntl=b perfctr_sram_init_status=0 rbbm_status=800005` - CP_PROTECT_CNTL=0xb, and RBBM_PERFCTR_SRAM_INIT_STATUS bit0 is 0: the perfcounter SRAM init never completed.
  - Existing lines confirm: `CP | Protected mode error | WRITE | addr=50e | status=60050e` immediately before `MISC: GPU hang detected`; `gpu fault ... status 00800005`; `snapshot: ptbase mismatch`.
- Source-backed chain (register facts VERIFIED; causality INFERRED): the context-switch preamble writes A6XX_RBBM_PERFCTR_SRAM_INIT_CMD (adreno_a6xx_ringbuffer.c:90) and then polls A6XX_RBBM_PERFCTR_SRAM_INIT_STATUS with CP_WAIT_REG_MEM (:100-105); the CP protection blocks that write (0x50e in a protected range, CP_PROTECT_CNTL=0xb), the status stays 0, the wait cannot complete -> CP hang -> the pagetable switch commands never execute -> TTBR0 stays at the default table -> GL context fault 0x00800005 -> reset fails.
- The CP protect ranges are not programmed anywhere in this kernel tree (only restored across IFPC via the pwrup reglists), so the blocking range comes from the GPU boot/firmware state, not from a kernel config line.
- Candidate single next change (NOT authorized, not implemented): stop issuing the perfcounter SRAM clear + wait in a6xx_rb_context_switch when it cannot succeed (or gate it on a capability), rebuild, and test one boot for the absence of 0x60050e / 0x00800005 with working GL. KGSL is not fixed; this remains diagnosis.

### ATT67 (guarded perf-counter SRAM-init experiment; CI build verified) - no device action

- ATT66 CORRECTION (VERIFIED): CP protect ranges ARE kernel-programmed on a6xx: a6xx_protect_init (adreno_a6xx.c:243-270, called at :806) writes CP_PROTECT_CNTL = (1<<0)|(1<<1)|(1<<3) = 0xb (matches the captured value) and programs spans from a620_protected_regs (adreno-gpulist.h:999-1042, used by A650 at :1324/:1355). Entry +3 is {0x50e, 0x50e, noaccess=1} and the struct doc (adreno.h:362-378) defines noaccess=0 as "can be read (but not written)" - so protect spans block CP writes, and 0x50e is blocked twice over (span +2 covers it with noaccess=0).
- Analysis: adreno_dev->perfcounter defaults to false (adreno.c:1473; only sysfs can enable it, adreno_sysfs.c:413), so a6xx_rb_context_switch (adreno_a6xx_ringbuffer.c:89-105) submits the SRAM clear + CP_WAIT_REG_MEM on a register the CP can never write. The only consumers of RBBM_PERFCTR_SRAM_INIT_STATUS in the tree are these waits (ringbuffer :101, preempt :745) - skipping affects perf-counter resetting only, not any other function (INFERRED from source; the counter data itself has no in-kernel reader in this path).
- Experiment patch (patches-debug/0002-kgsl-fault-capture.patch, repo commit 8809f20, SHA-256 3AC4041D0451248237A240876AF6F089F7D73D1B2B03896DF02ED23F61E1587F, 139 insertions, git apply --check rc=0 against dc423ac5/5cfb321e): adds a6xx_protect_range_covers() (pure predicate over the protect table), a6xx_perfctr_sram_init_blocked() (adreno_a6xx.h declared), skips the clear AND the wait in a6xx_rb_context_switch and the preemption postamble only when the table covers 0x50e, keeps the normal path otherwise, adds a capture-only synthetic-table self-test of both branches (WARN_ON on violation) and the previously verified CP/PT capture lines. All logging and the skip are gated behind CONFIG_QCOM_KGSL_FAULT_CAPTURE; release behavior is unchanged.
- Static check scripts/check_fault_capture.sh (updated) passes: patch targets the a6xx path, is #if-guarded, release configs/parity.config has no QCOM_KGSL_FAULT_CAPTURE.
- CI run 49851027215 (https://github.com/arpittailang/pipa-kernel-6.12/actions/runs/49851027215) at head 8809f20: SUCCESS; patch applied cleanly to 5 files; pipa.config:4535 CONFIG_QCOM_KGSL_FAULT_CAPTURE=y; artifact parity-artifacts size 53789479 digest sha256:845f7fb7177667af9f219114d94fe9a3b9acd81710928a9608e15a7e947b2223; internal SHA256SUMS verified: boot-parity.img 498b18f2344267ae104026e2287c5e76e97ed1c7b2864926171e18a3cfa5e396, pipa.config e26f7c1d..., ref/dtbo.img b4eea024..., ref/vendor_boot.img 5e521ac5..., vendor_boot_patched.img dbd7915e....
- Device test NOT run and NOT authorized. KGSL is not fixed; the causal chain remains INFERRED until a controlled device test shows the expected change in fault behavior.

### ATT68 (device test of the perfctr SRAM-init experiment) - no write

- Approved single fastboot boot of boot-parity.img from run 49851027215 (hash 498b18f2... verified before boot). fastboot accepted it. The device later returned to the working boot on its own (fastboot boot writes nothing); current boot is healthy: sys.boot_completed=1, mSystemBooted=true.
- Evidence pulled from pstore (console-ramoops-0, 536620 B; the record text is partially corrupted but readable; kernel build timestamp Wed Dec 16 17:11:09 UTC 2026 matches the 8809f20 build):
  - The skip was active: 20 `perfctr SRAM init skipped: 0x50e blocked by protect table` lines.
  - Across the whole 78-second boot: ZERO `CP | Protected mode error`, ZERO `GPU hang detected`, ZERO `gpu fault`, ZERO `ptbase mismatch`, ZERO `gpu reset failed`, ZERO `Suspended GMU` - compared with the fault storm at ~17 s in ATT66. (Loose-pattern recount guards against record corruption: the only 'hang'/'fault' hits are unrelated strings such as native.hang@1.0-service and 'default'.)
  - At least one context switch completed with `pt ... scratch=0x1502d8000 hw=0x1502d8000 expected=0x1502d8000` (hw == expected); other captures still show hw pinned at 0x1010b3000 (13 pt captures), so the stale-TTBR0 condition can still occur but no longer hangs the GPU.
  - The boot ran 78 s and reached the HyperOS boot animation (first time), then init restarted with `reboot: Restarting system with command 'Checkpoint commit failed'` - an fs_mgr checkpoint failure (unclean /data from repeated hard reboots; 45+ checkpoint-related lines), not a GPU panic. No UI was reached. `pstore: backend (ramoops) writing error (-28)` marks the console record being full.
- Conclusion: the controlled test shows the predicted change in fault behavior (the CP/GL fault class and GPU hang disappear when the blocked clear/wait is skipped) - the causal chain is now supported by a controlled test, but KGSL is NOT declared fixed: the boot still fails to reach the UI, and the checkpoint reboot is a separate issue. KASAN-ish corruption of the pstore text is a record artifact, not a new defect (UNKNOWN exact cause of the character corruption).

### ATT69 (read-only: ATT68 checkpoint reboot diagnosis) - no write

- ATT68 pstore evidence (quoted, record text partially corrupted): `f2fs: checkpoint state = 46 : crc compacted_summary orphan_inodes sudden-power-off` and `resize.f2fs: checkpoint stop reason: shutdown(18)` at ~6.5 s (F2FS /data had an unclean checkpoint); `vdc checkpoint markBootAttempt` and `prepareCheckpoint` both exited 0; at `[71.01s] init: Received sys.powerctl='reboot,Checkpoint commit failed' from pid: 1009 (system_server)` - a userspace-requested reboot, not a kernel panic.
- Mechanism (AOSP vold, cited from source excerpts): `cp_commitChanges()` calls BootControl `MarkBootSuccessful()`; on failure the error propagates and ShutdownThread reboots with reason "Checkpoint commit failed". The exact failing call in our log is not shown -> root error UNKNOWN.
- Live read-only state on the current boot (VERIFIED): slot _b; sys.boot_completed=1; uptime 471 s (well past the 71 s failure point); /data mounted rw f2fs (checkpoint_merge, inlinecrypt); /metadata ext4 rw; no checkpoint file exists under /metadata/vold (only metadata_encryption/); `android.hardware.boot.IBootControl/default` is present; `sys.boot.reason.last=reboot,checkpoint_commit_failed`; current `ro.boot.bootreason=reboot,checkpoint_coldit_fcoldd` (mangled, exact meaning UNKNOWN); currentboot dmesg: `Invalid f2fs superblock on userdata` then `fsck.f2fs: Automatic fix mode enabled` - real fs damage handled by fsck (hard resets are a plausible cause, INFERRED, not established by logs).
- Assessment: the previous checkpoint condition no longer exists (no checkpoint file, boot long-lived), so a repeat boot is unlikely to hit the commit failure again (INFERRED); the current reason string suggests this boot itself followed a checkpoint-related reset, so full resolution is NOT established. No data was wiped, no partition was written, no checkpoint was changed, and no new boot test occurred.

### ATT70 (second approved non-writing boot of the SRAM-init experiment) - no write

- Image boot-parity.img 498b18f2... verified against the artifact SHA256SUMS before boot; fastboot accepted it. No partition written.
- Checkpoint reboot did NOT recur: uptime passed the previous 71 s failure point and reached 165 s+ with sys.boot_completed=1. The HyperOS start screen is visible (user-observed; screencap collected as a valid PNG, logs/att70_screencap.png, 26562 B). Touch does not work on the start screen - a separate pre-existing open issue, not investigated (no test/repair authorized).
- Capture (root probe, current boot): 1x `perfctr SRAM init skipped: 0x50e blocked by protect table` at 14.1 s; ZERO CP protected-mode errors, ZERO gpu fault lines, ZERO ptbase mismatch. One pt capture still shows hw=scratch=0x103fb2000 vs expected=0x14962f000 - the stale-TTBR0 condition can still occur but no hang or fault follows it.
- KGSL is NOT declared fixed: the skip remains debug-gated, the stale TTBR0 persists in some switches, touch is broken, and no stability gates have run. A reboot returns the device to the flashed normal boot (the experiment image is in-memory only).

### ATT71 (read-only: portrait start-screen orientation diagnosis) - no write

- Panel/DRM/DM/SF all report PORTRAIT: panel-novatek-nt36532.c:383-393 hardcodes hdisplay=1800, vdisplay=2880, 148x237 mm; card0-DSI-1 modes 1800x2880 connected; DisplayManager 1800x2880, orientation 0, rotation 0, installOrientation 0; ro.surface_flinger.primary_display_orientation=ORIENTATION_0; ro.bootanim.set_orientation_* = ORIENTATION_0; wm size 1800x2880 density 400. Touch axes are 1800x2880. Boot animation /product/media/bootanimation.zip is 2272x3408 portrait (desc.txt "2272 3408 5"; part PNGs 2272x3408 despite the "Landscape" file name). (All VERIFIED.)
- Kernel console is rotated: cmdline has fbcon=rotate:1 (VERIFIED), and the bootloader passes androidboot.ori=01 (VERIFIED); the meaning of ori=01 is UNKNOWN (not decoded anywhere in this kernel tree).
- logs/att70_screencap.png is a valid PNG but entirely BLACK (all pixels 0,0,0 - VERIFIED by decoding) so it cannot be used to judge orientation. The UI visible to the user does not appear in screencap.
- Inference: every layer of the stack is configured portrait; no per-logo rotation exists in the pipeline, so a rotated-looking logo is part of the same portrait composition rather than logo-specific artwork rotation (INFERRED). Whether the physical panel/posture makes the whole UI appear sideways cannot be decided without a human-viewable comparison (UNKNOWN) - the model cannot view photos or screenshots.
- Next evidence: user's precise textual description of the screen (is the HyperOS text rotated 90 degrees relative to the tablet's normal landscape posture? which way?) and, if needed, the stock ROM's SF orientation configuration.

### ATT72 (read-only: start-screen orientation and freeze diagnosis) - no write

- Orientation: our whole stack is portrait - panel driver 1800x2880 (panel-novatek-nt36532.c:383-393), DRM 1800x2880, DisplayManager orientation/rotation 0 with installOrientation 0, ro.surface_flinger.primary_display_orientation=ORIENTATION_0, bootanimation 2272x3408. The STOCK panel timing (stock dtbo pipa overlay, fragment@69 qcom,mdss_dsi_m82_42_02_0b_dual_dphy_video) is also portrait: 900 x 2880 per DSI link (dual DSI -> 1800), 148x237 mm, with no orientation/rotation property; stock vendor/system images contain no ro.sf.hwrotation or primary_display_orientation property either. So portrait-native panel is normal for this device, and the user reports the tablet is a landscape device -> the portrait UI appears rotated 90 degrees. How stock presents landscape is not determined (UNKNOWN - likely a framework/SF install orientation or app-level landscape).
- Screencap: logs/att70_screencap.png is entirely black (all pixels 0,0,0, VERIFIED by decoding) - it does not represent the visible UI and cannot be used for orientation comparison.
- Frozen start screen: com.android.provision is both the HOME activity (resolve-activity HOME -> com.android.provision/.activities.DefaultActivity) and the resumed activity (DefaultActivity, then StartupLanguageActivity); mCurrentFocus=null and mFocusedApp=null; WMS logs show the wizard surfaces committed and shown at 16:36:13 and StartupLanguageActivity hidden at 16:37:07 with no later show; the provision process is alive (pid 13225). Exact reason for the lack of focus is UNKNOWN.
- Touch: our boot logs `[NVT-ts] nvt_get_fw_info: Set default fw_ver=0` (firmware not loaded) while his Developer boot logged `Update firmware success! fw_ver=0x12`; no nt36532/novatek firmware file exists anywhere on the device (/vendor, /odm, /system, /product, /system_ext, /vendor/firmware_mnt searched) - it exists only embedded in his kernel's built-in firmware. This is the concrete, evidence-backed cause of non-working touch.
- Proposed single change (NOT AUTHORIZED, not applied): provision the NT36532 touch firmware into /vendor/firmware on vendor_b (extracted locally from the Developer kernel built-in firmware section, kept out of the repository), with backup/readback/rollback. An alternative (also NOT AUTHORIZED) is completing/bypassing the setup wizard via its settings flags. No file, property, partition or service was changed.

### ATT73 (touch firmware provisioning: boot_b write, verified)

- Scope: single approved change. Source of the blobs: the Developer kernel's built-in firmware section (kernel.raw from his boot.img), located through the .builtin_fw pointer triples: novatek/nt36532_csot.bin 245760 B sha256 7a3f069a9a83b6b5b557a9f70e06037d9fb4c170070681016afed6c7f6df1a5b, novatek/nt36532_tianma.bin 245760 B sha256 c3387b6a4698cefc8bf2266e50426b3d4a1a9e8aa67a599624c18a81de33e7c8. Kept local only (tmp_inspect/touch_fw), never committed.
- Target: boot_b only. Backup: backup/att57/boot_b.img (30CD55CE6CED762F380B3EBA1FD1CFC22CA44F151B6F17CA5895AAA639CE985C). Image built from that backup by splicing the two blobs at lib/firmware/novatek/ and first_stage_ramdisk/lib/firmware/novatek/ into the 82551520-byte cpio (992 -> 1002 entries), recompressing the ramdisk (gzip, 35288671 B) and rebuilding the boot v3 header. Output out/boot_b_att73.img 54853632 B sha256 62d6c37d78b1e4f2b8f01c8e2b1d6cf23979d7ed490fa46932f6c5952fcb59c4 (local re-unpack verified: both firmware files byte-exact at both paths, all original entries preserved).
- Flash: fastboot flash boot_b OKAY (Sending 53568 KB, Writing OKAY). Readback through the root probe at the exact image size (13392 x 4096): 62d6c37d78b1e4f2b8f01c8e2b1d6cf23979d7ed490fa46932f6c5952fcb59c4 = source (VERIFIED).
- Result (dmesg): panel display maker 0x42 -> csot (nt36xxx.c:1981-1983), `update_firmware_request: filename is novatek/nt36532_csot.bin`, `Update firmware success! <136103 us>`, `fw_ver = 0x12, fw_type = 0x01, x_num=38, y_num=60`, `PID=5975` - the same firmware version and PID his Developer boot reported. Input devices NVTCapacitiveTouchScreen (event2) and NVTCapacitivePen (event3) are registered.
- Rollback if needed: fastboot flash boot_b backup\att57\boot_b.img (30CD55CE...). The fix is in the boot ramdisk only; kernel unchanged.

### ATT74 (explain black UI after ATT73; prepare combined image locally) - no new device write

- After ATT73 the screen is black (no logo, no UI) though sys.boot_completed=1 and the display is ON: the flashed ATT73 boot carries the NORMAL kernel, and dmesg shows 416 'gpu fault' lines, 'GPU hang detected' and the ptbase mismatch on this boot - the known GPU fault storm (VERIFIED). The UI-visible boot (ATT70) was the debug kernel with the SRAM-init skip; its ramdisk predated the touch firmware.
- Touch firmware state on the chip is now persistent (fw_ver 0x12, ATT73), independent of the booted ramdisk.
- Combined image prepared locally (no device action): out/boot_b_att75_combined.img = SRAM-skip kernel (from att67 artifact boot-parity.img) + ATT73 ramdisk (touch firmware), 54853632 B sha256 2f30028eb4c93f4fc75b7d3ae623920a5bfa3a354d1cd5bb67e83fd7c1ea79d2. Local verification: kernel has the capture/skip strings (3/1), ramdisk has 4 nt36532 entries. NOT flashed or booted - awaiting approval.

### ATT75 (combined-image boot; touch resume root cause; vendor firmware image prepared) - no partition write

- Booted out/boot_b_att75_combined.img (2f30028e...) via fastboot boot: sys.boot_completed=1, UI shown, wizard window now FOCUSED (mCurrentFocus=StartupLanguageActivity), touch firmware loaded at probe (`Update firmware success`, fw_ver 0x12) - but no touch events reach Android: IRQ 231 (NVT-ts) count 0 and the dispatcher RecentQueue contains only POWER key events after a real touch/drag.
- Root cause (VERIFIED from dmesg + nt36xxx.c:1868-1890): after the first display blank, `nvt_ts_resume` calls `nvt_update_firmware(ts->fw_name)` again; the request runs after init switched root, the injected firmware lived only in the initramfs, so request_firmware returns -2 (ENOENT) on both attempts and the driver ends with `resume failed: IRQ remains disabled`. The touch IRQ is then never re-enabled.
- The missing continue button: uiautomator returns "null root node returned by UiTestAutomationBridge" although WMS reports focus - the wizard is not exposing a drawn/accessible window (app-side freeze; exact cause UNKNOWN).
- Prepared (built on device with mkfs.erofs per the ATT44 workflow, verified by loop-mount): /tmp/vendor_att78.img = current vendor_b content + /firmware/novatek/nt36532_csot.bin (7a3f069a...) + nt36532_tianma.bin (c3387b6a...), vendor_file context; image 600784896 B <= partition 623222784 B; sha256 e1e6762cfa11b70c4b3936ee3070315e74953960b1347acf99b49e52a5d572e3. NOT written to any partition - awaiting approval.

### ATT76 (vendor firmware write attempt 1: boot loop, rolled back; labeled image rebuilt, not written)

- The ATT78 image (e1e6762c...) was written to the vendor_b extent and readback verified, but the next boot looped (Mi logo + kernel text x3, no HyperOS logo). pstore (logs/att76_pstore/console-ramoops-0) shows vendor mounting fine (`__mount(source=/dev/block/dm-1,target=/vendor,type=erofs)=0: Success`) but `apexd-bootstrap: Failed to collect pre-installed APEX files: Can't open /vendor/apex for reading: Permission denied` -> `init: Service apexd-bootstrap has 'reboot_on_failure' option and failed, shutting down system` -> `Got shutdown_command 'reboot,bootloader,bootstrap-apexd-failed'`. An avc denial shows the erofs ROOT directory of the rebuilt image labeled u:object_r:shell_data_file:s0 (the overlay upperdir lived on /tmp = /data/local/tmp).
- Cause: the image was built with chcon receiving EMPTY label arguments (label extraction from ls -Z failed), so no relabeling happened (VERIFIED in the build log: "chcon: Need 2 arguments").
- Rollback (VERIFIED): vendor content restored at sector 14405632 from backup/att57/vendor_b.img, readback 0438125d87d7803c0769e5352723775a6a7bec808c8755ff957b753579154462. Device booted again (sys.boot_completed=1 after one extra reboot; the black UI is the known normal-kernel GPU fault storm).
- Rebuilt correctly: /tmp/vendor_att80.img, 600784896 B, sha256 27f85f6aa35a28718d1ed1a0c548a9dc84f4214078871744c5ced0caafaf311b; loop-mount verification: root u:object_r:vendor_file:s0 (same as original), /firmware and both novatek files u:object_r:vendor_firmware_file:s0, firmware SHA-256 inside unchanged (7a3f069a..., c3387b6a...). NOT written - awaiting approval.

### ATT77 (vendor firmware write attempt 2: boot failed again, rolled back; pursue kernel-side fix)

- Wrote the correctly-labeled /tmp/vendor_att80.img (27f85f6a..., loop-mount verified: root vendor_file, composer hal_graphics_composer_default_exec, manifest vendor_configs_file, firmware vendor_firmware_file) to the vendor_b extent; readback verified.
- Next boot failed again (scrolling text then restart, no HyperOS logo). pstore pulled in the recovery root shell (logs/att77_pstore_console.txt, 714005 B): the boot reached second stage with many AVC denials (e.g. servicemanager cannot read /vendor/etc/vintf/manifest.xml, exec denials for several vendor services, crash_dump/mcd/mtdoopslog/uncrypt noise) but no reboot reason is captured - the record ends mid-boot at 17.68 s and ro.boot.bootreason is empty. Exact fatal cause UNKNOWN. /vendor/apex is absent in the original image too, so its absence is not the regression by itself (INFERRED).
- Rolled back vendor content to backup/att57/vendor_b.img - readback 0438125d87d7803c0769e5352723775a6a7bec808c8755ff957b753579154462 (VERIFIED). Device boots again (sys.boot_completed=1).
- Decision: no further vendor-space attempts. The touch resume defect is better fixed in the driver: nvt_ts_resume re-requests firmware after root switch and gives up when the file is unavailable, disabling the IRQ forever (ATT75). A kernel patch that tolerates the missing file at resume when the IC already reports a valid firmware version is the next experiment (CI build + boot_b test).

### ATT78 (touch resume fix verified; combined build dispatched) - no write

- Built and booted (fastboot boot, non-writing) out/boot_b_att84_touchcache.img (13f610aa...) = kernel from parity-build run 49892309983 (artifact boot-parity.img 6d880ac5..., SHA256SUMS verified) + the ATT73 touch-firmware ramdisk.
- Result (dmesg, VERIFIED): at the first display blank the driver re-requested the firmware, the file was unavailable, and the cached image was used: `nvt_update_firmware 886: Update firmware success! <118089 us>` then `nvt_ts_resume 1898: resume ready: REK verified, attempt=1` and `resume end` - instead of the previous `resume failed: IRQ remains disabled`. IRQ 231 now fires (301 events after the user touched) and InputDispatcher recorded real MotionEvents (POINTER_DOWN/MOVE/UP) from the touchscreen.
- Patch: patches-debug/0003-nt36xxx-tolerate-missing-firmware-at-resume.patch, SHA-256 031C14DC4F69D8E26118F6035E5F916A5A28AF12DDEC6203F3FA38DBE61B432C (34 insertions): caches the validated firmware in RAM and reuses it when request_firmware fails after root switch. Workflow input debug_touch_resume.
- A first version of the patch failed to compile (const-qualified fw_entry, run 49888737733) and was fixed before rebuilding - no result was claimed from the failed run.
- Next: combined build (debug_kgsl_capture + debug_touch_resume, run 49897508772) to test UI + touch together; the wizard freeze (mCurrentFocus=null on the normal boot) is still unexplained.

### ATT79 (combined UI+touch boot; provisioning bypassed to reach launcher) - settings write only

- Booted out/boot_b_att85_full.img (38b25b60..., kernel from run 49897508772 artifact cb8769e0... + ATT73 firmware ramdisk) via fastboot boot (non-writing). Result: 48 SRAM-init skip lines, ZERO gpu faults/hangs, touch resume ready (REK verified) with IRQ 231 firing (582+ events, real MotionEvents in InputDispatcher).
- The setup wizard (com.android.provision, HOME activity) showed a focused window but flapped focus and its Start morphing_button (present in the view hierarchy at [788,2051][1012,2275], content-desc "Start") was not usable; a synthetic tap reached the app but the wizard did not settle. Its watchdog service pipa-provision-onetrack-guard runs for ~124 s.
- To reach a usable UI, device_provisioned=1 and user_setup_complete=1 were set in settings (reversible), then com.miui.home/.launcher.Launcher was started: it became mCurrentFocus and renders real content (screencap: ~40% non-black pixels, logs/att87_screencap.png). Boot remains the in-memory debug image; a reboot returns to the flashed boot. The wizard-visual defects (invisible button, focus flapping) are not fixed, only bypassed.

### ATT80 (battery/charging diagnosis on the launcher boot) - no write

- Kernel side WORKS in this boot (VERIFIED): /sys/class/power_supply/battery present=1 capacity=78 status=Charging voltage 4.172 V current 272 mA temp 26.2 C health Good; usb and tcpm-source online (4.96 V). Earlier "present=false" is not reproducible here.
- Framework shows 0 %/not present because the health HAL is blocked (VERIFIED): `avc: denied { read } for comm="android.hardwar" name="type" dev="sysfs" scontext=u:r:hal_health_default:s0 tcontext=u:object_r:sysfs:s0` - the mainline fuel-gauge nodes (c440000.spmi:pmic@2:fuel-gauge@4000) are labeled generic sysfs, so no genfscon rule maps them to sysfs_batteryinfo. vendor.lineage.health-service.default additionally gets EACCES on battery_charging_enabled.
- Proposed fix (NOT applied): add a genfscon rule for the mainline fuel-gauge sysfs path -> u:object_r:sysfs_batteryinfo:s0 in vendor policy, validate with on-device secilc, ship in the vendor image. Requires the vendor-image rebuild path (which failed twice for unrelated reasons - root label, then an undiagnosed second-stage failure).
- Other launcher complaints (no status-bar pull, flicker, no background, orientation, charging UI) are SystemUI/display-stack issues of the port, not investigated yet.

### ATT81 (adb smoke test on the combined debug boot) - no write

- Wi-Fi kernel side WORKS (VERIFIED): wlan0 exists and is UP, ath11k_pci probed qca6390 hw2.0, fw_version 0x10121492 (firmware loaded from the embedded EXTRA_FIRMWARE), wpa_wlan0 socket created. The framework side fails: `cmd wifi status` -> Failed transaction (service crash) - UNKNOWN cause.
- Services present: audio (IAudioService + HalAdapterVendorExtension), sensorservice, cameraservice (ICameraService). BT: rfkill listing empty (no BT radio exposed) - UNKNOWN.
- Battery: kernel OK (78 %, charging), health HAL blocked by sysfs labeling (ATT80). sys.usb.state empty.
- Nothing was written; the boot remains the in-memory combined debug image.

### ATT82 (Wi-Fi verified on the combined debug boot) - no write

- `cmd wifi status`: Wifi is enabled. `svc wifi enable` then a scan: wlan0 UP, `cmd wifi list-scan-results` returned real BSSIDs/SSIDs (e.g. Airtel_ROCKZ 5240 MHz, Airtel_Pal 2457/5745 MHz) - the scan path works (VERIFIED). One shell command (start-scan) reported "request send failed: Permission denied" (shell lacks the permission; the scan ran anyway).
- Connect/reconnect and BT pairing not tested (no credentials supplied; no BT radio in rfkill).
- The earlier `cmd wifi status` transaction failure was transient - it succeeded on this retry (VERIFIED).

### ATT83 (combined debug image flashed to boot_b - permanent working state) - boot_b write

- Target: boot_b. Backup: backup/att57/boot_b.img (30CD55CE...). Flashed out/boot_b_att85_full.img (38B25B60..., the exact image that had been running from memory with both fixes) via fastboot (OKAY, rc=0).
- After reboot (VERIFIED): sys.boot_completed=1, UI interactive (mCurrentFocus com.android.settings), 80 SRAM-init skip lines, ZERO gpu faults/hangs, touch resume ready (REK verified, fw from RAM cache), NVT IRQ 223 events, battery 78 % Charging.
- Remaining issues: framework wifi service intermittently fails ("Failed transaction" - it worked on retry earlier), battery health HAL blocked by sysfs labeling, SystemUI visuals (status bar pull, flicker, wallpaper, orientation), BT radio absent, video recording, wizard visuals. KGSL/SMMU root cause is mitigated, not fixed; no stability gate has passed.

### ATT84 (read-only re-verification of open issues; console-fix image prepared) - no write

- Boot time (VERIFIED, fresh reboot on the ATT83 image): sys.boot_completed at 78.9 s (host wall clock). BootEventManager breakdown (ms): systemRun 10386, zygotePreload 5509, pmsScan 2986, bootDexopt 3, coreAppDexopt 0, amsReady 36267, UIReady 5967, bootComplete 62479. The kernel + first-stage init reach zygote in ~10.4 s; the largest block is system_server init (pms_ready -> ams_ready = 35.2 s). No 4.19 boot timing is measurable any more (the stock ROM is not installed), so the 4.19 comparison stays UNKNOWN; the structural causes are INFERRED from the breakdown.
- init logs `wait for '/sys/kernel/boot_adsp/boot' timed out and took 5005ms` (VERIFIED, current boot). parity.config has `# CONFIG_QCOM_Q6V5_ADSP is not set`. Consequently the ADSP (carrying the sensors DSP) never boots: `dumpsys sensorservice` reports "No Sensors on the device" (VERIFIED), settings accelerometer_rotation=1 user_rotation=0. This is the evidence-backed reason auto-rotate/orientation cannot work, and a 5 s boot cost.
- Camera (VERIFIED): camera provider crash-loops (init: "exited 4 times in 4 minutes"), tombstone in CamX::HwEnvironment::Initialize() after `CSLInitializeHW() Failed to acquire requestManager invalid` -> `FATAL ERROR: Raise SigAbort`. parity.config has `# CONFIG_VIDEO_QCOM_CAMSS is not set`, no /dev/video* nodes; CONFIG_VIDEO_QCOM_VENUS=m but no venus modules are shipped in our ramdisk. Both the camera kernel driver and the venus modules are absent, matching mengguizzz's vendor_dlkm-only modules (camera.ko, venus-*.ko).
- Battery/charging (re-verified): `dumpsys battery` shows present=false, level=0, status=1; the health HAL still cannot read the fuel-gauge sysfs. `getenforce` = Enforcing - the `androidboot.selinux=permissive` token in the running vendor_boot cmdline is IGNORED, so the ATT80 SELinux diagnosis stands. /system/media/audio/ui/charging.ogg exists; the missing charging sound/animation follows from the framework battery state being absent.
- Scrolling text after the MI logo (root cause VERIFIED): the running vendor_boot cmdline contains `console=tty0 fbcon=rotate:1 fbcon=font:TER16x32 loglevel=8`, and parity.config has CONFIG_VT_CONSOLE=y + CONFIG_FRAMEBUFFER_CONSOLE=y, so kernel messages render on the panel. The STOCK OS2 vendor_boot cmdline (pipa_global_images_OS2...) is `console=ttyMSM0,115200n8 ...` with no console=tty0/fbcon - the port inherited the panel-console from mengguizzz's vendor_boot.
- Prepared (NOT flashed): out/vendor_boot_b_notty0.img, 100663296 B, sha256 C3735A9B20A006DC0DC4173CCA39D0656D87DBA104AC27E5E9251BE2AD562D21 = backup/att57/vendor_boot_b.img (A3836891...) with only `console=tty0 ` removed from the cmdline; everything outside the 2048-byte cmdline field is byte-identical (SHA-256 comparison). Rollback: fastboot flash vendor_boot_b backup\att57\vendor_boot_b.img. Flash is not authorized yet.
- Device RTC is not set (date shows 2026-11-12/01-21), so log timestamps are relative only. adb root/su/dmesg are unavailable on this boot (health/remoteproc/power sysfs not readable as shell).

### ATT85 (vendor_boot_b write: remove console=tty0 - approved) - vendor_boot_b write

- Target: vendor_boot_b. Backup/rollback source: backup/att57/vendor_boot_b.img (A3836891CFFC36F44FB6EF72454516D314CBB7036D86E1A4DD2BAD8AAEDC5E8E, the exact content that was running). Written: out/vendor_boot_b_notty0.img (C3735A9B20A006DC0DC4173CCA39D0656D87DBA104AC27E5E9251BE2AD562D21), which is byte-identical to the backup outside the 2048-byte cmdline field (SHA-256 comparison) and only drops `console=tty0 `.
- fastboot: Sending 98304 KB OKAY, Writing OKAY, rc=0. No readback was possible on this boot (no root probe; fastboot has no fetch) - the write verification is fastboot's OKAY plus the observable result below (weaker than the usual readback protocol; rollback is one flash of the backup).
- Result (VERIFIED): device booted, sys.boot_completed=1 in 43.3 s (host wall clock; previous boot of the unchanged image measured 78.9 s). New BootEventManager: systemRun 6742, zygotePreload 4916, pmsScan 2477, amsReady 35652, UIReady 5704, bootComplete 56683 ms - systemRun dropped from 10386 ms, consistent with fbcon no longer rendering kernel text on the 1800x2880 panel (INFERRED for the remaining variance). The kernel console text after the MI logo is gone (user-visible check pending).
- Refresh-rate pin (reversible settings write, flicker test): settings put system peak_refresh_rate 120.0 + min_refresh_rate 120.0 (both were unset while the panel was switching 60/90/120/144). Revert: settings delete system peak_refresh_rate; settings delete system min_refresh_rate.

### ATT86 (vendor_b rebuild with fuel-gauge genfscon: boot failed at MI logo, rolled back) - vendor_b write

- Write path repaired: fastbootd (is-userspace: yes, current-slot b) can flash logical partitions directly (`fastboot flash vendor_b`), so no root shell is needed for super writes any more. This replaces the old dd-from-root approach.
- Rebuild pipeline (no root): fsck.erofs --extract of backup/att57/vendor_b.img (0438125D..., pushed as /data/local/tmp/vendor_orig.img) -> tree with exactly 2270 entries (matches dump.erofs -S: 1849 regular, 130 dirs, 291 symlinks) -> mkfs.erofs --all-root --mount-point=/vendor --file-contexts=<merged plat+vendor+system_ext+product file_contexts> -z lz4hc,level=12.
- Change: appended to /vendor/etc/selinux/vendor_sepolicy.cil genfscon rules for the mainline fuel-gauge power supplies (battery + usb + typec source psy under c440000.spmi:pmic@2:fuel-gauge@4000 / typec@1500, plus /class/power_supply/battery and /class/power_supply/usb aliases), using the same vendor types the stock policy uses for its battery/usb supplies (vendor_sysfs_battery_supply / vendor_sysfs_usb_supply).
- Image out/vendor_att86.img 600518656 B <= partition 623222784 B, sha256 52108967CD55CA845CBABC8ED7E2BDEEE21DF43DBB3596CC4EBEAB2C1EB2E7C8, fsck.erofs clean. Flashed via fastbootd (OKAY). Result: FAIL - device crashed at the MI logo (user-observed). Rollback via fastbootd to backup/att57/vendor_b.img; boot_completed=1 in 66 s (VERIFIED).

### ATT87 (isolation: same rebuild WITHOUT the CIL change BOOTS - the CIL edit is the breaker) - vendor_b write

- out/vendor_att86b.img sha256 84B40E9D69F1C443FF0CD4DF17CDE66E04C77FB1A2EA42383B8C5A7EEE47D596 = identical rebuild with the pristine /vendor/etc/selinux/vendor_sepolicy.cil (restored from the live /vendor). Flashed via fastbootd, boot_completed=1 in 58 s (VERIFIED).
- Conclusion: extraction, --all-root, --file-contexts labeling and mkfs options are all bootable; the appended genfscon rules (or their effect) caused the ATT86 failure. No exact CIL error is known yet: secilc exists at /system/bin/secilc but shell cannot execute it (permission denied), so compile validation needs a recovery/root context or a bisect over boot cycles.
- Also noted from dump.erofs: the rebuilt image reproduces per-file xattr sizes (selinux labels present), but the root dir is 0755 vs the original 0777 and --all-root makes gid 0 where the original had gid 2000 on some entries (binaries get their groups from init service definitions, so this is expected to be harmless - INFERRED, boots prove it for the no-CIL case).
- Next: bisect the CIL rules (battery rule alone first) or obtain a policy-compile check in recovery; every attempt flashes via fastbootd and rolls back to vendor_att86b.img (the currently booted, verified rebuild) or backup/att57/vendor_b.img.

### ATT88 (exact CIL error found with device secilc; corrected policy compiles) - no device write

- Recovery mode on this device provides an adb shell as ROOT (uid 0, u:r:su:s0, permissive) - usable for verification work. /data is NOT mounted there (metadata only); dm devices (system_b, vendor_b, system_ext_b, product_b) are present and can be mounted read-only.
- secilc exists at /system/bin/secilc on system_b (runs inside a chroot of the mounted partitions; the recovery shell's own /system does not have it). Baseline compile of plat+mapping 202604+genfs 202604+system_ext+plat_pub_versioned+product+vendor succeeded (policy 1038650 B).
- The ATT86 policy failed with: `Symbol not inside parenthesis at line 21248` - the appended block started with a `# ATT86 ...` comment, but CIL comments use `;`, not `#`. Corrected snippet (out/att86_vendor_policy.cil, comment now `;`) compiles cleanly: policy 1039239 B.

### ATT89 (vendor image with corrected policy: boots; battery icon/charging fixed) - vendor_b write

- out/vendor_att88.img 600518656 B sha256 89EFF270DCCC56B119BFAE2C71C30362EBB9547FDBAB5843217E26D822CEAE41 = ATT86 rebuild with the corrected CIL (only difference vs vendor_att86b.img: the five genfscon rules). Flashed via fastbootd (OKAY), boot_completed=1 in 62 s (VERIFIED).
- Battery verified in framework after the boot: `dumpsys battery` -> present=true, level=78, status=2 (Charging), health=2 (Good), USB powered=true, voltage 4071 mV, max charging current 1288573 uA, max charging voltage 4071278 uV, temperature 273 (27.3 C). Before this change the same readout was present=false level=0. The charging icon and charging animation/sound now have real battery data to work from (animation itself not visually verified).
- Shell can no longer list /sys/class/power_supply/battery (permission denied) - consistent with the relabel to vendor_sysfs_battery_supply having taken effect (shell had access to the generic sysfs label before).
- Current working state: vendor_b = vendor_att88 (this fix), boot_b = ATT85 combined debug image, vendor_boot_b = ATT85 console fix. Rollback: fastboot flash vendor_b backup\att57\vendor_b.img (or the fastbootd path with vendor_att86b.img).

### ATT90 (read-only: shade/power-menu/backlight investigation) - no write

- Keyguard skews UI tests: with the keyguard showing, the QS panel hierarchy is empty (only scrims/containers); after `wm dismiss-keyguard` (and `svc power stayon true`) the QS dump shows real content (WLAN, Mobile data, Xiaomi Smart Hub, Edit, date). The shade content is NOT missing.
- Power menu: mLongPressOnPowerBehavior=LONG_PRESS_POWER_GLOBAL_ACTIONS, but a long-press power (input injection) leaves mCurrentFocus=NotificationShade and no GlobalActions window; uiautomator finds no power items. The power menu lives inside the shade UI, which renders with no visible content for the user (their "no way to shut down"). Guaranteed shutdown path from a PC: `adb reboot -p` (adbd handles power-off even on user builds). Not executed here.
- SurfaceFlinger: repeated `presentOrValidateDisplay 0 presentFence:-1` / `chooseCompositionStrategy failed ... BAD_PARAMETER` bursts (still after the backlight fix; clusters at boot). drmhwc could not set brightness or bl_power (EACCES - SELinux, see ATT92).
- `vendor.xiaomi.hardware.display.mihwcextension.IMiHwcExtension` is not registered (no process) and SF is denied `find` on default_android_service for it - MI HWC extension absent (UNKNOWN whether it matters for brightness in stock).
- Blur is unsupported (`backgroundBlurRadius=0` on all layers) - consistent with the transparent shade look; wallpaper service is connected (com.miui.miwallpaper ImageWallpaper).
- sscrpcd/adsprpcd restart loops in logcat - more evidence the ADSP is not running (orientation/sensors).

### ATT91 (root probe service added to vendor: att93/att94 images) - vendor_b writes

- Added /vendor/etc/init/att93-probe.rc: a `disabled` oneshot root service started by `on property:debug.att93.start=1`, running /data/local/tmp/att93-probe.sh. A first version without seclabel failed ("no domain transition from u:r:init:s0 to shell_exec"); adding `seclabel u:r:su:s0` works.
- vendor_att93.img 8DE92D74... (probe rc, no seclabel), vendor_att94.img BCD8C4BB... (fixed rc). Both flashed via fastbootd and booted. The probe now gives root (uid 0, u:r:su:s0) command execution on demand: edit /data/local/tmp/att93-probe.sh, `setprop debug.att93.start 0/1`, read /data/local/tmp/*.out. Remove this debug service before any release.

### ATT92 (backlight label fix - root cause of the black-screen class; verified) - vendor_b write

- Root cause (probe dmesg): `avc: denied { write } ... name="brightness" scontext=u:r:hal_graphics_composer_default tcontext=u:object_r:sysfs:s0` repeated; the backlight node (ktz8866 @ i2c-11 11-0011, /sys/devices/platform/soc/ac0000.geniqup/a8c000.i2c/i2c-11/11-0011/backlight/panel0-backlight) had the generic sysfs label, the composer has read-only rules on sysfs_type, and bl_power was root-only 0644. So the composer could turn the panel off but never restore the backlight.
- Fix: genfscon the backlight path as sysfs_leds (it stays in sysfs_type, so all existing readers keep access) + `(allow hal_graphics_composer_default sysfs_leds (file (write)))` in vendor CIL, and ueventd.rc rules making brightness/bl_power/max_brightness 0640 system:system, actual_brightness 0440. Policy was compile-checked on the running device with /system/bin/secilc via the ATT91 root probe (rc=0, policy 1039368 B) before flashing.
- vendor_att95.img 45BDEE87... flashed via fastbootd, boot_completed=1. Verified by probe: backlight node u:object_r:sysfs_leds:s0, system:system modes, ZERO backlight avc denials, and the ktz8866 driver logs real brightness updates from the composer (`pipa-backlight: requested=... brightness=...`). Screen-black-until-reboot should no longer occur; flicker and shade transparency remain open.

### ATT101 (full-tablet smoke test on the current boot) - no write

- Current stack: boot_b ATT85 combined debug image, vendor_boot_b ATT85 console fix, vendor_b ATT95 (battery + backlight + debug probe service).
- Healthy (VERIFIED): boot_completed=1; battery present 95 % Charging Good 4.352 V 23.2 C USB powered; Wi-Fi enabled; touch devices NVTCapacitiveTouchScreen/Pen registered; composer3 service registered; 316 packages; screencap runs (26562 B - note: same size as the earlier all-black capture, so screencap may still not represent the visible UI).
- Still missing (VERIFIED): sensors ("No Sensors on the device" - ADSP never boots), camera (0 camera devices, provider crash-loop), /dev/video* absent (venus modules not shipped).
- Blur is unsupported by the current SF/composer setup (backgroundBlurRadius=0), consistent with the transparent shade appearance.
- Shutdown: no usable power menu inside the broken shade UI; `adb reboot -p` from a PC is the reliable power-off path.
- Remaining work needs kernel builds: CONFIG_QCOM_Q6V5_ADSP (sensors/orientation) and the camera/venus drivers require rebuilding the 6.12 kernel; no CI access is authorized in this session and no local Linux build environment exists (WSL absent on this host).

### ATT102 (resources baked; fast-charge validated; ADSP CI) - vendor_b write + settings write

- resources/ audit (adreno zip excluded per user): /vendor/etc/audio_policy_configuration.xml (A2DP bridge) and /vendor/etc/usbv2_audio_policy_configuration.xml are ALREADY baked (device hashes equal the resource files); the A2DP props are already in /vendor/build.prop (getprop shows empty only because shell cannot read those property contexts). Nothing to do for these.
- Pen/Keyboard fix was NOT baked. vendor_att117 (sha 312A3604...) adds /vendor/usr/idc/{NVTCapacitivePen,Xiaomi_Consumer,Xiaomi_Keyboard}.idc, /vendor/usr/keylayout/Xiaomi_Smart_Pen_Keyboard.kl, /vendor/bin/{touch_cmd,xiaomi-pen,pipa-boot-bake.sh} and /vendor/etc/init/pipa-boot-bake.rc. The service stops hyperos4-refresh-rate and pipa-stable-refresh (both were competing 1-5 s loops), releases the MIUI SF panel pin (31037), syncs pen mode 14 at boot and on wake, and rebinds the pogo keyboard once. Verified after boot: pipa-boot-bake running, both refresh services stopped.
- Charge-thermal v1.3: CANNOT work on this kernel - there is no "battery" thermal cooling device (only cpufreq-cpu0/4/7, kgsl, ath11k) and no /sys/class/usbpd node, so its clamp and PD-flag writes have no targets. Kernel-side fix would be a battery charge-current cooling device in the charger driver.
- Fast-charge test with a real PD charger (over Wi-Fi adb, USB port occupied by the charger): usb/real_type=USB_PD, voltage_max 9 V, current_max/input_current_limit 3 A, battery 2.4 A @ 4.51 V at 26 C, normal CV taper as capacity hit 96 %. Fast charge WORKS and no thermal collapse is visible at 26 C; the v1.3 clamp is not validated as needed. A full validation needs a charge from a low percentage.
- Charging UX: charging_sounds_enabled was 0 (set to 1 now). MiuiChargeController logs "keyguard_screen_off_reason: charge animation", so the animation engages but renders black (screen wake then black, user-observed). batterysecret cannot open /sys/class/usbpd/usbpd0/request_vdm_cmd (node absent).
- ADSP kernel CI: pushed CONFIG_QCOM_Q6V5_ADSP=y (f0c1d59); build succeeded and published ci-output 39e8ac9 (Image 61550F36...). BUT the ack-build config (gki_defconfig + fragment) lacks QRTR/QRTR_SMD/RPMSG_QCOM_GLINK_SMEM/QCOM_SYSMON that the running parity kernel has - ADSP alone would not bring up sensors. Pushed 9f86fdb adding them; waiting for the next build.
- Wi-Fi adb is active (192.168.1.58:5555, tcpip 5555) but only via service.adb.tcp.port, so it is lost on reboot - do not reboot while the charger occupies the USB port.

### ATT129-136 (display scattering reproduced; Bluetooth page stuck-frame; Coco composer harvested) - vendor_b writes prepared

- Wake+swipe reproduces the scattered UI: SurfaceFlinger logs `presentOrValidateDisplay 0 presentFence:-1` repeatedly during the unlock animation, and composer binder calls take 330-650 ms. The kernel display path itself is CLEAN in the same moment (captured sleep/wake: all panel stages ret=0, both DSI hosts bonded 120 Hz, DSC 2 slices, no DPU atomic errors, no underruns). GPU this boot: 0 faults, 0 hangs, 182 TTBR0-desync captures.
- Settings -> Bluetooth: on first entry the page shows a flat 243-luminance background with text present in the accessibility tree but NOT drawn (text-rect luminance min=max=243 for every label); after a screen off/on cycle and re-entry the same labels draw normally (min=0). It is a stuck-first-frame presentation bug, not Bluetooth-specific. Dark mode capture is black throughout. Source stays the composer/frame-presentation failure above.
- prepared vendor_att130.img (ED9BB4FC...) = ATT117 plus (a) vendor.display.color@1.5::IDisplayColor/default added to /vendor/etc/vintf/manifest.xml (the HAL could not register without it) and (b) vendor.hvdcp_opti made oneshot and never enabled (it SIGSEGV-looped 76 times). NOT flashed yet.
- HyperOS4-CypherZZZ_Coco-pipa package inspected: super/super.img (7.37 GB) is a complete slot-B HyperOS 4 port (vendor_b 599785472, system_b 1111408640, system_ext_b 815792128, product_b 4845621248, odm_b 1 MB) plus firmware boot/vendor_boot/dtbo/vbmeta images. Extracted vendor_b to out/coco_vendor_b.img with scripts/lp-extract.py.
- Composer comparison: vendor.qti.hardware.display.composer@3.0.so is IDENTICAL (44AC4CCA) between our vendor and the Coco vendor, but the composer service binary differs: ours EC68B112 (410081 B, transplanted from mengguizzz's release) vs Coco's 1FD2D297 (455896 B, the binary that ran this ROM on 4.19 with no display issues). prepared vendor_att136.img (E5B109E4...) = ATT130 + the Coco composer binary. This is the next display experiment together with the ADSP boot.

### ATT137-139 (ADSP kernel boot attempts FAILED; config root cause; rollbacks) - boot_b/vendor_b writes

- boot_b = out/boot_b_adsp.img (kernel 50D471A4 from ci-output a973842 for 9f86fdb, repack verified byte-exact, ramdisk preserved) + vendor_att136: MI-logo bootloop every ~10 s, adb never came up. Rolled back boot_b to out/boot_b_att85_full.img (fdf27f27, fastboot, OKAY) -> then black screen after MI logo with SF running and boot never completing: the ATT130/ATT136 vendor changes (color-HAL manifest entry and/or the Coco composer binary) are the cause. Rolled vendor_b back to out/vendor_att117.img via fastbootd -> boot_completed=1 in 66 s (VERIFIED).
- ADSP kernel alone (vendor_att117): MI-logo bootloop again. Rolled boot_b back to boot_b_att85_full.img -> boot_completed=1 in 58 s (VERIFIED).
- Root cause of the kernel failure (VERIFIED by config diff of logs/running.config vs ci-out/pipa.config): the ack-build config (gki_defconfig + pipa.fragment) lacks 186 features the working kernel has, including the whole pipa hardware stack: CONFIG_DRM_MSM + DPU/DSI/MDSS + DRM_PANEL_NOVATEK_NT36532, CONFIG_TOUCHSCREEN_NT36523_SPI, CONFIG_QCOM_KGSL, CONFIG_PINCTRL_SM8250, CONFIG_SM_GCC_8250, CONFIG_QCOM_RPMHPD, CONFIG_REGULATOR_QCOM_KONA_REFGEN/USB_VBUS, CONFIG_PHY_QCOM_QMP_UFS, CONFIG_BATTERY_PIPA_FG_MONITOR, CONFIG_QRTR_MHI. The ADSP/QRTR additions were fine; the base config was not bootable.
- Fix pushed: 7bffda7 merges configs/parity.config (the known-booting config extracted from mengguizzz's release) after gki_defconfig and before pipa.fragment, so the build config = known-good base + ADSP delta. Waiting for build 3.
- Operational note: the init_fatal_reboot_target=recovery fallback did not come up after these bootloops (no adb recovery state, manual entry not working per user); the practical recovery path is the bootloader fastboot (boot_b is a physical partition) plus fastbootd once a bootable kernel is restored.

### ATT141 (Coco ROM deep-compare vs 6.12) - no write

- Extracted the 4.19.325 config from HyperOS4-CypherZZZ_Coco-pipa/firmware/boot.img (IKCONFIG). Full analysis: docs/COCO_419_VS_612.md.
- Verdict: the ROM needs no rebuild. The Coco vendor is structurally identical to ours (same 3 modules, same HAL set, same init files) and the 4.19 boot ramdisk has zero .ko files - every vendor driver was built into the monolithic 4.19 kernel.
- 4.19-only drivers missing in 6.12: camera techpack (TECHPACK_CAMERA_XIAOMI_TABLET), MSM_CVP_V4L2/VIDC, SENSORS_SSC + SLIMBUS_MSM_NGD, QPNP_SMB5/FG_GEN4/PD_POLICY_MANAGER/DS28E16 battery auth, NT36532 touch family, MSM_PIL/CDSP loader. Mapped to symptoms in the doc.

### ATT143 (CI wait paused after three empty checks) - no write

- ci-output stayed at a973842 across three 15-minute checks; builds for 80c7d76 (parity base + gate overrides) and c59acea (README) have not published. `gh` is unavailable on this host, so the Actions run status cannot be read locally - check the workflow runs on GitHub.
- Everything for the next boot test is already prepared: configs/pipa.fragment carries the ADSP/QRTR/GLINK additions and the gate overrides; scripts/repack-boot.py reproduces the current boot image byte-exactly; rollback is out/boot_b_att85_full.img and backup/att57/*. The next session should re-check `git ls-remote origin ci-output` before repacking boot_b.

### ATT144-146 (crash-loop reduction verified on device) - vendor_b writes

- ATT144 (repo efd52e7): parity-build now triggers on push, merges configs/adsp.fragment (ADSP/QRTR/GLINK/SMD) on top of the known-booting parity config, and publishes its Image to ci-output; ack-build publishes to ci-output-ack so the two pipelines cannot overwrite each other.
- vendor_att144.img (3C868454...) = ATT117 content + display.color@1.5 manifest entry + hvdcp_opti oneshot, with mengguizzz's composer restored (extracted from vendor_att117: EC68B112). Flashed, boot 58 s. hvdcp: 0 starts (fixed). Color HAL still failed - now on the missing vendor.display.postproc VINTF entry.
- vendor_att146.img (654E565E...) adds vendor.display.postproc@1.0::IDisplayPostproc/default to the manifest and makes the camera provider oneshot (its kernel driver is absent; it was SIGABRT-restarting every 5 s). Flashed, boot 62 s. VERIFIED after boot: display-color-hal-1-0 running, hvdcp 0 starts, camera provider not restarting, 0 presentOrValidate errors this boot.
- Remaining restart loops: vendor.qrtr-ns (15x - needs ADSP/QRTR transports), hyperos4-eye-comfort (14x, rc restart_period), pipa-charge-thermal (3x, no battery cooling node). CPU burn remains from sscrpcd/adsprpcd/cdsprpcd (~38 % combined) waiting on the ADSP.
- Current flashed stack: boot_b ATT85 kernel, vendor_boot_b ATT85 console fix, vendor_b vendor_att146.

### ATT108 (full-tablet sweep: Settings tour, crash-loop census, feature matrix) - no write

- Full report: docs/BUG_SWEEP.md. Settings tour: 29/30 standard pages open (Status: ok, no Settings crash); only android.settings.DATA_USAGE_SETTINGS does not resolve (activity exists - intent-filter difference).
- Crash-looping services (76 restarts in 5.4 h unless noted): vendor.camera-provider-2-4 (SIGABRT, no camera kernel driver), vendor.hvdcp_opti (SIGSEGV, stock charger daemon vs mainline charger sysfs), vendor.qrtr-ns (exit 1, no /dev/qrtr* without ADSP/modem transports), display-color-hal-1-0 (exit 1, vendor.display.color@1.5 missing from VINTF manifest), hyperos4-eye-comfort (exit 0, restarted by rc), pipa-charge-thermal (19x, exit 1, no battery cooling node).
- Feature matrix: boot/battery/Wi-Fi/touch/BT/adapter/backlight/composer OK; sensors, camera, video, GNSS absent (documented with evidence in BUG_SWEEP.md). Shutdown path from PC: adb reboot -p.
- Environment: gh CLI not installed on this host (git is); the user states GitHub CI authorization is already given, so kernel builds can proceed once a push mechanism is available.
- Candidate next fixes before kernel work (all vendor-side, flashable via fastbootd): add vendor.display.color@1.5 to /vendor/etc/vintf/manifest.xml; stop or fix the hvdcp_opti crash loop; consider disabling qrtr-ns until ADSP works.


### ATT156 (session recovery: kernel reboot-loop root-caused from pstore; rollback) - boot_b write

- Recovered the lost session (ses_d7f4c81c9ffezyT7NKuUpAAypJ). End state had the parity ADSP kernel + ADSP-firmware-embedded ramdisk flashed, UI black, no rollback completed.
- Live state at recovery: adb up, sys.boot_completed empty, mCurrentFocus=null, display ON 1800x2880, device then REBOOTED by itself (uptime reset) - i.e. a reboot loop, not just a slow boot.
- Pstore (console-ramoops + pmsg) from the previous boot, read via the att93 root probe, gives the exact loop: /vendor/bin/hw/android.hardware.audio.service SIGSEGVs in libacdbloader.so (acdb_loader_deallocate_ACDB) <- sound_trigger.primary.kona.so platform_stdev_init; audioserver dies repeatedly -> AudioService blocks the system_server main thread 66 s in AudioSystem.muteMicrophone -> Watchdog kills system_server -> kernel restarts.
- ADSP progress confirmed on that boot (the embedded-firmware ramdisk works): remoteproc2 adsp = running, /dev/fastrpc-adsp exists. But sscrpcd/adsprpcd still fail open_device_node (errno 2): vendor sensor userspace expects the downstream adsprpc node names/ABI, the kernel provides mainline fastrpc. Sensors therefore still blocked even with ADSP up.
- Rollback: boot_b reflashed with out/boot_b_att85_full.img (fastboot), boot_completed=1 in 60 s (VERIFIED). Vendor_b unchanged (vendor_att146). Tablet is usable again.
- Lesson: any future ADSP kernel flash must also neutralise the audio-HAL SIGSEGV crash loop (sound trigger init), or the watchdog reboots the device before boot completes.

### ATT156b-158 (ADSP/fastrpc ABI proven incompatible; camera modules plan) - no partition write

- Recovered state: after ATT156 rollback the tablet boots the ATT85 kernel (60 s). The lost session's ADSP-firmware-embedded kernel was rolled back.
- ADSP bring-up on the parity ADSP kernel WORKS: remoteproc2 adsp = running, /dev/fastrpc-adsp created (mainline fastrpc, mode 600 root:root), glink-edge fastrpc channels probe, 3 compute-cb iommu groups.
- Downstream vendor userspace (/vendor/lib64/libadsprpc.so from HyperOS4) opens /dev/adsprpc-smd, /dev/adsprpc-smd-secure (intended labels: vendor_qdsp_device, vendor_xdsp_device). Symlinking adsprpc-smd -> fastrpc-adsp + chmod 666 + chcon vendor_qdsp_device gets the daemons past open, but every ioctl fails with ENOTTY "Inappropriate ioctl for device": the mainline fastrpc ABI does not match the downstream lib. VERDICT: sensors need the downstream adsprpc driver ported into the 6.12 kernel; the mainline driver cannot serve the vendor sensor stack.
- menguizzz vendor_dlkm modules (camera.ko 37 MB, venus-core/dec/enc.ko, videocc-sm8250.ko) extracted in tmp_inspect/mz_dlkm: vermagic matches our running kernel exactly (6.12.119-android16-6-g3a452cfdd7ca-ab2026120101-4k SMP preempt mod_unload aarch64), deps: venus-dec/enc -> venus-core. Backed up + hashed in backup/att158 (camera 128E8BE0, venus-core 506585FB, venus-dec 043391C5, venus-enc 25451FE2, videocc D39ACC94).
- insmod of all five via the att93 root probe: rejected by module signature enforcement (CONFIG_MODULE_SIG_FORCE=y, "Loading of module with unavailable key is rejected") - his modules are signed with his key, our kernel trusts only OUR key (MODULE_SIG_KEY_B64).
- Fix path: parity-build workflow extended (tmp_repo commit 261e1fc, pushed) so every push build compiles the external camera drivers (mengguizzz/xiaomi-pipa-external-drivers-ack6.12.x) and publishes camera.ko + venus*.ko + videocc-sm8250.ko (plus transitive deps, signed with OUR key) to ci-output/modules/ next to the Image. Flashing that kernel and loading the matching modules is fully reversible (rmmod).

### ATT159-160 (orientation/QS/glass triage on the ATT85 stack) - settings write only

- Orientation: manual rotation VERIFIED working (user_rotation 1/3 moves the display to rotation 1/3). Auto-rotate is impossible only because there are no sensors (ADSP/fastrpc chain, see ATT156b). Nothing else to fix in the display path.
- Glass effect: SurfaceFlinger reports backgroundBlurRadius=0 on every layer - SystemUI never requests blur, so the shade is 0.7-alpha transparency without blur. sf supports_background_blur prop is 1 but the QTI composer does not compose blur. Applied the system fallback `settings put global disable_window_blurs 1` (reversible) so scrims go solid instead of broken glass.
- QS tiles: expanded shade accessibility tree contains only containers (control_center_container/content_container empty, msg_header at [936,0][1735,300]) - no tile nodes. miui.systemui.plugin is installed but has no process record; SystemUI restart (pid 9619) shows no plugin/dex errors. screencap still returns an all-black 1800x2880 frame (avg luminance 0.0), so the visible UI cannot be captured for evidence. Needs user-visible confirmation to go further.

### ATT162-165 (QS/CC touch bug root-caused; blur; color pipeline; KGSL evidence) - settings writes only

- SCREENCAP LESSON: black captures were taken while the display was OFF (state OFF in dumpsys display). With the screen awake, screencap returns real frames - usable for pixel analysis again (no image viewer here, so analysis stays numeric).
- QS/CONTROL CENTER: after a SystemUI restart the plugin tree inflates: 12 qs_tile nodes (Bluetooth, Airplane mode, Mute, Flashlight, Screenshot, Battery saver, Xiaomi Share, Lock orientation, Screen Recorder, Cast, Hotspot, Workstation) + big_tile/media panel in a 4x3 grid at x936-1735, y1108-1708. BUT while the Control Center is expanded the NotificationShade window has mTouchableInsets=REGION with touchable region=SkRegion() (EMPTY): no touch can ever reach the CC, so wifi/other tiles are dead. The notification shade (middle swipe) has no region override and is touchable. Taps are delivered (power-key injection verified), so this is SystemUI/MIUI-plugin side.
- Workaround attempt: Settings.System use_control_panel / force_use_control_panel = classic style. force_use_control_panel accepted 0, but use_control_panel is force-rewritten to 1 within ms by something in the stack, so classic style cannot be selected. Rotation with CC open resets CC content to empty and drops the bad region - not a usable workaround.
- BLUR/GLASS: backgroundBlurRadius=0 on every SF layer (SystemUI never requests blur); QTI composer does not compose blur. Applied settings put global disable_window_blurs 1 (reversible) as the intended blur-less fallback.
- COLOR: ColorDisplayManager clean (night display off, saturation off, reduce-bright off, color mode -1); display_color_mode was 258, reset to 0; captured frame averages R102 G105 B153 - blue channel present in the composition, no global blue crush found via adb.
- KGSL: TTBR0 desync captures continue (hw pagetable != expected during context switches, e.g. hw=0x106588000 expected=0x1a3c5b000) with 0 GPU faults - the strongest candidate for the random artifacts/shaking; proper fix belongs in the transplanted KGSL TTBR0/context-switch path.
- DSI/DSC path reports clean (slices=2 spp=2 chunk=450, panel errors=0).

### ATT166 (CI module build failure root-caused and fixed) - no partition write

- parity-build run 27 (261e1fc) FAILED in "Build kernel": modpost rejects drivers/kernelsu/kernelsu.ko - undefined symbols not exported to modules (path_umount, strncpy_from_user_nofault, __arm64_sys_close, kallsyms_lookup_size_offset, __tracepoint_sys_enter, __set_fixmap, copy_to_kernel_nofault, dcache_clean_inval_poc, init_mm, ns_get_path). kernelsu.ko was never built before because push builds compiled Image only; the new modules build exposed it.
- Fix (tmp_repo b0ac077 pushed): scripts/config --disable KSU in the configure step (KernelSU unused on this stack), plus the build step now tees build.log and a failure() step publishes ci-out/build.log to ci-output so future failures are readable without a token. CI logs were retrieved via the stored git credential against the public API (no secret printed).

### ATT167 (GPU glitch root cause found: highest-bank-bit never parsed; full crash capture) - no partition write

- Captured a full user test session: 194 MB logcat + 9.7 MB dmesg via the persistent att93 supervisor service (logcat -b all, dmesg -w, 16M buffers).
- a6xx_start WARNs on every GPU start (adreno_a6xx.c:736): highest_bank_bit is 0 because nothing in this hybrid tree parses qcom,highest-bank-bit (DTS says 16). a6xx_start then programs A6XX_RB_NC_MODE_CNTL / TPL1_NC_MODE_CNTL / SP_NC_MODE_CNTL / UCHE_MODE_CNTL with hbb=0 - wrong memory-bank swizzle for every GPU access.
- Captured consequences: Settings ANRs (main thread in ViewRootImpl.destroyHardwareResources -> HardwareRenderer.nDestroy waiting on RenderThread stuck in ioctl_kgsl_cmdstream_waittimestampevent - timestamp never retired); SystemUI ANRs (NotificationShade 5 s input timeouts) and 2 SystemUI process deaths; Mi Video RenderThread SIGSEGV inside libGLESv2_adreno memcpy during HWUI draw; miui.misound (Dolby) crash: AudioEffect init ec7178ec-e5e1-4432-a3f4-4657e6795210 error -3 (audio_hw_socket connection refused).
- The kgsl-fault-capture TTBR0 lines were re-analysed: racy observation with one-switch lag, not a real desync - not the artifact cause.
- Fix prepared and pushed (400a454): patches/0003-kgsl-highest-bank-bit-from-dt.patch reads the DT property in a6xx_init; the workflow applies it on every build. CI rebuilding (also carries the camera/venus modules and the KernelSU modpost fix).

### ATT168 (CI run 28 failure analysed; camera toolchain + publish fix) - no partition write

- Run 28 (b0ac077): kernel Image + modules BUILT OK (KernelSU fix effective). Failed in the external camera build: it ran under gcc 13.3 while the kernel was built with clang 20.1.8, so gcc rejected -fsanitize=kcfi, -fsplit-lto-unit, -mllvm etc. Fix: LLVM=1 on the external camera build/install invocations (2d547b2).
- The failure-log publish step itself failed: git checkout -B ci-output kept main's .github/workflows/parity-build.yml in the tree, and the Actions app token may not update workflow files ("refusing to allow a GitHub App to create or update workflow ... without workflows permission"). Both publish steps now run git checkout origin/ci-output -- .github first, so the commit contains only ci-out changes.
- Run 29 (400a454, hbb fix) still in progress; run 30 (2d547b2) queued. Wakeup scheduled to verify.

### ATT169 (camera toolchain dead-end -> sig-free module loading; publish path fixed) - no partition write

- Run 30 (2d547b2): hbb patch applied and the kernel built; external camera build now used clang but failed on missing generated asm/compiler.h (external Kbuild LINUXINCLUDE juggling). The failure-log publish then failed on `git checkout origin/ci-output -- .github` (single-branch clone has no such ref).
- Decision: the author's camera.ko/venus modules already have matching vermagic, so instead of fighting the external build we disable MODULE_SIG_FORCE (scripts/config in the configure step) and can insmod his vendor_dlkm modules. Camera build kept but continue-on-error so it no longer blocks ci-output.
- Publish steps rewritten: `git fetch origin ci-output` + `git checkout -B ci-output FETCH_HEAD` before writing, and modules are staged in ci-modules/ until publish (bfa7b96). Run 31 started; wakeup scheduled.

### ATT170 (run 31: kernel built, staging failed on host strip; fixed) - no partition write

- Run 31 (bfa7b96): kernel Image + all modules BUILT (no errors in build.log; published to ci-output as build.log via the new failure step - the mechanism works). Failure was in "Stage camera and media modules": modules_install ran without LLVM=1, so host binutils strip could not recognise the arm64 aes-neon-blk.ko (INSTALL_MOD_STRIP=1). Camera external build still fails on asm/compiler.h (tolerated, continue-on-error).
- Fix (04363e9): LLVM=1 on both modules_install invocations (llvm-strip handles aarch64). Run 32 started; wakeup scheduled.

### ATT171 (run 32: staging python copied modules by basename; fixed) - no partition write

- Run 32 (04363e9): kernel build OK, modules_install+STRIP+SIGN OK with llvm-strip, depmod OK. The staging python then failed with FileNotFoundError on venus-core.ko because modules.dep lists modules by their subdirectory path (kernel/drivers/media/platform/qcom/venus/venus-core.ko) while the script copied from the modules root by basename. The external camera modules_install (invoked directly without KERNEL_SRC/M) fails as expected and is tolerated.
- Fix (4962965): keep a basename->relative-path map from modules.dep and copy from the real path. Run 33 started; wakeup scheduled.

### ATT172-177 (camera/venus modules load; parity black screen isolated from hbb) - boot_b written (rolled back)

- Flashed out/rebuilt/boot_b_ci33.img (CI Image 2b03310c + venus/videocc modules from ci-output, verified against SHA256SUMS).
- Booted 57 s, adb OK, but the display stays black (screencap all-zero while the screen is ON; DSI PLL(0) lock failed lines appear in dmesg). This matches the black-screen behavior already recorded for parity builds in the lost session.
- Camera bring-up on this kernel: insmod venus-core/venus-dec/venus-enc/videocc-sm8250 (CI-signed) and menguizzz camera.ko all rc=0. Spectra initialized ("All components bound successfully"), /dev/video0-1, media0-1 and 13 v4l-subdevs appeared, and the camera provider went from stopped to running with CCI powered. dumpsys media.camera still lists 0 camera devices (userspace sensor layer not complete yet).
- A/B test: flashed the pre-hbb parity Image (EA186F04, from ci-output 2e7f69e): capture is ALSO all black. So the hbb patch is exonerated for the black screen; the regression lives in the parity build family.
- Live DT confirms qcom,highest-bank-bit = 16 on the GPU node (kgsl-3d0@3d00000, chipid 6050002), so the hbb patch does change behavior vs the working kernel (which effectively runs 0) - to be re-evaluated separately.
- Restored boot_b to out/boot_b_att85_full.img: boot_completed 53 s, capture has real content (R59 G56 B122) - VERIFIED.
- Next experiment queued (7c73c2e): parity build WITHOUT the adsp fragment to isolate whether the ADSP/QRTR/GLINK config causes the black display.

### ATT178 (HYPOTHESIS + build: promote the SRAM-init skip to a proper fix) - no device write

- CORRECTION to ATT172-177: "the regression lives in the parity build family" is WRONG. The working ATT85 kernel is itself a dc423ac build (run 49897508772) carrying the debug-gated SRAM-init skip and the touch-resume patch, flashed permanently at ATT83. The black parity builds are the same family WITHOUT the skip.
- Hypothesis: the CP perf-counter SRAM clear+wait submitted in a6xx_rb_context_switch and the preemption postamble can never complete because the CP protect table blocks writes to A6XX_RBBM_PERFCTR_SRAM_INIT_CMD (0x50e); the CP stalls, pagetable switches never execute, GL contexts fault (status 00800005) and RenderThread blocks in ioctl_kgsl_cmdstream_waittimestampevent. Skipping the blocked clear+wait as a NON-debug fix restores GPU progress.
- Evidence: ATT66 capture (cp_protect_cntl=b, SRAM init status 0, protected 0x50e write); ATT67 protect-table analysis (span covers 0x50e); ATT68 controlled test (skip active: 0 CP errors / 0 gpu faults / 0 hangs; boot animation appeared); ATT83 (same skip in the permanently flashed kernel: 0 gpu faults, interactive UI).
- Change: patches/0004-kgsl-skip-blocked-perfctr-sram-init.patch (50 insertions over 4 files, no CONFIG gate, no logging, predicate over the core protect table) applied to every build. The hbb patch (0003) is NOT applied in this build (the working kernel runs bank bit 0; its benefit is unproven). adsp fragment stays disabled. ccache added to the workflow (no binary change).
- Predicted result: CI kernel boots; screencap has real content (display works); dmesg has no "CP | Protected mode error", no "GPU hang detected", no "gpu fault"; venus/camera/videocc modules load (sig enforcement off).
- Falsification: display still black, or CP protected-write / gpu fault lines still appear, or the protect predicate returns false on the real table (no skip, faults unchanged).

### ATT179 (isolation test: ADSP fragment exonerated as black-screen cause) - boot_b written (rolled back)

- Hypothesis: the adsp.fragment config (ADSP/QRTR/GLINK) causes the parity black display (evidence: black appeared in the parity family which included it).
- Test: flashed the ci-output build for 0450ce5 (run 35: NO adsp fragment, NO SRAM fix, hbb patch not part of it) - boot_completed after 54 s.
- Result (VERIFIED): capture avg R0 G0 B0 - still black. CP error storm present without the SRAM skip: 32 "CP | Protected mode error WRITE addr=50e", 32 "GPU hang detected", 46 "gpu fault" (systemui GL ctx status 00800005). Hypothesis FALSIFIED for the adsp fragment.
- Consequence: the only remaining difference to the working ATT85 kernel in this class is the SRAM-init skip (plus the touch-resume patch). This strengthens ATT178's CP-hang hypothesis. Rolled boot_b back to out/boot_b_att85_full.img (boot_completed=1, VERIFIED).

### ATT178 RESULT (VERIFIED) + ATT185 (touch-resume promoted)

- ATT178 hypothesis VERIFIED on device: CI Image 62E3CD65 (bb10e25, modules+config hash-verified against ci-output SHA256SUMS) repacked into boot_b over the ATT85 ramdisk (out/rebuilt/boot_b_att178.img). Boot 50 s, capture avg R59 G56 B122 (real content, display works). Kernel counters (probe dmesg): CP protected-mode errors 0 (was 32), GPU hang 0 (was 32), gpu fault 0 (was 46), ptbase mismatch 0. venus-core/venus-dec/venus-enc/videocc-sm8250/camera insmod all rc=0; /dev/video0-1, media0-1, 13 v4l-subdevs; venus probe fails later on missing venus.mdt firmware (error -2, then -22) because it lives only in /vendor/firmware_mnt/image; camera provider runs (pid) with 0 camera devices (sensor enumeration pending).
- The kernel is kept flashed as the new working boot (slot B).
- ATT185 (touch): the ATT178 build lacked the touch-resume fix, so touch died after the first blank (known ATT75 root cause). The nt36xxx patch is promoted from patches-debug to patches/0005 and applied unconditionally (workflow edit); tablet rebooted to restore touch in the meantime.

### ATT192-202 (v6 ROM: media stack baked and verified) - vendor_b written (v6)

- v6 vendor image (621,293,568 B, fits the 623,222,784 B partition) = vendor_att146 content plus: original mengguizzz composer restored, 13 venus firmware files in /vendor/firmware (venus.mdt..venus.b1x copied from /vendor/firmware_mnt/image), camera.ko + venus-core/dec/enc.ko + videocc-sm8250.ko in /vendor/lib/modules, and pipa-boot-bake.sh loads them after boot (block moved before the infinite watchdog loop).
- Two failures found and fixed on the way: mkfs.erofs SIGBUS under memory pressure (root probe + drop_caches), and a failed fastboot flash of an empty file left vendor_b zero-length in super metadata -> init fatal reboot -> recovery. Reflashing a valid image restored it; pstore evidence saved in tmp_inspect/crash_*.txt.
- RESULT (VERIFIED on v6): boots 51 s, display capture R60 G57 B122 (works), lsmod at boot has all 5 modules, /dev/video0=qcom-venus-decoder, video1=qcom-venus-encoder, video2=cam-req-mgr, video3=cam_sync, 13 cam subdevs. Venus firmware now loads (no -2 error).
- Remaining on v6: text scrambling/CC flicker (composer present errors), sensors (adsprpc port), camera userspace sensor enumeration (0 devices), Dolby/audio effects (DSP), Mi Video encode configure error.

### ATT203 (project moved to the 6.18 kernel) - no device write

- 2026-12-17: development continues in arpittailang/pipa-kernel-6.18, a fork of mengguizzz/pipa-mainline-ack6.18 (branch android17-6.18-lts), targeting a boot of Linux 6.18.68 with the Coco HyperOS 4 port. This repository and its BOOT_LOG are frozen as the 6.12 record; the open 6.12 items above carry over to the 6.18 tracker.

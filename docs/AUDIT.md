# AUDIT - repository B (`mengguizzz/xiaomi-pipa-mainline-android_ack6.12.x`)

Approved audit. Source roles are fixed:

- **A** = ACK `android16-6.12-lts` (clean base)
- **B** = `mengguizzz/xiaomi-pipa-mainline-android_ack6.12.x` (untrusted, audited here)
- **C1** = Official ROM `OS2.0.16.0.UMZMIXM` + MiCode `pipa-t-oss` (hardware truth)
- **C2** = Port ROM HyperOS 4 / Android 17 in `HyperOS4-CypherZZZ_Coco-pipa/` (runtime target)
- **D** = `shuntian-x-oss` (patterns only)
- **E** = mainline SM8250

Approved policy: A + C1-derived vendor fragment. From B take only KGSL (vendor module, audited), the ath11k MHI fix (candidate), and the NT36532 skeleton (rewritten with C1 firmware names). Everything else: REWRITE or REJECT. Zero edits in GKI core files. Charging only via the forward-ported OEM SMB5/BQ2597x/QNOVO5/FG4/DS28E16 stack; `pipa_fg_monitor.c` is banned.

## Base and scope

| Item | Value |
|---|---|
| Base | ACK `android16-6.12-lts`, import commit `650ac00`, upstream `2b5d34ceceb6`, `Makefile` 6.12.119 |
| Exact ACK tag | UNKNOWN (tag lookup returned nothing) |
| Commits after import | 220 |
| Diff entries | 1611 = 1151 M + 457 A + 2 D + 1 R |
| Mode-only changes | 1481 (`100755` -> `100644`) |
| Real content changes | 130 files outside `tools/` and `drivers/kernelsu/` |
| CI | **none** (no `.github/`, 0 Actions runs) |
| Issues / PRs | **none** |

Artifacts: `_ref/B-realpaths.txt`, `_ref/B-log-namestatus.txt`, `_ref/B-real.diff`.

## Change inventory

| Group | Scope | Origin | Quality | Verdict |
|---|---|---|---|---|
| KGSL import | 214 files (`f02f229`) + 3 fixes | Qualcomm downstream QTI/Linux Foundation, SPDX GPL-2.0-only | Large downstream driver; Android Adreno uAPI preserved; not GKI-clean | ACCEPT source, vendor module |
| KernelSU | upstream import, update, `KSU=m` LKM | KernelSU upstream | LKM mode relies on the signing bypass | REWRITE as variant patch series |
| Panel driver | `panel-novatek-nt36532.c` + `PIPA-NT36532-PORT.md` | Archived bring-up repo ("not a verified upstream commit checkout") | Unvalidated DSC, known 0070 failure | REWRITE |
| Display DPU/DSI | ~40 files | Mixed CLO/mainline/original | Device-specific core edits | REWRITE |
| `qcom_scm` | +263 `qcom_scm.c`, +52 `qcom_scm-smc.c` | Downstream CLO | New GPL exports in core; unchecked `__scm`; hardcoded SMC tuple | REWRITE |
| dma-buf / ION | `legacy_ion.c`, `cma_heap.c`, `system_heap.c`, `dma-heap.h` | Original | Limited heap coverage; new exported symbol | REWRITE |
| Power supply | `pipa_fg_monitor.c` (2,430 lines), `nu1665-pipa-hall.c` | Original | Hand-rolled charger/FG, direct SMB5 writes, QC2/PD trials | REJECT (charging), hall after review |
| Scheduler | `fair.c`, `sched-pelt.h` | Original tuning | Generated header hand-edited; global tuning in GKI core | REWRITE / drop |
| OF core | `of/base.c`, `of/platform.c` | Original | Pipa model-string hack in core | REWRITE |
| Module signing | `module/signing.c` | Original | Unsigned module allowed for PID 1 | REJECT |
| USB UDC | `udc/core.c` | Original | UDC rename `a600000.dwc3`; matches ROM cmdline but wrong layer | REWRITE |
| DRM core | `drm_ioctl.c`, `drm_mode_object.c` | Original | QTI process-name hacks + logging | REWRITE |
| USB dwc3 | `dwc3-qcom.c`, `dwc3-core.c`, `dwc3.h` | Mixed | Not fully audited | UNKNOWN |
| Wi-Fi | `ath11k/mhi.c`, `ath11k/pci.c` | Upstream-style | Plausible MHI resume fix, untested | ACCEPT candidate |
| UFS | `ufshcd.c` +94, `ufs-qcom.c` | Unknown | Core file modified | UNKNOWN |
| Audio | `aw88261.c`, `lpass-tx-macro.c`, `q6afe*` | Upstream + original | Binds `awinic,aw88261`; official vendor loads `audio_aw882xx.ko` | REWRITE |
| Touch | 9 Novatek files | Original/archive | Firmware names differ from C1 dtbo | REWRITE |
| Backlight | `ktz8866.c` +64 | Original | No panel-ID pin | UNKNOWN |
| Misc | `socinfo`, `qcom-pon`, `qcom-wdt`, `pinctrl-lpass-lpi`, `fastrpc`, `venus`, `adc-tm`, `arm-smmu-qcom`, `qcom-ipcc` | Mixed | Not audited in depth | UNKNOWN |

## Bug register

| ID | file:line | Severity | Symptom | Fix plan |
|---|---|---|---|---|
| B-01 | `kernel/module/signing.c:94` | HIGH | First module loaded by PID 1 skips signature validation. C1 stock kernel has `MODULE_SIG` unset, so impact today is limited, but the bypass defeats enforcement if it is ever enabled | Remove; load KSU via GKI LKM flow or signed module |
| B-02 | `kernel/sched/sched-pelt.h:5`, `kernel/sched/fair.c:97` | HIGH (GKI) | Hand-edited generated PELT constants (32->16 ms) and base slice 0.7->0.45 ms globally | Revert; regenerate table; tuning via vendor sysctl |
| B-03 | `drivers/clk/clk.c:3066` | HIGH (KMI) | New `EXPORT_SYMBOL_GPL(clk_set_flags)` in GKI core | Vendor clock driver or KMI process |
| B-04 | `drivers/firmware/qcom/qcom_scm.c:1583+` | HIGH | New core GPL exports for camera/GPU/DCVS; `__scm->dev` dereferenced without availability check | Vendor module; guard with `qcom_scm_is_available()` |
| B-05 | `drivers/firmware/qcom/qcom_scm-smc.c:174` | MED | Hardcoded SMC owner/svc/cmd special case for pipa; `pr_info_ratelimited` in SMC path | Implement in QSEE bridge client |
| B-06 | `drivers/of/base.c:413` | MED (GKI) | "xiaomi pipa" model treated as compatible with `xiaomi,pipa`/`qcom,sm8250` | Fix DTB model/compatible |
| B-07 | `drivers/of/platform.c:144` | MED (GKI) | Forces SoC platform device name to `soc` | Board file / init rule |
| B-08 | `drivers/usb/gadget/udc/core.c:1428` | MED | UDC renamed to `a600000.dwc3`. C1 vendor_boot cmdline really does set `androidboot.usbcontroller=a600000.dwc3` | Set controller name in `dwc3-qcom` |
| B-09 | `drivers/gpu/drm/drm_mode_object.c:402` | MED | Skips absent EDID/TILE blobs for `vendor.qti.hard*` processes | Move to msm/QTI display path |
| B-10 | `drivers/gpu/drm/drm_ioctl.c:848` | LOW | `pr_info` in hot ioctl error path | Remove / `pr_debug` |
| B-11 | `fs/exec.c:2034`, `kernel/exit.c:892` | LOW | Unbounded `pr_info` on keystore/qseecom exec/exit | Remove |
| B-12 | `drivers/power/supply/pipa_fg_monitor.c` | HIGH (safety) | Hand-written charger/FG: SMB5 register writes, QC2/PD trials, own JEITA windows | BANNED; use OEM stack |
| B-13 | `arch/arm64/configs/pipa_defconfig` | HIGH | Main build has `KASAN=y`, `KASAN_HW_TAGS=y`, `PANIC_ON_OOPS=y`, `PANIC_TIMEOUT=-1`, `CMDLINE` with `console=ttynull` | Debug variant only |
| B-14 | `sm8250-xiaomi-pipa.dts:1075,1117` | MED | `&pm8150b_vbus` overridden twice; final 1.5 A despite "18W" comment | One definition using C1 values |
| B-15 | `sm8250-xiaomi-pipa.dts:410` | UNKNOWN | `qseecom@82400000` 58 MB `reg` vs 20 MB `memory-region` | Verify against C1 qseecom node |
| B-16 | `sm8250-xiaomi-pipa.dts:791` vs C1 dtbo | HIGH | B uses `awinic,aw88261`; vendor uses `awinic,aw882xx_smartpa` (4x) | Port `audio_aw882xx` contract |
| B-17 | `sm8250-xiaomi-pipa-touch.dtsi` | MED | B firmware `novatek/nt36532_csot.bin`; C1 `novatek_nt36532_m82_fw_csot.bin` | Match C1 names |
| B-18 | `drivers/dma-buf/heaps/legacy_ion.c:9` | MED | Heap IDs 19/27/25 are **validated correct** against `include/uapi/linux/msm_ion.h` (QSECOM_TA/QSECOM/SYSTEM). Remaining defects: only single-bit masks and only 3 of the stock heaps (no camera 20, adsp 22, user-contig 26, audio 28, secure 9/10/14), `qsecom` name typo, `pr_info` per allocation | Extend to all heaps required by vendor HALs; validate masks |
| B-19 | `drivers/dma-buf/heaps/cma_heap.c:371` | HIGH (KMI) | `EXPORT_SYMBOL_GPL(dma_heap_add_cma)` | Keep local or upstream |
| B-20 | repository process | HIGH | No CI, no issues, no test logs; README claims unverified | Mandatory CI gates |
| B-21 | 1481 files | LOW | Executable bits stripped | Restore modes |
| B-22 | `PIPA-NT36532-PORT.md` | HIGH | 0070: ADB but no DSI connector; DSC/picture width unvalidated; dummy refgen supplies | Validate against C1 timings |
| B-23 | `pipa_defconfig` | MED (INFERRED) | `KASAN_HW_TAGS` targets MTE hardware; SM8250 has no MTE | Confirm it builds/boots or drop |
| B-24 | `drivers/ufs/core/ufshcd.c` | UNKNOWN | +94 lines in a GKI core file, not reviewed line by line | Review before any reuse |
| B-25 | `README.md` vs port vendor_boot | MED | "SELinux Enforcing" claim while the port vendor_boot sets `androidboot.selinux=permissive` | Re-test enforcing and document |

## Known failures stated by B

- `README.md`: stale boot-header note, Pogo keyboard "to be tested", partially limited color styles.
- `PIPA-NT36532-PORT.md`: no DSI connector in 0070, missing `CONFIG_I2C_QCOM_GENI` (fixed 0071), dummy refgen supplies, early PLL lock errors, unvalidated DSC.
- No CI or issue history exists.

## Verdict

B is a **useful prototype, not a base and not a reference implementation**. Reusable after audit: KGSL import, a few DTS facts. Not reusable: charger stack, core-kernel hacks, scheduler tuning, module-signing bypass, unvalidated panel work.

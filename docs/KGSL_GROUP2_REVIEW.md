# KGSL Group 2 - static review of the ACK 6.12 import

Read-only source review. **No KGSL build, load, or device test has occurred**, and this
document does not prove that KGSL works on pipa. It does not explain the earlier
black-screen test either.

## Pins and evidence sources

| Item | Value |
|---|---|
| ACK base | `2b5d34ceceb6` (upstream base of the ACK `android16-6.12-lts` tree) |
| KGSL import | `f02f2299129a4d1652e1eb8514524cec67e1cdf0` (214 files, all under `drivers/gpu/msm/`) |
| Reference tree | `8122386ce8264c04c0bc1889320a0f339836a755` |
| C1 | Official ROM `OS2.0.16.0.UMZMIXM`: vendor_boot DTB dump, vendor image |
| C2 | `HyperOS4-CypherZZZ_Coco-pipa/super/super.img`, SHA-256 `82259cb35ce61e3f87edaa3f6779ec041a8a8d2e8ef9e78bae299743669a1a19`, slot B `vendor_b` (EROFS LZ4, read with erofs-utils 1.9.4-gd5534429) |

Labels used: **VERIFIED**, **UNKNOWN**, **INFERRED**, **C1-VERIFIED**, **C2-VERIFIED**, **REF-ONLY**.
Line numbers are from the pinned blobs above.

## 1. Device-tree contract

| Driver | Compatible it matches | ACK DTS | C1 DTB | C2 DTB | REF |
|---|---|---|---|---|---|
| `kgsl-3d` platform driver (`adreno.c:4002-4010`, match `596-599`) | `qcom,kgsl-3d0` | `qcom,adreno-650.2`,`qcom,adreno` (`sm8250.dtsi:2925-2926`) | `qcom,kgsl-3d0`,`qcom,kgsl-3d` | `qcom,kgsl-3d0`,`qcom,kgsl-3d` | `qcom,kgsl-3d0` |
| A6xx GMU driver (`adreno_a6xx_gmu.c:3796-3803`, match `3791-3794`) | `qcom,gpu-gmu` (also rgmu/gen7/gen8) | `qcom,adreno-gmu-650.2`,`qcom,adreno-gmu` (`:2997`) | `qcom,gpu-gmu` | `qcom,gpu-gmu` | `qcom,gpu-gmu` |
| KGSL MMU driver (`kgsl_mmu.c:721-728`) | `qcom,kgsl-smmu-v2`, `qcom,smmu-kgsl-cb` | none | present (+ 2 CBs) | present (+ 2 CBs, 2 GMU CBs) | present (+ 1 CB) |

At the pinned import commit, **no node anywhere under `arch/arm64/boot/dts` matches any of the
four KGSL compatibles** (whole-tree grep), while the C2 vendor_boot DTB contains all of them
(two FDTs; GPU `qcom,chipid` 0x06050002 and 0x06050000). The ACK pipa DTS therefore targets the
mainline Adreno DRM binding (`drivers/gpu/drm/msm/adreno/adreno_device.c:284` matches
`qcom,adreno`), not this KGSL import. Source-level consequence: the KGSL platform device does
not bind, and even if it did, `adreno_probe` would return `-ENODEV` because no components match.

Resource-name contract consumed by the import, compared with C2:

| Property | Import requirement (source) | C2 value | Match |
|---|---|---|---|
| GPU `reg-names` | `kgsl_3d0_reg_memory` (`adreno.c:1360`), optional `cx_dbgc`,`cx_misc`,`isense_cntl` (`1442-1447`) | `kgsl_3d0_reg_memory`,`cx_dbgc`,`rscc`,`isense_cntl`,`qdss_gfx` | partial (rscc/qdss extra, read elsewhere) |
| GPU `interrupt-names` | `kgsl_3d0_irq` (`adreno.c:1252`), optional `freq_limiter_irq` (`1429`) | `kgsl_3d0_irq` | yes |
| GPU `qcom,chipid` | chip-id matching (`adreno.c:539-550`) | 0x06050002 / 0x06050000 | C2-VERIFIED |
| Pwrlevels | `qcom,gpu-pwrlevel-bins` / legacy (`adreno.c:617-837`) | bins (FDT 1) / legacy (FDT 2); ACK DTS uses `operating-points-v2` which KGSL never parses | C2 yes, ACK no |
| GMU `reg-names` | `kgsl_gmu_reg` (`adreno_a6xx_gmu.c:2767`), `rscc` from GPU node (`2895`), `kgsl_gmu_pdc_cfg`/`_seq` (`397-406`) | `kgsl_gmu_reg`,`kgsl_gmu_pdc_cfg`,`kgsl_gmu_pdc_seq`; rscc on GPU node | yes |
| GMU IRQ names | `kgsl_hfi_irq` (`3697-3706`), `kgsl_gmu_irq` (`2977`) | same | yes |
| AOP mailbox | `mboxes`/`mbox-names = "aop"` (`adreno_a6xx_gmu.c:2708-2716`) | present | yes |

The C2 DT contract matches the import; the ACK pipa DTS does not.

## 2. Probe, bind and power control

Call sequence (verified):

```
adreno_probe (adreno.c:3764) -> adreno_add_components (3746) -> component_master_add_with_match (3773)
  master bind: adreno_bind (1544) -> adreno_identify_gpu (568) -> gpucore->gpudev->probe
    a650v2 -> adreno_a6xx_gmu_gpudev (adreno_a6xx.c:2353-2356; adreno-gpulist.h:1335)
    a6xx_gmu_device_probe (adreno_a6xx_gmu.c:3640) -> a6xx_probe_common (adreno_a6xx.c:1952)
      -> adreno_device_probe (adreno.c:1322) -> component_bind_all (1419)
         -> a6xx_gmu_bind (adreno_a6xx_gmu.c:3737) -> a6xx_gmu_probe (2879)
         -> kgsl_mmu_bind (kgsl_mmu.c:632) -> kgsl_iommu_bind (kgsl_iommu.c:2750)
      -> adreno_dispatcher_init (adreno_a6xx_gmu.c:3661)
```

Confirmed source-level asymmetries (VERIFIED in source; impact INFERRED only):

- CX/GX/GMU-CX power domains are attached in `a6xx_gmu_probe` (`adreno_a6xx_gmu.c:2910` via
  `kgsl_pwrctrl_probe_gdscs`) and optionally in `kgsl_pwrctrl_init` (`kgsl_pwrctrl.c:1936,1940`),
  but detached only in `kgsl_pwrctrl_close` (`2026-2035`). `kgsl_device_platform_probe`'s error
  path (`kgsl.c:5260-5267`) does not call close, and `adreno_unbind` early-returns after a
  failed `adreno_device_probe` (`adreno.c:1539`, `1584-1585`), so these attachments leak on
  probe failure.
- `kgsl_pwrctrl_init` discards the return values of the gdsc attach helpers (`1936`,`1940`),
  swallowing `-EPROBE_DEFER`.
- `register_pm_notifier` (`adreno.c:1516`) has no `unregister_pm_notifier` anywhere in the import.
- `adreno_add_components` leaks an OF-node reference when a matching node is unavailable
  (`adreno.c:3757-3758`).
- `adreno_dispatcher_init` leaks its kobject reference if `kobject_init_and_add` fails
  (`adreno_dispatch.c:2726-2729`); dispatcher sysfs files have no explicit remover.
- `kgsl_iommu_setup_context` dereferences `of_find_device_by_node` without a NULL check and has
  `FIXME` comments for missing `platform_device_put` on error paths (`kgsl_iommu.c:2502-2503`,
  `2520-2553`, `2650-2651`).

## 3. GMU firmware and HFI

Firmware requested by the driver (names from `adreno-gpulist.h:1345-1347`):

| Filename | Request site | Loading |
|---|---|---|
| `a650_gmu.bin` | `adreno_a6xx_gmu.c:1766-1767` | `request_firmware`, custom block stream parsed at `1780-1801` and loaded to ITCM/DTCM at `838-882` |
| `a650_sqe.fw` | `adreno_a6xx.c:1340` -> `adreno.c:84` | `request_firmware`, raw SQE microcode |
| `a650_zap.mdt` | `adreno_a6xx.c:1206` -> `adreno.c:117` -> `kgsl_util.c:131` | `request_firmware` + `qcom_mdt_load` (PAS 13) + `qcom_scm_pas_auth_and_reset` |

C2 `vendor_b` firmware inventory (C2-VERIFIED presence, sizes only): `a650_gmu.bin` 41548 B,
`a650_sqe.fw` 31632 B, `a650_zap.mdt` 6860 B, `.b00` 148 B, `.b01` 6712 B, `.b02` 1676 B,
`.elf` 13964 B. C1 has the same names; the C2 `a650_zap.b01` is not byte-identical to C1's copy
(different SHA-256), so C1 blobs must never be substituted. Binary compatibility is UNKNOWN.

The MDT program headers were parsed read-only: with `qcom_mdt_get_size` semantics
(`drivers/soc/qcom/mdt_loader.c:109-138`), the required size is **0x1000 bytes**, which fits the
**0x2000** `pil_gpu_region@8681a000` (C1/C2 DT). The loadable segment is `QCOM_MDT_RELOCATABLE`,
so it is placed at the region base.

HFI: three 4 KiB queues in GMU kernel memory (`adreno_a6xx_hfi.c:17-21`, `218-232`), response
timeout 1000 ms (`adreno_hfi.h:450`), version check only warns on mismatch
(`adreno_a6xx_hfi.c:563-601`), and `a6xx_hfi_stop` only clears state and disables AXI
(`754-762`). No signature/hash validation of GMU or SQE firmware exists in this path.

Zap ownership: `a6xx_rb_start` always calls the zap loader for a650 (`adreno_a6xx.c:1206`) and
treats failure as fatal (`1207-1208`). The C2 DTB instead configures `qcom,kgsl-hyp`
(`qcom,pil-tz-generic`, `a650_zap`, PAS 13) and has **no `zap-shader` node**, so the imported
loader would return `-ENODEV` (`kgsl_util.c:113-124`) against the C2 DT unless a zap-shader
child is added. Pinned ACK has no `qcom,pil-tz-generic` driver.

## 4. SMMU and context banks

`kgsl_iommu.c` directly maps and programs the SMMU register block (IDR1 `749-761`, CB/SCTLR/FSR/
RESUME/TTBR0 `1218-1269`, `1738-1768`, `1894-1970`) and depends on downstream-only interfaces:

| Symbol/header | In pinned ACK |
|---|---|
| `<linux/qcom-iommu-util.h>`, `<linux/qcom-io-pgtable.h>` | absent |
| `struct qcom_io_pgtable_info` | absent |
| `adreno_smmu_priv::pgtbl_info` | absent (upstream `include/linux/adreno-smmu-priv.h:63-70` has only cookie/get_ttbr1_cfg/set_ttbr0_cfg/get_fault_info/set_stall/resume_translation) |
| `qcom_iommu_set_fault_model`, `qcom_iommu_get_context_bank_nr`, `qcom_iommu_get_asid_nr` | absent |
| `qcom_alloc_io_pgtable_ops`, `qcom_free_io_pgtable_ops`, `qcom_arm_lpae_map_sg`, `qcom_arm_lpae_unmap_pages` | absent |
| `qcom_iommu_set_secure_vmid`, `qcom_skip_tlb_management` | absent |
| `qcom_scm_kgsl_set_smmu_aperture`, `qcom_scm_kgsl_set_smmu_lpac_aperture` | absent |
| `IO_PGTABLE_QUIRK_QCOM_USE_LLC_NWA` | absent |

Verdict recorded in the review: **BLOCKED BY PROTECTED-CORE DEPENDENCY** under the current
no-core-edit policy. ACK's `arm-smmu-qcom.c` does support the SM8250 SMMU and the Adreno impl
(SID-0 context bank allocation, `100-253`, `480-600`), but it owns the same register block that
`kgsl_iommu.c` tries to program.

## 5. C2 userspace ABI (libgsl / libion)

C2 `vendor_b` libraries (C2-VERIFIED metadata):

| Path | Size | SHA-256 |
|---|---|---|
| `/lib64/libgsl.so` | 2138440 | `11fc829863cc459721d60cb0e53539e2a855c38ece8fdd757527b3cb3112e3af` |
| `/lib64/libion.so` | 18536 | `573366d8a46029d00c6b850554378b5a791d29582037d3c26829fff02c0d9e15` |
| `/lib64/egl/libGLESv2_adreno.so` | 4507896 | `f901c9afe004186c117804fd818b80f4f36dd4cd34b96cfa2af17f548360c435` |
| `/lib64/hw/vulkan.adreno.so` | 2233744 | `349522441e6c6a405080b8d9a17f748287bbed386ee8eec195d8bef22b6d86bc` |

- `libgsl.so` imports `ion_open`, `ion_alloc_fd`, `ion_close` and contains `/dev/kgsl-3d0`.
- GLES and Vulkan both import `libgsl.so` (including `gsl_shared_memory_alloc`,
  `gsl_ion_heap_id_mask`, `gsl_memory_alloc_pure`).
- `ion_alloc_fd` call sites: `gsl_shared_memory_alloc` (mask = caller argument),
  `gsl_memory_alloc_null_ion` (**mask 0xFFFFFFFF**, align 0, flags 0), and
  `ioctl_kgsl_ION_memory_alloc` (mask = caller argument). Reachability and purpose are UNKNOWN.
- `libion.so` issues `ION_IOC_ALLOC` (24-byte `0xC0184900`, matching `include/uapi/linux/ion.h`),
  `ION_IOC_FREE` `0xC0044901`, MAP/SHARE/IMPORT/SYNC `0xC0084902/4/5/7`, HEAP_QUERY
  `0xC0184908`, ABI_VERSION `0x80044909`.

ACK `drivers/dma-buf/heaps/legacy_ion.c` implements only ALLOC, HEAP_QUERY and ABI_VERSION,
accepts only `heap_id_mask == BIT(19)` or `BIT(27)`, and is not enabled in the available
pre-KGSL `pipa.config` (`DMABUF_HEAPS_CMA=n`). If the proven `0xFFFFFFFF` mask reached it, the
result is `-EINVAL` (`legacy_ion.c:32-39`), but whether that path executes is UNKNOWN. Other
legacy requests return `-ENOTTY` (`84-86`). No secure heap evidence was recovered.

C2 userspace configuration evidence: `ueventd.rc` exposes `/dev/kgsl-3d0` and the KGSL
perfcounter sysfs; `powerhint.json`, `commonresourceconfigs.xml` and `init.qcom.post_boot.sh`
target `/sys/class/kgsl/kgsl-3d0/*`. Which process opens the device is UNKNOWN. No GPU kernel
module exists in C2 (`modules.load` empty; only three unrelated `.ko`), so KGSL built-in is
INFERRED, not proven.

## 6. What remains open

- Exact ION masks and call reachability (needs an unstripped libgsl or matching vendor source).
- Final KGSL-enabled kernel config.
- KMI membership for the exact build (`gki/aarch64/abi.stg` in the pinned tree is the only ABI
  artifact; several required symbols are exported but not listed there).
- Decisions on protected-core changes and KMI additions (none approved).

# KGSL go/no-go decision brief

Consolidated from the completed static reviews (see `docs/KGSL_GROUP2_REVIEW.md`).
No KGSL build, load, or device test has occurred. The earlier black-screen test has no
attributable 6.12 log and remains **unexplained**; nothing here attributes it to KGSL,
SMMU, ION or any other subsystem.

## Facts established (static evidence only)

- C2 vendor provenance is Xiaomi pipa integration on an Android 17 mustang-based vendor build.
- C2 DT provides the full downstream KGSL/GMU/SMMU/context-bank contract and `kgsl-hyp`
  (`qcom,pil-tz-generic`, `a650_zap`, PAS 13) with no `zap-shader` child.
- C2 userspace has KGSL-oriented libraries and configuration (`/lib64/libgsl.so` references
  `/dev/kgsl-3d0`; GLES/Vulkan import libgsl; ueventd/powerhint/perf target KGSL nodes).
- C2 firmware files for GMU, SQE and zap are present; the zap image (0x1000) fits the 0x2000
  region. C2 and C1 zap blobs are not identical and must not be substituted.
- The imported SMMU path needs downstream headers/APIs that do not exist in pinned ACK and
  programs registers owned by `arm-smmu`.
- The imported zap/PIL path needs non-KMI MDT/SCM exports and an undefined
  `qcom_scm_pas_shutdown_retry`; ACK has no `qcom,pil-tz-generic` driver.
- ION: `libgsl` uses ACK's exact 24-byte `ION_IOC_ALLOC`; one call site passes `0xFFFFFFFF`,
  which ACK's shim rejects if reached. Other masks are unknown.

## Unresolved unknowns

- Runtime KGSL/userspace use and which process opens `/dev/kgsl-3d0`.
- ION mask values and reachability; secure heap needs; final KGSL config.
- KMI membership for the exact build.
- Whether the SMMU/SCM paths can be adapted without core edits.
- UFS wrapped-key/ICE compatibility with Android 17.

## Blockers

| Area | Blocker | Static review can resolve? | Needs a decision? | Needs a device test? |
|---|---|---|---|---|
| UFS wrapped-key/ICE | No 6.12 wrapped-key audit; ICE/supply values known from C1 only | Partly (source review) | Acceptability of loss | Yes |
| KGSL/SMMU + CB | Missing downstream IOMMU APIs; register ownership conflict | No | Protected-core exception | Yes |
| GMU/HFI | `cmd_db_read_addr` non-KMI; GMU boot unproven | Partly | KMI addition or adaptation | Yes |
| zap/PIL/SCM | Non-KMI MDT/SCM; undefined shutdown helper; no PIL driver | Partly | Core/KMI exception or PIL delegation | Yes |
| KMI/module build | Exact ABI/config unresolved | Partly | KMI additions; built-in vs module | Build later |
| ION + secure heaps | Masks unknown; shim covers 2 heaps only | No | Contract or feature loss | Yes |
| C2 userspace/firmware | No proven runtime opener; firmware path unknown | Partly | - | Yes |
| Early-boot logging | No 6.12 log; pstore decision | Config only | Enable pstore? | Yes |

## Options (not selected)

**A. Pause Android 17 kernel-port work; retain the tested 4.19 path; research only.**
No new technical risk; no GPU acceleration on 6.12. Nothing further is required except a
decision. No working 6.12 kernel is promised.

**B. Continue strictly under no-protected-core/no-new-KMI policy; mark blocked features unsupported.**
Keeps the policy but likely leaves GPU acceleration unavailable: SMMU blocked, zap blocked or
delegated to a PIL driver ACK lacks, ION contract unresolved. Requires a bounded feasibility
review of a generic-API rewrite and acceptance of feature loss.

**C. Narrowly scoped protected-core/KMI exceptions after security, ABI, maintenance and source review.**
Closest to the vendor design but increases security and maintenance exposure. Requires exact
downstream IOMMU/SCM source (not present anywhere in the workspace), a KMI symbol list, and an
approved exception. This is not an approval to implement.

## Decisions requested

1. Overall option: **A**, **B**, or **C**?
2. May protected-core changes be considered (now)? **Yes / No**
3. May KMI additions be considered? **Yes / No**
4. If the GPU/SMMU/ION paths remain blocked, is loss of GPU acceleration acceptable? **Yes / No**
5. If wrapped-key/ICE support cannot be matched, is that acceptable? **Yes / No**

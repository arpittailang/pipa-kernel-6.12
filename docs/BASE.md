# BASE - pinned A source and config verification

## Pin

| Item | Value | Evidence |
|---|---|---|
| ACK repo | `https://android.googlesource.com/kernel/common` | official |
| Branch | `android16-6.12-lts` | approved project base |
| Snapshot commit | `2b5d34ceceb6` (Linux 6.12.119) | [B:650ac00 import message] - INFERRED that this is the exact ACK commit B imported |
| Exact LTS tag | **UNRESOLVED** | `git ls-remote --tags` lookup returned nothing in this session |
| Vendor snapshot used for local greps | B's import commit `650ac00` tree | `_ref/B.git` |

Resolve the tag before the first CI run:

```
git ls-remote --tags https://android.googlesource.com/kernel/common "android16-6.12*" | grep 6.12.119
```

Then replace the line above with the exact tag. The commit SHA is the authoritative pin meanwhile.

## Toolchain

The ACK prebuilt clang version is **OPEN**: it must be read from the pinned A release's prebuilts and recorded here before CI is enabled. Do not invent a version.

## Config verification against A (gki_defconfig at `650ac00`)

Method: grep the Kconfig blobs of the pinned snapshot and `arch/arm64/configs/gki_defconfig` (`_ref/A_gki_defconfig.txt`).

| Symbol | Defined at | A gki_defconfig | Action |
|---|---|---|---|
| `MEMCG` | `init/Kconfig:1030` | `=y` (line 33), `MEMCG_V1=y` (line 34) | present |
| `MEMCG_SWAP` | **does not exist** in 6.12 `init/Kconfig`/`mm/Kconfig` | n/a | **do not add** (removed upstream) |
| `PSI` | `init/Kconfig:696` | `=y` (line 18) | present |
| `INCREMENTAL_FS` | `fs/incfs/Kconfig:1` | `=y` (line 729) | present (earlier report claim was wrong) |
| `DM_USER` | `drivers/md/Kconfig:692` | not set | add only if required (C3 has it) |
| `DMABUF_HEAPS` | `drivers/dma-buf/heaps/Kconfig` | `=y` (line 645) | present |
| `DMABUF_HEAPS_SYSTEM` | `drivers/dma-buf/heaps/Kconfig:1` | not set | add as module if the ION shim needs it |
| `DMABUF_HEAPS_CMA` | `drivers/dma-buf/heaps/Kconfig:8` | not set | add as module if the ION shim needs it |

Android 17 references: `android16-6.12` is supported for Android 17 (source.android.com/docs/core/architecture/kernel/android-common); vendor API level is date-based (source.android.com/docs/core/architecture/api-flags); Memory Limiter requires cgroup v2 memory + PSI (source.android.com/docs/core/perf/memory-limiter).

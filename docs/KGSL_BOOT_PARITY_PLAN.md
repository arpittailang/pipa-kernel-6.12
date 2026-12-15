# KGSL boot-parity plan - Phases 2 to 5

Consolidated report for the boot-parity milestone. Phase 1 (upstream reference
set) is summarised in this file's appendix; the full Phase 1 data is in the
session report and in `docs/KGSL_GROUP2_REVIEW.md` / `docs/KGSL_DECISION_BRIEF.md`.

Status of upstream boot: **USER-REPORTED CONFIRMED** (user, 2026-12-15).
No pasted log or lockscreen evidence exists in the repository yet, so this is
recorded as the user's statement, not as independently VERIFIED artifact
evidence. Nothing in this document claims that *our* build boots.

Policy for this milestone (approved by the user; to be committed to
`docs/DECISIONS.md`): use mengguizzz's tree as the baseline, including its
core edits and built-in KGSL. The previous no-protected-core/no-KMI rule is
suspended for this milestone only and is not removed permanently. Flashing is
only after backups plus a verified fastboot/recovery path, and is always done
by the user, never by the agent. Success requires pasted evidence.

---

## Phase 2 - Baseline decision

### Decision: (a) Fork the author's exact release state, then apply minimal local changes.

Rationale, with evidence:

| Evidence | Value | Label |
|---|---|---|
| Author's released kernel is a full ACK 6.12 build (`6.12.119-android16-6-g3a452cfdd7ca-ab2026120101-4k`) | IKCONFIG from `boot-no_ksu.img` | VERIFIED |
| Author's config enables the full target stack (`QCOM_KGSL=y`, `ARM_SMMU=y`, `ARM_SMMU_QCOM=y`, `DRM_MSM` display-only, thin LTO, 4K pages) | IKCONFIG | VERIFIED |
| Author's vendor_boot DTB carries the downstream KGSL/GMU/SMMU nodes | parsed FDT, 1428 nodes | VERIFIED |
| Author's kernel reportedly boots | user statement | USER-REPORTED |
| Our pre-KGSL config differs on compiler, LTO, SMMU, KGSL, display and signing | `_ref/artifact/pipa.config` vs IKCONFIG | VERIFIED |

Porting that delta into our tree (option b) would require reproducing KGSL,
SMMU, display and toolchain changes before the first boot test, with no
working intermediate state. Forking his state gives a known-good starting
point and keeps every later difference bisectable.

### Baseline pin

- **Primary pin: `dc423ac5e0cd1c7a963ab5974c6ef1925aa660f0`** - `main` at the time
  the `14.12.2026-r1` release was published (2026-12-14T11:13:49Z; release at 11:27:42Z).
  The release itself targets `main`, not a commit, so the exact release commit is
  **UNKNOWN**; this is the closest known commit.
- **Fallback pin: `8122386ce8264c04c0bc1889320a0f339836a755`** - the commit already
  inspected in the local object store (2026-12-14T10:14:33Z).
- The released images (boot/dtbo/vendor_boot, hash-verified) are the authoritative
  boot artifacts regardless of the source pin.

### Licence and attribution

- The kernel source carries GPL-2.0 licensing (`COPYING` and `LICENSES/` exist;
  per-file SPDX `GPL-2.0-only`). GitHub's API reports `NOASSERTION` because there is
  no top-level `LICENSE` file it recognizes - not because the code is unlicensed.
- Keep every copyright notice in his tree intact. Our changes are added as
  separate commits/patches and offered back as pull requests.
- Do not commit proprietary blobs or our signing key.

---

## Phase 3 - CI for the parity build (GitHub Actions)

All builds in GitHub Actions. The workflow below is a plan, not an installed
file. It uses his exact toolchain and his exact released config (extracted from
IKCONFIG), with **our own** module-signing key.

### 3.1 Kernel build

Toolchain: Ubuntu clang 20.1.8 + LLD 20.1.8 (from `apt.llvm.org` for Ubuntu 24.04).

```yaml
name: parity-build
on:
  workflow_dispatch:
    inputs:
      ref_sha:
        description: Upstream commit to build (default dc423ac5e0cd1c7a963ab5974c6ef1925aa660f0)
        required: true
        default: dc423ac5e0cd1c7a963ab5974c6ef1925aa660f0
permissions:
  contents: read
jobs:
  build:
    runs-on: ubuntu-24.04
    timeout-minutes: 180
    steps:
      - uses: actions/checkout@v4
      - name: Fetch upstream baseline
        run: |
          git clone --filter=blob:none https://github.com/mengguizzz/xiaomi-pipa-mainline-android_ack6.12.x kernel
          git -C kernel checkout ${{ inputs.ref_sha }}
      - name: Toolchain (clang/lld 20.1.8)
        run: |
          wget -qO- https://apt.llvm.org/llvm-sha256-key.asc | sudo gpg --dearmor -o /usr/share/keyrings/llvm.gpg
          echo "deb [signed-by=/usr/share/keyrings/llvm.gpg] http://apt.llvm.org/noble/ llvm-toolchain-noble-20 main" | sudo tee /etc/apt/sources.list.d/llvm.list
          sudo apt-get update
          sudo apt-get install -y clang-20 lld-20 llvm-20 bc bison flex libssl-dev libelf-dev lz4 zstd cpio libdw-dev
          echo "/usr/lib/llvm-20/bin" >> $GITHUB_PATH
          clang --version
      - name: Install our signing key (secret)
        env:
          MODULE_SIG_KEY_B64: ${{ secrets.MODULE_SIG_KEY_B64 }}
        run: |
          mkdir -p kernel/certs
          printf '%s' "$MODULE_SIG_KEY_B64" | base64 -d > kernel/certs/signing_key.pem
          chmod 600 kernel/certs/signing_key.pem
      - name: Configure (author's released config)
        run: |
          cd kernel
          cp ../configs/parity.config .config
          scripts/config --set-str MODULE_SIG_KEY "certs/signing_key.pem"
          scripts/config --set-val MODULE_SIG_FORCE y
          make LLVM=1 ARCH=arm64 olddefconfig
      - name: Build kernel
        run: cd kernel && make LLVM=1 ARCH=arm64 -j$(nproc) Image
      - name: Build external camera drivers against this kernel
        run: |
          git clone https://github.com/mengguizzz/xiaomi-pipa-external-drivers-ack6.12.x external
          make -C kernel M=$PWD/external/camera modules \
            CAMERA_KERNEL_ROOT=$PWD/external/camera KERNEL_ROOT=$PWD/kernel MODNAME=camera
      - name: Gates
        run: |
          bash scripts/check_release_config.sh kernel/.config
          bash scripts/check_protected_paths.sh kernel || true   # informational for this milestone
          sha256sum kernel/arch/arm64/boot/Image
          clang --version > toolchain.log; ld.lld --version >> toolchain.log
      - uses: actions/upload-artifact@v4
        with:
          name: parity-kernel
          path: |
            kernel/arch/arm64/boot/Image
            kernel/arch/arm64/boot/dts/qcom/*.dtb
            kernel/.config
            external/camera/*.ko
            toolchain.log
```

`configs/parity.config` = the author's config extracted from the released
Image's IKCONFIG (239,985 bytes); it is GPL kernel configuration and can be
committed. Our key replaces his `certs/signing_key.pem`; his key is never used.

### 3.2 Packaging

a. **boot.img** - his `boot-no_ksu.img` with only the kernel replaced:
   - `unpack_bootimg.py --boot_img boot-no_ksu.img` at pinned mkbootimg
     `d2bb0af5ba6d3198a3e99529c97eda1be0b5a093` (already used by our CI).
   - Take the exact `mkbootimg` arguments printed by unpack, replace `--kernel`
     with our `Image.gz` (gzip, as his boot contains a gzip Image), leave
     `--ramdisk`, cmdline and every header field unchanged.
   - Validate by re-unpacking: all fields equal to his except kernel
     size/hash; record both.
b. **dtbo.img and vendor_boot.img** - his release images, unmodified
   (SHA-256 `b4eea024...` and `5e521ac5...`). No DTB change is needed for parity.
c. **vendor_dlkm** - filesystem and layout must be established first:
   - The C2 super image I parsed contains only `odm_b, vendor_b, system_b,
     system_ext_b, product_b` - **no vendor_dlkm logical partition** (VERIFIED).
     `/vendor_dlkm` and `/odm_dlkm` exist as directories inside `vendor_b`.
   - Before packaging, the user must run in recovery:
     `ls -l /dev/block/by-name | grep -i dlkm` and
     `mount | grep -i dlkm`.
   - If `vendor_dlkm` is a separate partition: build a raw ext4 image of the
     same size, install the modules plus `modules.load`/`modules.dep`.
   - If it is part of `vendor`: this needs a super/vendor image change - warn
     and decide before touching it. Do not touch `super` without an explicit
     go.
d. Outputs are uploaded as private artifacts. Proprietary C2 blobs are never
   published; GPL sources stay public next to any shared binaries.

### 3.3 Gates

Checksums of every artifact; release-config gate (no ttynull, no KASAN);
protected-path report (informational); toolchain and config logs; boot image
round-trip validation.

---

## Phase 4 - Staged test plan (user-run, no adb)

Before every stage: on the PC run `fastboot devices` and note whether the
device enumerates. Record screen state, duration and USB visibility for any
failure.

### Stage 0 - Backups and restore path (recovery terminal, microSD)

Back up everything that can be written later. Dynamic partitions are safest
backed up as the whole super image.

```sh
# In OrangeFox terminal. First identify names:
ls -l /dev/block/by-name/
cat /proc/partitions
mkdir -p /external_sd/kgsl_backup
# Boot-critical partitions (both slots):
for p in boot_a boot_b dtbo_a dtbo_b vendor_boot_a vendor_boot_b vbmeta_a vbmeta_b vbmeta_system_a vbmeta_system_b vbmeta_vendor_a vbmeta_vendor_b persist; do
  dd if=/dev/block/by-name/$p of=/external_sd/kgsl_backup/$p.img
  sha256sum /dev/block/by-name/$p /external_sd/kgsl_backup/$p.img
done
# Dynamic partitions: dump the entire super as the backup (check free space first):
df -h /external_sd
dd if=/dev/block/by-name/super of=/external_sd/kgsl_backup/super.img
sha256sum /dev/block/by-name/super /external_sd/kgsl_backup/super.img
sync
```

Restore (fastboot/fastbootd):

```sh
fastboot flash boot_a boot_a.img
fastboot flash dtbo_a dtbo_a.img
fastboot flash vendor_boot_a vendor_boot_a.img
fastboot flash vbmeta_a vbmeta_a.img
fastboot reboot fastboot      # fastbootd for logical partitions
fastboot flash vendor_a vendor_a.img
fastboot flash odm_a odm_a.img
fastboot set_active a
```

Keep the backups until the milestone is closed.

### Stage 1 - fastboot boot the author's UNMODIFIED boot.img (no writes)

```sh
fastboot boot boot-no_ksu.img
```

Note: `fastboot boot` uses the supplied boot image, but the flashed
vendor_boot DTB/DTBO remain in force.

| Outcome | Meaning |
|---|---|
| Lockscreen | His kernel works with the currently flashed vendor stack |
| Boot animation loop | Likely module signature mismatch (his vendor_dlkm vs his kernel key) or vendor mismatch |
| Black screen / no USB | Early kernel/DTB/display failure; nothing can be concluded yet |
| Fastboot still visible | Bootloader rejected or boot returned to fastboot |

### Stage 2 - fastboot boot OUR rebuilt boot.img (no writes)

```sh
fastboot boot our-boot.img
```

If the bootloader refuses (`fastboot boot` disabled), skip to Stage 3.

### Stage 3 - Flash to the INACTIVE slot (writes, only on explicit go)

```sh
fastboot getvar current-slot            # e.g. a -> target b
fastboot flash dtbo_b dtbo.img
fastboot flash vendor_boot_b vendor_boot.img
fastboot flash boot_b our-boot.img
fastboot set_active b
fastboot reboot
```

Rollback: `fastboot set_active a; fastboot reboot`.

### Stage 4 - vendor / odm / vendor_dlkm swap (only if needed)

Use fastbootd logical partitions and the inactive slot. AVB: if verification
fails, the documented options are his vbmeta image or
`fastboot flash vbmeta --disable-verity --disable-verification vbmeta.img`.
Warn before doing either. Do not touch `super` directly.

### Boot-animation-loop branch

Wait at least 10 minutes, then force-reboot to recovery, copy pstore to
microSD (below), restore the previous slot, reboot, and report.

### Retrieving pstore before it can be overwritten

```sh
# In recovery terminal, BEFORE flashing anything else:
mount -t pstore pstore /sys/fs/pstore 2>/dev/null || true
ls -l /sys/fs/pstore/
cp /sys/fs/pstore/* /external_sd/kgsl_backup/pstore_$(date +%s)/ 2>/dev/null
sync
```

Limits: a panic before ramoops registration (e.g., DTB/decompression failure)
leaves no record; a completely dead device (no USB, no fastboot) can still
have ramoops in memory, readable from recovery. Report only what is actually
there.

---

## Phase 5 - Converge and harden

1. **Bisect our differences** from the baseline, one change per patch:
   localversion, clang/LTO, display config (`DRM_MSM_DISPLAY_ONLY`),
   SMMU/KGSL config, DTB source, module signing, our ramoops patch.
   Keep a `CHANGELOG.md` and re-test after each step.
2. **Regression checklist** after every boot: display, touch, Wi-Fi, BT,
   audio, charging, thermal, GPU, suspend/resume.
3. **Keep the stable 4.19 + KernelSU build as the fallback** until the 6.12
   milestone is closed.
4. **Promotion criteria** (not claimed now): 48 h uptime, 200 sleep/wake
   cycles, and a thermal test.
5. **Root variants** (KernelSU / KernelSU-Next / SukiSU-Ultra, optional SUSFS)
   only after boot parity, as a separate patch layer.

---

## Appendix - Phase 1 reference data (condensed)

- Release `14.12.2026-r1`, 2026-12-14T11:27:42Z, assets `boot-no_ksu.img`
  (SHA-256 `0efd90c0...4265e`), `dtbo.img` (`b4eea024...e9e82`),
  `vendor_boot.img` (`5e521ac5...563a`), plus two root `.ko` files.
- Kernel: `6.12.119-android16-6-g3a452cfdd7ca-ab2026120101-4k`,
  Ubuntu clang 20.1.8 + LLD 20.1.8, thin LTO, 4K pages.
- boot.img: header v3, empty cmdline, gzip Image, recovery-style ramdisk.
- vendor_boot: header v3, no vendor ramdisk, 238,404-byte downstream DTB,
  cmdline includes `firmware_class.path=/vendor/firmware`.
- dtbo: 13 SM8250 board overlays (pipa = entry 9), no GPU nodes.
- External drivers repo: camera-only source; KGSL/USB/UFS/audio stay in the
  main kernel; no published vendor_dlkm layout or load order.

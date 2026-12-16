#!/usr/bin/env bash
# Static check for the debug-only KGSL fault-capture experiment.
# Confirms the patch targets the A650/A6xx path, is config-guarded, and that
# the release configuration leaves the option disabled.
set -euo pipefail

patch="${1:-patches-debug/0002-kgsl-fault-capture.patch}"
cfg="${2:-configs/parity.config}"
fail=0

check() {
  if ! grep -q "$1" "$2"; then
    echo "FAIL: $3" >&2
    fail=1
  fi
}

check 'drivers/gpu/msm/adreno_a6xx\.c' "$patch" 'patch does not instrument the A650/A6xx CP callback'
check 'A6XX_CP_PROTECT_CNTL' "$patch" 'CP protection control register not captured in the a6xx path'
check 'A6XX_RBBM_PERFCTR_SRAM_INIT_STATUS' "$patch" 'perf-counter SRAM init status not captured'
check 'kgsl-fault-capture: pt ctx=' "$patch" 'pagetable-switch capture missing'
check 'a6xx_perfctr_sram_init_blocked' "$patch" 'protect-table capability check missing'
check 'a6xx_protect_range_covers' "$patch" 'protect-span predicate missing'
check 'a6xx_protect_range_selftest' "$patch" 'source-level self-test missing'
check 'perfctr SRAM init skipped' "$patch" 'skip log line missing'
check 'adreno_a6xx_preempt\.c' "$patch" 'preemption postamble site not guarded'
check 'config QCOM_KGSL_FAULT_CAPTURE' "$patch" 'Kconfig symbol missing from the patch'
check 'if IS_ENABLED(CONFIG_QCOM_KGSL_FAULT_CAPTURE)' "$patch" 'instrumentation is not config-guarded'
check '#if IS_ENABLED(CONFIG_QCOM_KGSL_FAULT_CAPTURE)' "$patch" 'instrumentation is not an #if guard'

if grep -q 'CONFIG_QCOM_KGSL_FAULT_CAPTURE=y' "$cfg"; then
  echo "FAIL: release config enables QCOM_KGSL_FAULT_CAPTURE" >&2
  fail=1
fi

if [ "$fail" -eq 0 ]; then
  echo "OK: fault-capture patch targets the a6xx (A650) path, is config-guarded and the release config is clean."
fi
exit "$fail"

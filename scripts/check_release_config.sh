#!/usr/bin/env bash
# Reject release configs that must never ship (B-13).
set -euo pipefail
cfg="$1"
fail=0
check() {
  if grep -Eq "$1" "$cfg"; then
    echo "RELEASE-CONFIG VIOLATION: $2" >&2
    grep -nE "$1" "$cfg" >&2
    fail=1
  fi
}
check '^CONFIG_KASAN=y' 'KASAN must not be in a release config'
check '^CONFIG_KASAN_HW_TAGS=y' 'tag-based KASAN (B-23) must not be in a release config'
check '^CONFIG_PANIC_TIMEOUT=-1' 'PANIC_TIMEOUT=-1 must not be in a release config'
check '^CONFIG_CMDLINE=".*ttynull' 'console=ttynull must not be in a release config'
check '^CONFIG_LOCKDEP=y' 'lockdep must not be in a release config'
check '^CONFIG_KMEMLEAK=y' 'kmemleak must not be in a release config'
exit "$fail"

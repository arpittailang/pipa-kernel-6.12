#!/usr/bin/env bash
# Fail if a patch touches GKI-protected paths (approved policy). Usage: check_protected_paths.sh <kernel-dir> [base-rev]
set -euo pipefail
k="${1:?kernel dir}"
base="${2:-$(git -C "$k" rev-parse HEAD~1)}"
protected='^(drivers/of/|kernel/sched/|kernel/module/|drivers/gpu/drm/[^/]+\.(c|h)$|include/drm/|drivers/usb/gadget/udc/|drivers/clk/clk\.c$|drivers/firmware/qcom/|drivers/dma-buf/|drivers/ufs/core/)'
bad=$(git -C "$k" diff --name-only "$base"... | grep -E "$protected" || true)
if [ -n "$bad" ]; then
  echo "PROTECTED-PATH VIOLATION:" >&2
  echo "$bad" >&2
  echo "Stop and request approval with a written justification." >&2
  exit 1
fi
echo "protected-path check: clean"

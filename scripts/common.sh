#!/usr/bin/env bash
# Shared settings and safety guard for all sg- scripts
set -euo pipefail
export SG_CLUSTER="sg-cluster"
export SG_REGISTRY="sg-registry"
export SG_REG_PORT="24000"
export SG_CTX="kind-sg-cluster"

sg_guard() {
  local cur
  cur="$(kubectl config current-context 2>/dev/null || true)"
  if [ "$cur" != "$SG_CTX" ]; then
    echo "REFUSING: kube context is '$cur', expected '$SG_CTX'" >&2
    exit 1
  fi
}

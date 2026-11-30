#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
kind delete cluster --name "$SG_CLUSTER" || true
docker rm -f "$SG_REGISTRY" >/dev/null 2>&1 || true
echo "removed cluster $SG_CLUSTER and registry $SG_REGISTRY"

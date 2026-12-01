#!/usr/bin/env bash
# Removes ONLY what this project created. Needs --yes.
set -uo pipefail
source "$(dirname "$0")/common.sh"
[ "${1:-}" = "--yes" ] || { echo "dry run. Re-run with --yes to delete: cluster $SG_CLUSTER, container $SG_REGISTRY, localhost:${SG_REG_PORT}/sg-* images, ~/.config/sg"; exit 0; }
kind delete cluster --name "$SG_CLUSTER" 2>&1 | tail -1
docker rm -f "$SG_REGISTRY" >/dev/null 2>&1 && echo "removed container $SG_REGISTRY"
docker images --format '{{.Repository}}:{{.Tag}}' | grep -E "^(localhost:${SG_REG_PORT}/sg-|sg-demo:ci)" | xargs -r docker rmi -f >/dev/null 2>&1
rm -rf "$HOME/.config/sg" /tmp/sgtest /tmp/sgun /tmp/sgnosbom /tmp/sgtamper /tmp/sgrot /tmp/attacker /tmp/sg-newkeys /tmp/tagpod.yaml
kubectl config delete-context "$SG_CTX" >/dev/null 2>&1
echo "cleanup done"

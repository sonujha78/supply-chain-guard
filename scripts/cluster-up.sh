#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/common.sh"

# 1. local registry
if [ "$(docker inspect -f '{{.State.Running}}' "$SG_REGISTRY" 2>/dev/null || true)" != "true" ]; then
  docker rm -f "$SG_REGISTRY" >/dev/null 2>&1 || true
  docker run -d --restart=unless-stopped --name "$SG_REGISTRY" \
    -p "127.0.0.1:${SG_REG_PORT}:5000" registry:2 >/dev/null
  echo "registry started on localhost:${SG_REG_PORT}"
fi

# 2. kind cluster (1 control-plane + 1 worker), containerd told about the registry
if ! kind get clusters 2>/dev/null | grep -qx "$SG_CLUSTER"; then
  cat <<KIND | kind create cluster --name "$SG_CLUSTER" --config=-
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
containerdConfigPatches:
- |-
  [plugins."io.containerd.grpc.v1.cri".registry]
    config_path = "/etc/containerd/certs.d"
nodes:
- role: control-plane
- role: worker
KIND
fi

# 3. per-node registry config: localhost:24000 inside nodes -> sg-registry:5000
REG_DIR="/etc/containerd/certs.d/localhost:${SG_REG_PORT}"
for node in $(kind get nodes --name "$SG_CLUSTER"); do
  docker exec "$node" mkdir -p "$REG_DIR"
  cat <<TOML | docker exec -i "$node" cp /dev/stdin "$REG_DIR/hosts.toml"
[host."http://${SG_REGISTRY}:5000"]
TOML
done

# 4. connect registry to kind network
if [ "$(docker inspect -f '{{json .NetworkSettings.Networks.kind}}' "$SG_REGISTRY")" = "null" ]; then
  docker network connect kind "$SG_REGISTRY"
fi

kubectl config use-context "$SG_CTX" >/dev/null
sg_guard
kubectl wait --for=condition=Ready nodes --all --timeout=120s
echo "OK: cluster $SG_CLUSTER + registry localhost:${SG_REG_PORT} ready"

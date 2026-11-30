#!/usr/bin/env bash
# Adds a socat sidecar to the Kyverno admission controller: pod localhost:24000 -> sg-registry:5000
set -euo pipefail
source "$(dirname "$0")/common.sh"; sg_guard
REG_IP="$(docker inspect "$SG_REGISTRY" --format '{{.NetworkSettings.Networks.kind.IPAddress}}')"
if kubectl -n kyverno get deploy kyverno-admission-controller -o jsonpath='{.spec.template.spec.containers[*].name}' | grep -qw registry-bridge; then
  echo "bridge already present"; exit 0
fi
kubectl -n kyverno patch deploy kyverno-admission-controller --type=json -p "[
 {\"op\":\"add\",\"path\":\"/spec/template/spec/containers/-\",\"value\":{
  \"name\":\"registry-bridge\",\"image\":\"alpine/socat:latest\",
  \"args\":[\"TCP6-LISTEN:${SG_REG_PORT},ipv6-v6only=0,fork,reuseaddr\",\"TCP4:${REG_IP}:5000\"],
  \"resources\":{\"limits\":{\"cpu\":\"50m\",\"memory\":\"32Mi\"}},
  \"securityContext\":{\"runAsNonRoot\":true,\"runAsUser\":65534,\"allowPrivilegeEscalation\":false,\"capabilities\":{\"drop\":[\"ALL\"]}}}}]"
kubectl -n kyverno rollout status deploy/kyverno-admission-controller --timeout=180s

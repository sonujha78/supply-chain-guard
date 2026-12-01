#!/usr/bin/env bash
# Reads REAL cluster state: every running pod image -> digest, signature valid?, SBOM attestation?
set -uo pipefail
source "$(dirname "$0")/common.sh"; sg_guard
set +e
PUB="${1:-keys/cosign.pub}"
OUT=reports
TMP="$(mktemp)"

kubectl get pods -A -o json | jq -r '
  .items[] | select(.status.phase=="Running") |
  .metadata.namespace as $ns | .metadata.name as $p | . as $pod |
  .status.containerStatuses[]? | . as $cs |
  ([$pod.spec.containers[] | select(.name==$cs.name) | .image][0]) as $specimg |
  [$ns,$p,$cs.name,$specimg,$cs.imageID] | @tsv' > "$TMP"

echo "[]" > "$OUT/verification.json"
{
echo "# Supply Chain Guard: verification report"
echo
echo "Generated: $(date -u +%Y-%m-%dT%H:%M:%SZ) from cluster context \`$(kubectl config current-context)\`"
echo
echo "| Namespace | Pod | Image | Digest | Signed | SBOM |"
echo "|---|---|---|---|---|---|"
} > "$OUT/verification.md"

total=0; signed=0; sbom=0; external=0
while IFS=$'\t' read -r ns pod cname image imageid; do
  case "$ns" in kube-system|kyverno|local-path-storage|kube-public|kube-node-lease) continue;; esac
  total=$((total+1))
  digest="${imageid##*@}"
  repo="${image%%[:@]*}"
  # image like localhost:24000/sg-demo:1.0.0 -> strip tag/digest carefully
  repo="$(echo "$image" | sed -E 's/@sha256:[a-f0-9]+$//; s/:[^:\/]+$//')"
  ref="${repo}@${digest}"
  s="no"; b="no"
  if cosign verify --key "$PUB" --insecure-ignore-tlog=true "$ref" >/dev/null 2>&1; then s="yes"; signed=$((signed+1)); fi
  if cosign verify-attestation --key "$PUB" --insecure-ignore-tlog=true --type cyclonedx "$ref" >/dev/null 2>&1; then b="yes"; sbom=$((sbom+1)); fi
  case "$repo" in localhost:24000/*) ;; *) external=$((external+1));; esac
  echo "| $ns | $pod | \`$repo\` | \`${digest:0:19}...\` | $s | $b |" >> "$OUT/verification.md"
  jq --arg ns "$ns" --arg pod "$pod" --arg image "$repo" --arg digest "$digest" --arg s "$s" --arg b "$b" \
     '. += [{namespace:$ns,pod:$pod,image:$image,digest:$digest,signed:($s=="yes"),sbom:($b=="yes")}]' \
     "$OUT/verification.json" > "$TMP.j" && mv "$TMP.j" "$OUT/verification.json"
done < "$TMP"

{
echo
echo "**Summary:** $total workload container(s), $signed signed, $sbom with SBOM attestation, $external from outside sg-registry."
echo
echo "Kube-system, kyverno and local-path-storage namespaces are excluded (same as the policies)."
} >> "$OUT/verification.md"
rm -f "$TMP"
cat "$OUT/verification.md"

#!/usr/bin/env bash
# usage: scripts/release.sh <version> [key-file]
# Rebuilds app/, scans, refuses to sign on fixable CRITICAL, signs by digest, attaches SBOM attestation.
set -euo pipefail
source "$(dirname "$0")/common.sh"
source ~/.config/sg/cosign.env

VER="${1:?usage: release.sh <version> [key]}"
KEY="${2:-keys/cosign.key}"
IMG="localhost:${SG_REG_PORT}/sg-demo"
mkdir -p reports/sbom

echo "[1/6] hadolint"
hadolint app/Dockerfile

echo "[2/6] build"
docker build --provenance=false --sbom=false --build-arg APP_VERSION="$VER" -t "$IMG:$VER" app/

echo "[3/6] scan gate (fixable CRITICAL must be 0)"
if ! trivy image -q --exit-code 1 --severity CRITICAL --ignore-unfixed "$IMG:$VER"; then
  echo "REFUSING TO SIGN: scan failed" >&2
  exit 1
fi

echo "[4/6] push"
docker push -q "$IMG:$VER" >/dev/null
DIGEST="$(curl -sI -H 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
  "http://localhost:${SG_REG_PORT}/v2/sg-demo/manifests/$VER" | tr -d '\r' | awk -F': ' 'tolower($1)=="docker-content-digest"{print $2}')"
[ -n "$DIGEST" ] || { echo "could not read digest from registry" >&2; exit 1; }
DIGEST_REF="${IMG}@${DIGEST}"
echo "$DIGEST_REF" | tee reports/last-release.txt

echo "[5/6] sign by digest"
cosign sign --key "$KEY" --use-signing-config=false --tlog-upload=false --yes "$DIGEST_REF"

echo "[6/6] SBOM + attestation"
SBOM="reports/sbom/sg-demo-$VER.cdx.json"
syft "$DIGEST_REF" -o cyclonedx-json="$SBOM" -q
cosign attest --key "$KEY" --use-signing-config=false --tlog-upload=false --yes \
  --type cyclonedx --predicate "$SBOM" "$DIGEST_REF"

cosign verify --key "${KEY%.key}.pub" --insecure-ignore-tlog=true "$DIGEST_REF" >/dev/null && echo "verify signature: OK"
cosign verify-attestation --key "${KEY%.key}.pub" --insecure-ignore-tlog=true --type cyclonedx "$DIGEST_REF" >/dev/null && echo "verify SBOM attestation: OK"
echo "RELEASED: $DIGEST_REF"

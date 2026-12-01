#!/usr/bin/env bash
# S1 clean signed image admitted | S2 unsigned rejected | S3 public registry rejected
set -uo pipefail
source "$(dirname "$0")/common.sh"; sg_guard
set +e   # denied drills are expected failures, do not abort
OUT=reports/drills
SIGNED="$(cat reports/last-release.txt)"
UNSIGNED="localhost:24000/sg-unsigned@sha256:7523b9caf8ee58a35e307d0739d7497753c85ebd4656e15c8c0a0d942a85db60"

pod() { cat <<YAML
apiVersion: v1
kind: Pod
metadata: {name: $1, namespace: $2}
spec:
  securityContext: {runAsNonRoot: true}
  containers:
    - {name: c, image: "$3", resources: {limits: {cpu: 100m, memory: 64Mi}}}
YAML
}

echo "### S1: signed + SBOM image, prod, by digest (expect ADMITTED, Running)" | tee $OUT/S1.txt
pod s1-clean prod "$SIGNED" | kubectl apply -f - 2>&1 | tee -a $OUT/S1.txt
kubectl -n prod wait --for=condition=Ready pod/s1-clean --timeout=60s 2>&1 | tee -a $OUT/S1.txt
kubectl -n prod get pod s1-clean -o wide 2>&1 | tee -a $OUT/S1.txt
kubectl -n prod delete pod s1-clean --ignore-not-found >/dev/null

echo; echo "### S2: unsigned image, prod (expect DENIED by sg-verify-signature)" | tee $OUT/S2.txt
pod s2-unsigned prod "$UNSIGNED" | kubectl apply -f - 2>&1 | tee -a $OUT/S2.txt

echo; echo "### S3: nginx from docker.io, dev (expect DENIED by sg-allowed-registry)" | tee $OUT/S3.txt
pod s3-public dev "nginx:1.27" | kubectl apply -f - 2>&1 | tee -a $OUT/S3.txt

echo
verdict() { if grep -q "$2" "$OUT/$1.txt"; then echo "$1: PASS"; else echo "$1: FAIL"; fi; }
verdict S1 "condition met"
verdict S2 "no signatures found"
verdict S3 "sg-allowed-registry" | tee -a $OUT/verdicts.txt
kubectl get pods -A 2>/dev/null | grep -E "s1-|s2-|s3-" || echo "(no leftover drill pods)"

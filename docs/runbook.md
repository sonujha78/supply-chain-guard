# Runbook

## Prerequisites
docker, kind, kubectl, helm, cosign (v3), trivy, syft, hadolint, jq, python3.
Minimum: ~8 GB free RAM (kind 2 nodes + Kyverno, 1 replica each).

## One-time setup
    mkdir -p ~/.config/sg && chmod 700 ~/.config/sg
    echo "export COSIGN_PASSWORD='$(openssl rand -base64 24 | tr -d '=+/')'" > ~/.config/sg/cosign.env
    chmod 600 ~/.config/sg/cosign.env
    source ~/.config/sg/cosign.env
    (cd keys && cosign generate-key-pair)

## Bring up
    ./scripts/cluster-up.sh
    helm repo add kyverno https://kyverno.github.io/kyverno/ && helm repo update
    helm install kyverno kyverno/kyverno -n kyverno --create-namespace \
      --set admissionController.replicas=1 --set backgroundController.replicas=1 \
      --set cleanupController.replicas=1 --set reportsController.replicas=1 --wait
    ./scripts/kyverno-registry-bridge.sh      # re-run after every cluster-up (registry IP can change)
    kubectl create ns prod; kubectl label ns prod sg-env=prod
    kubectl create ns dev;  kubectl label ns dev  sg-env=dev
    ./scripts/render-policies.sh Audit        # first Audit, then Deny
    ./scripts/render-policies.sh Deny

## Release an image
    ./scripts/release.sh 1.0.0                # lint, build, scan gate, sign by digest, SBOM attest

## Drills and report
    ./scripts/drill-basic.sh                  # S1-S3
    ./scripts/verify-report.sh                # reports/verification.md + .json

## Tear down
    ./scripts/cleanup.sh --yes

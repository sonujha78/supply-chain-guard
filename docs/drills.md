# Drill commands

S1 to S3 are scripted: `./scripts/drill-basic.sh`. The others were run as the commands below. Expected results are in `scenarios/`, raw output in `reports/drills/`.

Helpers used in the snippets:

```bash
source ~/.config/sg/cosign.env
dg() { curl -sI -H 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
  "http://localhost:24000/v2/$1/manifests/$2" | tr -d '\r' | awk -F': ' 'tolower($1)=="docker-content-digest"{print $2}'; }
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
```

## S2: unsigned image

Build and push an image, do not sign it, deploy it in `dev` (where only the signature rule applies):

```bash
docker build -q --provenance=false --sbom=false -t localhost:24000/sg-unsigned:1.0.0 /tmp/sgun
docker push -q localhost:24000/sg-unsigned:1.0.0
pod s2-unsigned dev "localhost:24000/sg-unsigned@$(dg sg-unsigned 1.0.0)" | kubectl apply -f -
```

## S4: tampered tag

```bash
ORIG=$(dg sg-demo 1.0.0)
docker build -q --provenance=false --sbom=false -t localhost:24000/sg-demo:1.0.0 /tmp/sgtamper   # different content, same tag
docker push -q localhost:24000/sg-demo:1.0.0
pod s4-tampered dev "localhost:24000/sg-demo:1.0.0" | kubectl apply -f -                       # denied
# restore the legitimate tag
docker pull -q "localhost:24000/sg-demo@${ORIG}" && docker tag "localhost:24000/sg-demo@${ORIG}" localhost:24000/sg-demo:1.0.0
docker push -q localhost:24000/sg-demo:1.0.0
```

## S7: tag in prod and dev

```bash
pod s7-prod-tag prod "localhost:24000/sg-demo:1.0.0" | kubectl apply -f -   # denied by sg-require-digest
pod s7-dev-tag  dev  "localhost:24000/sg-demo:1.0.0" | kubectl apply -f -   # admitted
```

## S8: attacker key

```bash
mkdir -p /tmp/attacker && (cd /tmp/attacker && COSIGN_PASSWORD=attacker cosign generate-key-pair)
REF="localhost:24000/sg-unsigned@$(dg sg-unsigned 1.0.0)"
COSIGN_PASSWORD=attacker cosign sign --key /tmp/attacker/cosign.key --use-signing-config=false --tlog-upload=false --yes "$REF"
pod s8-attacker dev "$REF" | kubectl apply -f -                              # denied
```

## S9: key rotation

```bash
mkdir -p /tmp/sg-newkeys && (cd /tmp/sg-newkeys && COSIGN_PASSWORD="$NEWPASS" cosign generate-key-pair)
NEW_REF="localhost:24000/sg-rot@$(dg sg-rot 1.0.0)"      # image built and pushed as sg-rot:1.0.0
COSIGN_PASSWORD="$NEWPASS" cosign sign --key /tmp/sg-newkeys/cosign.key --use-signing-config=false --tlog-upload=false --yes "$NEW_REF"

# before: old-key image admitted, new-key image denied
# rotate:
./scripts/render-policies.sh Deny /tmp/sg-newkeys/cosign.pub
# after: new-key image admitted, old-key image denied
# rotate back:
./scripts/render-policies.sh Deny
```

## S10: Kyverno down

Graceful scale-down (fail-open, webhook configs removed):

```bash
kubectl -n kyverno scale deploy kyverno-admission-controller --replicas=0
kubectl get validatingwebhookconfigurations -o json | jq '[.items[].webhooks[]? | select([.rules[]?.resources[]?] | index("pods"))] | length'   # 0
pod s10-bad dev "localhost:24000/sg-unsigned@..." | kubectl apply -f -       # created (bypass)
kubectl -n kyverno scale deploy kyverno-admission-controller --replicas=1
```

Crash-style outage (fail-closed, webhook configs kept):

```bash
kubectl -n kyverno patch svc kyverno-svc --type=json -p '[{"op":"add","path":"/spec/selector/sg-break","value":"yes"}]'
pod s10-crash dev "localhost:24000/sg-unsigned@..." | kubectl apply -f -     # rejected: failed calling webhook
kubectl -n kyverno patch svc kyverno-svc --type=json -p '[{"op":"remove","path":"/spec/selector/sg-break"}]'
```

## Report with rogue pods

Policies were switched to Audit for a minute so an unsigned pod and a public `nginx` pod could run, then `./scripts/verify-report.sh` was executed, the rogue pods were deleted and policies went back to Deny.

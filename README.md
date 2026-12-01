# Supply Chain Guard

[![ci](https://github.com/sonujha78/supply-chain-guard/actions/workflows/ci.yml/badge.svg)](https://github.com/sonujha78/supply-chain-guard/actions/workflows/ci.yml)
![license](https://img.shields.io/badge/license-MIT-blue)
![cost](https://img.shields.io/badge/cost-%240-brightgreen)
![scenarios](https://img.shields.io/badge/scenarios-10%2F10%20passing-brightgreen)

**Only images that are built by us, scanned, signed and pinned by digest are allowed to run.**

A small, fully local, zero-cost software supply chain security pipeline. A demo service image is linted, scanned for vulnerabilities, gets an SBOM, is signed with cosign and pushed to a local registry. A local Kubernetes cluster (kind) runs Kyverno, which admits only images that are signed by our key, come from our registry, are pinned by digest (in prod) and run as non-root. Everything else is rejected at deploy time with a clear message.

Everything here was run for real. Every drill has its expected result committed **before** the drill ran (see `scenarios/` and the git history), and the actual output is saved in `reports/drills/`.

---

## Table of contents

1. [Why this exists](#1-why-this-exists)
2. [Architecture](#2-architecture)
3. [What is enforced](#3-what-is-enforced)
4. [Tech stack and versions](#4-tech-stack-and-versions)
5. [Repository layout](#5-repository-layout)
6. [Quick start](#6-quick-start)
7. [Step by step: how it was built (build log)](#7-step-by-step-how-it-was-built-build-log)
8. [Attack drills and results](#8-attack-drills-and-results)
9. [Verification report from live cluster state](#9-verification-report-from-live-cluster-state)
10. [Bugs and findings along the way](#10-bugs-and-findings-along-the-way)
11. [Key management](#11-key-management)
12. [Failure modes: what happens when Kyverno is down](#12-failure-modes-what-happens-when-kyverno-is-down)
13. [Design decisions (the open questions)](#13-design-decisions-the-open-questions)
14. [Known gaps and honest limits](#14-known-gaps-and-honest-limits)
15. [Definition of Done](#15-definition-of-done)
16. [Interview prep](#16-interview-prep)
17. [Clean-up](#17-clean-up)
18. [License](#18-license)

---

## 1. Why this exists

Typical problems in a team that builds and runs images with no checks:

| Problem | How this project answers it |
|---|---|
| Nobody knows what is inside the images | Syft generates a CycloneDX **SBOM** for every release, attached to the image as a signed attestation |
| Images with known critical CVEs reach prod | **Trivy** gate: CI and `release.sh` fail on any CRITICAL that has a fix |
| Anyone can run any image from any public registry (typosquatting) | **sg-allowed-registry**: only `localhost:24000` images may run |
| Tags are mutable | **sg-require-digest** in prod, and signatures are bound to the digest |
| Dockerfiles run as root on unpinned base images | hadolint in CI, **sg-disallow-root** at admission |
| No proof of who built what | **cosign** signature verified by Kyverno at admission |

---

## 2. Architecture

### 2.1 End to end flow

```mermaid
flowchart LR
    DEV["Developer<br/>pull request"] --> CI

    subgraph GH["GitHub Actions (CI gate)"]
        CI["hadolint<br/>trivy config<br/>build<br/>trivy image gate<br/>syft SBOM"]
    end

    CI -->|green, merge| REL

    subgraph LOCAL["Your machine (all local, all free)"]
        REL["scripts/release.sh<br/>rebuild, scan gate,<br/>push, sign by digest,<br/>attest SBOM"]
        KEY[("cosign.key<br/>private, never in git")]
        REG[("sg-registry<br/>registry:2<br/>localhost:24000")]
        REL --> REG
        KEY -.signs.-> REL

        subgraph KIND["kind cluster: sg-cluster (1 control plane + 1 worker)"]
            API["kube-apiserver"]
            KYV["Kyverno admission controller<br/>+ socat registry bridge"]
            PODS["Pods in prod / dev"]
            API -->|AdmissionReview| KYV
            KYV -->|allow or deny| API
            API --> PODS
        end

        KYV -->|pull signature + SBOM attestation<br/>via localhost:24000| REG
        PODS -.kubelet pulls image.-> REG
    end

    PUB["cosign.pub<br/>(committed)"] -.embedded in policy.-> KYV
```

### 2.2 What happens when someone runs `kubectl apply`

```mermaid
sequenceDiagram
    autonumber
    participant U as User
    participant A as kube-apiserver
    participant K as Kyverno
    participant R as sg-registry

    U->>A: create Pod (image)
    A->>K: AdmissionReview
    K->>K: sg-allowed-registry (localhost:24000 only?)
    K->>K: sg-disallow-latest / sg-disallow-root
    K->>K: sg-require-digest (prod only)
    K->>R: fetch signature for image
    R-->>K: cosign signature
    K->>K: verify with project public key
    K->>R: fetch SBOM attestation (prod only)
    R-->>K: in-toto attestation (CycloneDX)
    K-->>A: allow, or deny with the rule name in the message
    A-->>U: pod created, or error
```

---

## 3. What is enforced

| Policy | Kind | Scope | Rule |
|---|---|---|---|
| `sg-verify-signature` | ImageValidatingPolicy | all namespaces except system | Image must carry a valid cosign signature from the project key |
| `sg-require-sbom` | ImageValidatingPolicy | `sg-env=prod` | Image must carry a signed CycloneDX SBOM attestation |
| `sg-allowed-registry` | ValidatingPolicy (CEL) | all namespaces except system | Only images from `localhost:24000/` |
| `sg-require-digest` | ValidatingPolicy (CEL) | `sg-env=prod` | Image must be referenced as `@sha256:...`, not by tag |
| `sg-disallow-latest` | ValidatingPolicy (CEL) | all namespaces except system | Explicit tag that is not `latest`, or a digest |
| `sg-disallow-root` | ValidatingPolicy (CEL) | all namespaces except system | `runAsNonRoot: true`, not privileged, not `runAsUser: 0` |

Excluded namespaces (so the cluster cannot lock itself out): `kube-system`, `kyverno`, `kube-public`, `kube-node-lease`, `local-path-storage`.

CI rules: fail on Dockerfile lint warnings (hadolint), fail on HIGH/CRITICAL Dockerfile misconfigurations, fail on any CRITICAL vulnerability that has a fix (`--ignore-unfixed`). HIGH findings are reported, not blocking.

All policies were first applied in **Audit** mode, then switched to **Deny** with `./scripts/render-policies.sh Deny`.

---

## 4. Tech stack and versions

Everything free, everything local.

| Tool | Version used | Role |
|---|---|---|
| Docker | 29.1.3 | build, local registry container |
| kind | v0.30.0 (node image kindest/node v1.34.0) | local Kubernetes |
| kubectl | v1.35.11 | cluster access |
| Helm | v4.3.2 | install Kyverno |
| Kyverno | chart 3.10.0, app v1.20.0 | admission policy engine |
| cosign | v3.1.3 | sign and verify, SBOM attestation |
| Trivy | 0.76.2 | CVE and Dockerfile misconfiguration scan |
| Syft | 1.57.2 | SBOM (CycloneDX JSON) |
| hadolint | 2.15.1 | Dockerfile lint |
| Python | 3.14 (host), 3.13-slim-bookworm (image) | scripts, demo service |
| GitHub Actions | free tier | CI gate |

Host used for the build: Ubuntu, 14 GiB RAM, about 7 GiB available with cluster plus Kyverno running. Documented minimum: about 8 GB free RAM.

---

## 5. Repository layout

```
.
├── app/
│   ├── server.py                  demo service (stdlib only): /healthz, /version
│   ├── Dockerfile                 pinned slim base, non-root uid 10001
│   └── .dockerignore
├── .github/workflows/ci.yml       CI gate: hadolint, trivy, build, SBOM artifact
├── .hadolint.yaml
├── policy/
│   ├── 01-verify-signature.yaml   ImageValidatingPolicy
│   ├── 02-validating.yaml         registry, latest, digest, root (ValidatingPolicy)
│   └── 03-require-sbom.yaml       ImageValidatingPolicy (prod)
├── keys/
│   └── cosign.pub                 public key only. Private key is never in git
├── scripts/
│   ├── common.sh                  settings + kube-context safety guard
│   ├── cluster-up.sh              registry + kind cluster, one command
│   ├── cluster-down.sh            tear down cluster + registry
│   ├── kyverno-registry-bridge.sh socat sidecar so Kyverno can reach the registry
│   ├── render-policies.sh         apply policies in Audit or Deny, inject public key
│   ├── release.sh                 lint, build, scan gate, push, sign by digest, SBOM attest
│   ├── drill-basic.sh             drills S1 to S3
│   ├── verify-report.sh           verification report from live cluster state
│   └── cleanup.sh                 removes only what this project created
├── scenarios/                     expected results (written BEFORE the drills) + actuals
├── reports/
│   ├── drills/                    raw output of every drill
│   ├── sbom/                      CycloneDX SBOM of the released image
│   ├── verification-clean.*       report, healthy cluster
│   ├── verification-with-rogue.*  report with an unsigned and a public-registry pod
│   └── last-release.txt           digest reference of the released image
└── docs/                          runbook, key management, failure modes, drill commands
```

---

## 6. Quick start

Prerequisites: `docker kind kubectl helm cosign trivy syft hadolint jq python3`. Docker must be usable without sudo.

```bash
git clone https://github.com/sonujha78/supply-chain-guard.git
cd supply-chain-guard
```

**1. Signing key (once).** The password lives outside the repo.

```bash
mkdir -p ~/.config/sg && chmod 700 ~/.config/sg
echo "export COSIGN_PASSWORD='$(openssl rand -base64 24 | tr -d '=+/')'" > ~/.config/sg/cosign.env
chmod 600 ~/.config/sg/cosign.env
source ~/.config/sg/cosign.env
(cd keys && cosign generate-key-pair)   # creates cosign.key (ignored by git) and cosign.pub
```

**2. Cluster and registry (one command).**

```bash
./scripts/cluster-up.sh
```

**3. Kyverno (1 replica each, low memory).**

```bash
helm repo add kyverno https://kyverno.github.io/kyverno/ && helm repo update
helm install kyverno kyverno/kyverno -n kyverno --create-namespace \
  --set admissionController.replicas=1 --set backgroundController.replicas=1 \
  --set cleanupController.replicas=1 --set reportsController.replicas=1 --wait
./scripts/kyverno-registry-bridge.sh     # re-run after every cluster-up
```

**4. Namespaces and policies (Audit first, then Deny).**

```bash
kubectl create ns prod && kubectl label ns prod sg-env=prod
kubectl create ns dev  && kubectl label ns dev  sg-env=dev
./scripts/render-policies.sh Audit
./scripts/render-policies.sh Deny
```

**5. Release a signed image.**

```bash
./scripts/release.sh 1.0.0
```

**6. Try it.**

```bash
# admitted: signed + SBOM, by digest, prod
IMG=$(cat reports/last-release.txt)
kubectl -n prod run demo --image="$IMG" --overrides='{"spec":{"securityContext":{"runAsNonRoot":true}}}'

# rejected: public registry
kubectl -n dev run nginx --image=nginx:1.27
```

**7. Drills and report.**

```bash
./scripts/drill-basic.sh       # S1 to S3
./scripts/verify-report.sh     # reports/verification.md + .json
```

Every script that talks to the cluster first checks that the kube context is `kind-sg-cluster` and refuses otherwise.

---

## 7. Step by step: how it was built (build log)

Built over two days. Each milestone was committed and pushed separately.

### M1: cluster, registry, demo service

- `scripts/cluster-up.sh` creates the `sg-registry` container (`registry:2` on `127.0.0.1:24000`) and the kind cluster `sg-cluster` (1 control plane + 1 worker).
- containerd on each node is told that `localhost:24000` means `http://sg-registry:5000` (`/etc/containerd/certs.d/localhost:24000/hosts.toml`), and the registry is connected to the `kind` Docker network. That way pods can pull `localhost:24000/...` images, exactly the same name you use on the host.
- Demo service: a tiny Python stdlib HTTP server (no pip dependencies, so the image stays small and clean) with `/healthz` and `/version`.
- Proof: a Deployment using `localhost:24000/sg-demo:1.0.0` became Ready and `/version` returned `{"version": "1.0.0"}`.

### M2: hardened image and Dockerfile lint

- Base `python:3.13-slim-bookworm`, system user `uid/gid 10001`, `USER 10001:10001`, no cache or bytecode, `.dockerignore`.
- Image size 44 MB. `docker run ... id` printed `uid=10001(sg)`. hadolint passes.
- Builds use `--provenance=false --sbom=false` so the pushed artifact is a single clean manifest (see finding F1).

### M3: CI scan and SBOM

`.github/workflows/ci.yml` runs on every pull request and push to main:

1. hadolint on the Dockerfile
2. `trivy config` (fail on HIGH/CRITICAL misconfigurations)
3. build the image
4. `trivy image` JSON report, plus a printed HIGH/CRITICAL summary
5. **gate**: `trivy image --exit-code 1 --severity CRITICAL --ignore-unfixed`
6. Syft CycloneDX SBOM
7. upload `trivy-report.json` and `sbom.cdx.json` as the artifact `sg-demo-scan-and-sbom`

Green run on main. Local result: 0 vulnerabilities on Debian 12.15 with 97 packages.

CI was then **made to fail on purpose** twice (scenarios S5 and S6 below), using a throwaway branch and PR that was closed, never merged.

### M4: signing

- `cosign generate-key-pair`; password from `~/.config/sg/cosign.env` (outside the repo); `keys/*` ignored except `cosign.pub`.
- `scripts/release.sh <version>`:
  1. hadolint
  2. build
  3. Trivy scan gate. **Refuses to sign if the scan fails**
  4. push, then read the digest straight from the registry
  5. `cosign sign` by digest
  6. Syft SBOM, then `cosign attest --type cyclonedx`
  7. verify both signature and attestation
- Released digest: `localhost:24000/sg-demo@sha256:6bdbd76967ad0f16fc11a24bbccc444bf28a6a5df85b23b614ff5ace6f94b79b`.

### M5: admission policy

- Kyverno installed with Helm, one replica per controller.
- First attempt with the classic `ClusterPolicy` was **rejected by Kyverno 1.20** (legacy types are no longer accepted), so the policy was rewritten as an `ImageValidatingPolicy` after reading the schema with `kubectl explain` (no guessing).
- First Deny test failed for the wrong reason: Kyverno could not reach `localhost:24000` (finding F4). Fixed with a socat sidecar.
- Result: unsigned denied by `sg-verify-signature`, signed admitted.

### M6: all policies

- Four CEL `ValidatingPolicy` objects (registry, latest, digest, root) plus `sg-require-sbom`.
- Found and fixed the `mutateDigest` bypass of the digest rule (finding F5) using a control experiment (always-false expression), then `messageExpression` to print what Kyverno actually sees.

### M7: attack drills

All 10 scenarios run and recorded (section 8). Drill commands are in [`docs/drills.md`](docs/drills.md).

### M8: reports, key rotation, docs

- `scripts/verify-report.sh` reads the live cluster and writes Markdown and JSON.
- Key rotation drill (S9), docs, `cleanup.sh`, this README.

---

## 8. Attack drills and results

For every scenario the expected result was written and committed first (`scenarios/NN-*.md`, commit "expected results for all 10 scenarios (written before drills)"). Then the drill was run and the actual result recorded.

| # | Scenario | Expected | Actual | Status |
|---|---|---|---|---|
| S1 | Clean image, signed + SBOM, deployed to prod by digest | Admitted, running | Admitted, Pod `1/1 Running` | PASS |
| S2 | Image in sg-registry, not signed | Rejected, names signature rule | Denied by `sg-verify-signature`: `no signatures found`. In prod the first message came from `sg-require-sbom` (see F6) | PASS |
| S3 | `nginx` from docker.io | Rejected, names registry rule | Denied by `sg-allowed-registry` | PASS |
| S4 | Signed tag overwritten with different content | Rejected, new content has no valid signature | Tag `sg-demo:1.0.0` moved from digest `6bdbd769...` to `513d5083...`. Deploy by tag denied by `sg-verify-signature` | PASS |
| S5 | Old base image with fixable critical CVEs, CI on PR | CI fails, names CVE, package, fixed version | CI red at **Trivy gate**. `python:3.8.0-slim-buster` (Debian 10.2): 25 fixable CRITICAL. Example: `CVE-2022-1664` dpkg `1.19.7` fixed in `1.19.8` | PASS |
| S6 | PR uses root user and `latest` base | CI fails, names rule | CI red at **hadolint**: `DL3007` (latest tag) and `DL3002` (last USER root). Later steps skipped | PASS |
| S7 | Prod Deployment/Pod by tag | Rejected by digest rule. Same image by tag allowed in dev | prod + tag denied by `sg-require-digest`. dev + tag admitted | PASS |
| S8 | Image signed with attacker key | Rejected, unknown key | Denied: `accepted signatures do not match threshold, Found: 0, Expected 1` | PASS |
| S9 | Key rotation | New admitted, old rejected | Before: old-key image admitted, new denied. After applying the new public key: new admitted, old denied. Rotated back afterwards | PASS |
| S10 | Kyverno down | Documented behaviour, running pods untouched, self recovery | Two failure modes found (section 12). Running pods untouched, automatic recovery | PASS |

Example denial messages (exactly as returned by the API server):

```
Policy sg-allowed-registry failed: sg-allowed-registry: only images from localhost:24000 (sg-registry) are allowed
```
```
Policy sg-require-digest failed: sg-require-digest: in prod, images must be referenced by digest (@sha256:...), not by tag
```
```
Policy sg-verify-signature failed: ... attestor "sgkey": failed to verify cosign signatures: no signatures found
```
```
Policy sg-require-sbom failed: ... required predicate type https://cyclonedx.org/bom not found, found [https://sigstore.dev/cosign/sign/v1]
```

Note on S5: the first guess for a vulnerable base was checked locally against four old images **before** using CI, so the drill could not turn out green by accident (the gate uses `--ignore-unfixed`). `python:3.8.0-slim-buster` gave 25 fixable CRITICAL, `python:3.9-slim-bullseye` only 2.

---

## 9. Verification report from live cluster state

`scripts/verify-report.sh` lists every running pod in the workload namespaces, takes the **image digest from the running container**, then runs `cosign verify` and `cosign verify-attestation` against it. The report contains names, digests and counts only: no keys, no passwords.

Healthy cluster (`reports/verification-clean.md`): 2 containers, 2 signed, 2 with SBOM, 0 external.

With two rogue pods admitted on purpose in Audit mode (`reports/verification-with-rogue.md`):

| Namespace | Pod | Image | Digest | Signed | SBOM |
|---|---|---|---|---|---|
| dev | sg-demo-dev | `localhost:24000/sg-demo` | `sha256:6bdbd76967ad...` | yes | yes |
| dev | sg-rogue-nginx | `nginx` | `sha256:6784fb0834aa...` | no | no |
| dev | sg-rogue-unsigned | `localhost:24000/sg-unsigned` | `sha256:7523b9caf8ee...` | no | no |
| prod | sg-demo-prod | `localhost:24000/sg-demo` | `sha256:6bdbd76967ad...` | yes | yes |

**Summary:** 4 workload containers, 2 signed, 2 with SBOM attestation, 1 from outside sg-registry.

This is the "drift" case: if somebody ever bypasses admission, the report shows it.

---

## 10. Bugs and findings along the way

These are the real problems hit while building. Each one was found by running something, not by guessing.

| # | Finding | Cause | Fix |
|---|---|---|---|
| F1 | Pushed digest was a manifest list, confusing for signing | BuildKit adds an attestation manifest by default | `docker build --provenance=false --sbom=false` |
| F2 | Trivy warned "Third-party SBOM may lead to inaccurate vulnerability detection" | Docker had embedded SBOM metadata in the image | Harmless once F1 is applied. Noted |
| F3 | `cosign sign --tlog-upload=false` failed in cosign v3 | v3 uses a signing config by default and that config needs a transparency log | Local key signing needs `--use-signing-config=false --tlog-upload=false`. Verify needs `--insecure-ignore-tlog=true` |
| F3b | `release.sh` sign step tried Docker Hub (`library/sg-demo`, UNAUTHORIZED) | `docker inspect .RepoDigests[0]` returned `sg-demo@sha256:...` without the registry host | Read the digest from the registry with a `HEAD` request (`Docker-Content-Digest` header) and build the reference myself |
| F4 | **Kyverno denied everything with "connection refused" on `localhost:24000`** | Kyverno runs in a pod. For it, `localhost` is itself. It also has its own registry client, so the containerd mapping used by kubelet does not help | socat sidecar in the admission controller pod: pod `localhost:24000` to `sg-registry:5000`. Plus `credentials.allowInsecureRegistry: true`. Re-run `kyverno-registry-bridge.sh` after every `cluster-up` because the registry IP can change |
| F4b | Kyverno image has no shell, so `kubectl exec` is useless | Distroless image | Debug through logs and `kubectl explain` |
| F5 | **Tag image was admitted in prod even with the digest rule** | `sg-verify-signature` mutates `image:tag` into `image:tag@sha256:...` by default (`mutateDigest`). The digest rule then saw a digest | `validationConfigurations.mutateDigest: false`. Found with a control test: always-false expression was denied (webhook works), original expression admitted. `messageExpression` then printed `IMG=localhost:24000/sg-demo:1.0.0@sha256:...` |
| F6 | S2 in prod showed the SBOM policy message, not the signature policy message | Several policies fire on one request, the API server returns one message | Run the signature drill in `dev` (where only the signature rule applies). Prod result kept as well |
| F7 | Kyverno 1.20 refuses legacy `ClusterPolicy` | Legacy `kyverno.io` types are no longer accepted for create/update | Rewritten as `ImageValidatingPolicy` and `ValidatingPolicy` (CEL), schema read with `kubectl explain` |
| F8 | Drill script died after the first denied pod | `common.sh` has `set -e`; sourcing it re-enabled `-e` after the script's `set +e`. A denied pod is an expected failure | `set +e` after the `source` line, verdicts via grep |
| F9 | Drill verdict said FAIL for S2 even though the pod was denied | The grep looked for the signature-rule message, another policy answered first | Run S2 in dev (F6) |
| F10 | **Cluster was fail-open when Kyverno was scaled to zero** | On graceful shutdown Kyverno removes its webhook configurations. No webhook means nothing for `failurePolicy: Fail` to protect | See section 12 |
| F11 | Report showed image name `sha256` for a pod created by digest | The report used `status.containerStatuses[].image` which can be an image ID | Take the image name from `spec`, the digest from `imageID` |
| F12 | Trivy: "This OS version is no longer supported" | Debian 10 base used in drill S5 is end of life, so real exposure is probably higher than reported | Noted |
| F13 | Kyverno 1.20 prints deprecation warnings for legacy policy types | Migration to the `policies.kyverno.io` API | Used the new API only |

---

## 11. Key management

The demo never commits a private key or password.

- Key pair generated locally with `cosign generate-key-pair`.
- `keys/cosign.key` has mode `600` and is ignored by git. The password is only in `~/.config/sg/cosign.env` (mode `600`, outside the repo).
- Only `keys/cosign.pub` is committed. `.gitignore` blocks everything else in `keys/`.
- A scan of all tracked files for private key headers and password strings found nothing.

**Why this is safe enough for a demo:** the secret never leaves the machine, it is encrypted at rest, and it appears nowhere in git, CI or reports.

**What to use in production:** a cloud KMS or HSM (the key is never exported), or keyless signing with short-lived certificates from an identity provider (GitHub Actions OIDC + Fulcio) recorded in a transparency log.

**Rotation:** generate a new pair, sign new images, run `./scripts/render-policies.sh Deny <new-pub>`. Images signed with the old key are rejected immediately (scenario S9).

---

## 12. Failure modes: what happens when Kyverno is down

All policies have `failurePolicy: Fail` (set explicitly on the image policies, and the generated webhooks showed `failurePolicy=Fail` for all). Expected result was "fail-closed". Reality had two cases:

| Mode | How tested | Webhook configurations | Result |
|---|---|---|---|
| Graceful scale-down | `kubectl scale deploy kyverno-admission-controller --replicas=0` | Kyverno removes them. **0 entries for pods** | **Fail-open.** An unsigned pod was admitted |
| Crash-style outage | Service selector broken so it has no endpoints, deployment and webhook configs untouched | 4 entries stay | **Fail-closed.** Unsigned pod rejected: `failed calling webhook ... dial tcp` |

In both cases running pods were not touched, and recovery was automatic: once the controller/service came back, the same unsigned image was denied again.

**Lesson:** `failurePolicy: Fail` only protects while the webhook configuration exists. Run Kyverno highly available (3 admission replicas, a PodDisruptionBudget) and never scale it to zero.

---

## 13. Design decisions (the open questions)

| Question | Decision | Why |
|---|---|---|
| Trivy or Grype? | **Trivy** | One tool covers Dockerfile misconfiguration and image CVEs, supports `--ignore-unfixed`, JSON output, simple CI install. Syft is used separately for the SBOM |
| Kyverno or sigstore policy-controller? | **Kyverno** | One engine for signature checks and all the other rules (registry, digest, root, latest), and widely used in interviews and in real clusters |
| Plain HTTP registry? | `allowInsecureRegistry: true` in the policy credentials, plus the socat bridge | Kyverno has its own registry client and cannot use the node's containerd config |
| Sign by tag or by digest? | **By digest** | A tag can be moved to different content. A signature on the digest stays valid only for exactly those bytes (scenario S4) |
| One repo or two for app code and manifests? | **One repo** for this demo | Fewer moving parts to show. In production I would split app and deployment config (GitOps) so deploys and releases have separate review and cadence |

---

## 14. Known gaps and honest limits

- `sg-disallow-latest` is deployed and enabled, but it has **no dedicated drill** in S1 to S10. It was applied in Deny mode and not triggered by any scenario image.
- Drills S1 to S3 are scripted (`drill-basic.sh`). S4, S7 to S10 were run as commands, which are listed in `docs/drills.md`.
- The signing key rotation was tested in `dev`, because a freshly signed image has no SBOM and would be stopped by the prod SBOM rule first.
- CI scans and checks but does **not** sign. The signing happens locally in `release.sh`, because GitHub Actions cannot reach a registry on a laptop. This follows the RFC.
- Repository secret scanning was done as a manual check of tracked files, it is not a CI job yet. The vulnerability database is not cached by a script, Trivy caches it by itself under `~/.cache/trivy`.
- `cleanup.sh` is name-scoped (`kind delete cluster --name sg-cluster`, `sg-*` images) rather than context-guarded.
- Not done (stretch goals): keyless signing with GitHub OIDC, SLSA provenance, an exceptions file with expiry dates, Argo CD integration, Trivy Operator, SBOM license policy.
- The kind cluster uses plain HTTP to the registry and no transparency log. That is acceptable for a local demo only.

---

## 15. Definition of Done

- [x] One command creates (`cluster-up.sh`) and one command destroys (`cleanup.sh --yes` / `cluster-down.sh`) the cluster and registry. Policies are applied with `render-policies.sh`.
- [x] All 10 scenarios behave as written, expected results committed before the drills.
- [x] CI blocks a critical CVE and a Dockerfile violation, proved once on purpose (S5, S6).
- [x] Unsigned, public-registry, tampered and wrong-key images are rejected, messages saved in `reports/drills/` and `scenarios/`.
- [x] A signed, clean image runs and the verification report is generated from the cluster.
- [x] Scripts that use kubectl refuse to run on any context other than `kind-sg-cluster`.
- [x] No private key, password or token in git or in any report.
- [x] Public GitHub repository, MIT license, README with architecture diagram and build log.
- [x] A cleanup command removes everything the project created and nothing else.

---

## 16. Interview prep

<details>
<summary><b>1. What is software supply chain security, and which attacks does it prevent?</b></summary>

Protecting everything between source code and a running workload: dependencies, build, registry, deploy. It targets compromised dependencies, typosquatted image names, tampered or swapped images and unknown build origin. Here: scan finds known-bad components, signing proves origin, digest pinning stops swaps, admission control enforces all of it at deploy time.
</details>

<details>
<summary><b>2. Why deploy by image digest and not by tag?</b></summary>

A tag is a mutable pointer. The same tag can point to different content tomorrow (drill S4). A digest identifies exact content, so what you tested, scanned and signed is exactly what runs.
</details>

<details>
<summary><b>3. What is an SBOM and how do you use it when a new CVE is announced?</b></summary>

A list of everything inside the image (packages and versions). When a CVE lands, you search stored SBOMs for the affected package and version and immediately know which images are affected, without re-scanning everything. Here the SBOM is CycloneDX JSON, stored as a CI artifact and attached to the image as a signed attestation, and prod requires it.
</details>

<details>
<summary><b>4. How does cosign signing work and how does the cluster verify it?</b></summary>

`cosign sign` creates a signature over the image digest with the private key and stores it in the registry next to the image. At admission, Kyverno fetches the signature from the registry and verifies it with the public key in the policy. No valid signature from that key means the pod is denied (S2, S8). Attestations (SBOM) work the same way with `cosign attest`.
</details>

<details>
<summary><b>5. How do you handle vulnerabilities: block, report, or exception? What about a CVE with no fix?</b></summary>

Block what is both severe and fixable (CRITICAL with a fix), report the rest (HIGH). A CVE with no fix cannot be fixed by the team, so blocking would stop all delivery. Track it, report it, and if accepted use an exception with an owner and an expiry date. Stretch goal here, not implemented.
</details>

<details>
<summary><b>6. What is admission control? Kyverno vs OPA Gatekeeper? What if the webhook is down?</b></summary>

Admission controllers intercept API requests after authentication and before storage. Validating webhooks can accept or reject. Kyverno uses Kubernetes-style YAML and has built-in image verification (and now CEL-based policy types). Gatekeeper uses Rego and constraint templates. If the webhook is down, `failurePolicy` decides: `Fail` rejects, `Ignore` admits. In this project, `Fail` rejected during a crash-style outage, but a graceful scale-to-zero removed the webhook configurations, so requests were admitted (S10). Run Kyverno HA.
</details>

<details>
<summary><b>7. How do you manage signing keys, and what is keyless signing?</b></summary>

Demo: local key pair, password outside the repo, only the public key committed. Production: KMS or HSM. Keyless: a short-lived certificate is issued from an identity (for example GitHub Actions OIDC) and the signature is recorded in a public transparency log, so there is no long-lived key to leak.
</details>

<details>
<summary><b>8. How do you make an image smaller and safer?</b></summary>

Slim or distroless base, pinned version or digest, multi-stage builds, no build tools in the final image, non-root user, no secrets in layers, `.dockerignore`, regular scans. Here: `python:3.13-slim-bookworm`, uid 10001, 44 MB, 0 vulnerabilities at scan time.
</details>

---

## 17. Clean-up

```bash
./scripts/cleanup.sh          # dry run, shows what would be removed
./scripts/cleanup.sh --yes    # removes sg-cluster, sg-registry, localhost:24000/sg-* images, ~/.config/sg and temp files
```

It removes only what this project created.

---

## 18. License

MIT. See [LICENSE](LICENSE).

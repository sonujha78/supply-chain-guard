# Supply Chain Guard: verification report

Generated: 2026-12-01T04:32:31Z from cluster context `kind-sg-cluster`

| Namespace | Pod | Image | Digest | Signed | SBOM |
|---|---|---|---|---|---|
| dev | sg-demo-dev | `localhost:24000/sg-demo` | `sha256:6bdbd76967ad...` | yes | yes |
| dev | sg-rogue-nginx | `nginx` | `sha256:6784fb0834aa...` | no | no |
| dev | sg-rogue-unsigned | `localhost:24000/sg-unsigned` | `sha256:7523b9caf8ee...` | no | no |
| prod | sg-demo-prod | `localhost:24000/sg-demo` | `sha256:6bdbd76967ad...` | yes | yes |

**Summary:** 4 workload container(s), 2 signed, 2 with SBOM attestation, 1 from outside sg-registry.

Kube-system, kyverno and local-path-storage namespaces are excluded (same as the policies).

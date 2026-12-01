# Supply Chain Guard: verification report

Generated: 2026-12-01T04:33:32Z from cluster context `kind-sg-cluster`

| Namespace | Pod | Image | Digest | Signed | SBOM |
|---|---|---|---|---|---|
| dev | sg-demo-dev | `localhost:24000/sg-demo` | `sha256:6bdbd76967ad...` | yes | yes |
| prod | sg-demo-prod | `localhost:24000/sg-demo` | `sha256:6bdbd76967ad...` | yes | yes |

**Summary:** 2 workload container(s), 2 signed, 2 with SBOM attestation, 0 from outside sg-registry.

Kube-system, kyverno and local-path-storage namespaces are excluded (same as the policies).

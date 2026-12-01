# Failure modes (S10)

| Mode | Webhook configs | Result |
|---|---|---|
| Graceful scale-down (replicas=0) | Kyverno removes them (0 entries) | Fail-open: unsigned pod admitted |
| Crash-style (no endpoints, config kept) | 4 entries stay | Fail-closed: pod rejected |

Running pods are never touched. Recovery is automatic when the controller returns.
`failurePolicy: Fail` only protects while the webhook config exists.
Production advice: 3 admission replicas, PodDisruptionBudget, never scale to zero.

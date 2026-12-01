# S10: Kyverno down behaviour

**Given:** Kyverno scaled to 0 for a few minutes

**When:** A new Pod is created

**Expected:** Behaviour matches documented failureAction/failurePolicy. Running Pods untouched. Recovers by itself after Kyverno returns

**Actual:** Two failure modes tested. (A) Graceful scale-down to 0 replicas: Kyverno removed its own webhook configurations (0 webhook entries for pods), so the API server had nothing to call and an UNSIGNED pod was ADMITTED (fail-open) even though every policy has failurePolicy=Fail. (B) Crash-style outage (service had no endpoints, webhook configs kept, 4 entries): unsigned pod REJECTED with 'failed calling webhook ... dial tcp' (fail-closed). Running pods untouched in both. Recovery automatic: after the service/controller returned, the unsigned image was denied again by sg-verify-signature. Lesson: failurePolicy=Fail only protects while the webhook config exists; run Kyverno HA (3 replicas + PDB) and never scale to zero.

**Status:** PASS

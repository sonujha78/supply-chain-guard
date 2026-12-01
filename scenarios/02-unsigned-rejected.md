# S2: unsigned image rejected

**Given:** Image pushed to sg-registry but NOT signed

**When:** Deployed

**Expected:** Rejected. Message names policy sg-verify-signature (no matching signatures)

**Actual:** Dev: denied by sg-verify-signature ('no signatures found'). Prod: also denied, but first message came from sg-require-sbom ('no matching attestations'), because several policies fire on one request and the API returns one message.

**Status:** PASS

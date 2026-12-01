# S7: prod tag rejected, dev tag allowed

**Given:** Signed image referenced by tag

**When:** Applied in prod, then in dev

**Expected:** prod: rejected by sg-require-digest. dev: admitted

**Actual:** Real apply (not dry-run). prod + signed image by TAG (sg-demo:1.0.0): denied by sg-require-digest ('in prod, images must be referenced by digest'). dev + same tag: admitted, Pod Ready. Bug found on the way: sg-verify-signature mutated tags into tag@digest by default (mutateDigest), which silently bypassed sg-require-digest; fixed with validationConfigurations.mutateDigest=false.

**Status:** PASS

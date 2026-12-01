# S4: tampered tag rejected

**Given:** Signed tag overwritten with different content

**When:** Deployed by that tag

**Expected:** Rejected. New digest has no valid signature (sg-verify-signature)

**Actual:** Tag sg-demo:1.0.0 overwritten: digest 6bdbd769... -> 513d5083.... Deploy by tag denied by sg-verify-signature ('no signatures found'). Tag restored afterwards.

**Status:** PASS

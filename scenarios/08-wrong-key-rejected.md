# S8: wrong key rejected

**Given:** Image signed with an attacker key pair

**When:** Deployed

**Expected:** Rejected. Signature does not match our public key (sg-verify-signature)

**Actual:** Image signed with attacker key denied by sg-verify-signature: 'accepted signatures do not match threshold, Found: 0, Expected 1'.

**Status:** PASS

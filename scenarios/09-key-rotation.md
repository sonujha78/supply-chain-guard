# S9: key rotation

**Given:** New key pair generated, policy updated to new public key

**When:** New-key image and old-key image deployed

**Expected:** New-key image admitted, old-key image rejected

**Actual:** Before rotation (old key in policy): old-key image admitted, new-key image denied. After re-applying policies with the NEW public key: new-key image admitted, old-key image denied ('accepted signatures do not match threshold, Found: 0, Expected 1'). Rotated back to the original key afterwards; sg-demo admitted again in prod. New key pair was generated outside the repo.

**Status:** PASS

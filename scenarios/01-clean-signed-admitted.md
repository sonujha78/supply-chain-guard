# S1: clean signed image is admitted

**Given:** Clean image signed with project key, pushed to sg-registry

**When:** Deployed to prod namespace by digest

**Expected:** Admitted, Pod Running

**Actual:** Signed + SBOM-attested image deployed to prod by digest (sg-demo@sha256:6bdbd769...). Admitted, Pod 1/1 Running.

**Status:** PASS

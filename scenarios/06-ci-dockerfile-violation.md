# S6: CI fails on Dockerfile violation

**Given:** PR makes container run as root or uses :latest base

**When:** CI runs hadolint

**Expected:** CI fails, output names the hadolint rule (e.g. DL3002 / DL3007)

**Actual:** CI run RED at step 'Lint Dockerfile (hadolint)'; later steps (trivy config, build, scan, SBOM) skipped. Output named DL3007 (Using latest is prone to errors) and DL3002 (Last USER should not be root) at app/Dockerfile lines 1 and 6. hadolint exit code 1. Same output reproduced locally before push.

**Status:** PASS

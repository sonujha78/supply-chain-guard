# S5: CI fails on critical CVE

**Given:** Dockerfile uses an old base image with a fixable CRITICAL CVE

**When:** CI runs on the pull request

**Expected:** CI fails (Trivy), output names CVE id, package and fixed version

**Actual:** _(drill ke baad bharenge)_

**Status:** PENDING

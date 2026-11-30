# S6: CI fails on Dockerfile violation

**Given:** PR makes container run as root or uses :latest base

**When:** CI runs hadolint

**Expected:** CI fails, output names the hadolint rule (e.g. DL3002 / DL3007)

**Actual:** _(drill ke baad bharenge)_

**Status:** PENDING

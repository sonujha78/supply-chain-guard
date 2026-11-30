# S5: CI fails on critical CVE

**Given:** Dockerfile uses an old base image with a fixable CRITICAL CVE

**When:** CI runs on the pull request

**Expected:** CI fails (Trivy), output names CVE id, package and fixed version

**Actual:** CI run RED at step 'Trivy gate (fail on fixable CRITICAL)'. Base python:3.8.0-slim-buster (Debian 10.2): 25 fixable CRITICAL. Example: CVE-2022-1664 dpkg 1.19.7 -> fixed 1.19.8; CVE-2021-3711 openssl 1.1.1d-0+deb10u2 -> 1.1.1d-0+deb10u7. All earlier steps (hadolint, trivy config, build, report) were green. Trivy also warned: Debian 10 no longer supported.

**Status:** PASS

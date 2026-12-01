# S3: public registry image rejected

**Given:** Image nginx from docker.io

**When:** Deployed

**Expected:** Rejected. Message names policy sg-allowed-registry

**Actual:** nginx:1.27 denied by sg-allowed-registry: only images from localhost:24000 are allowed.

**Status:** PASS

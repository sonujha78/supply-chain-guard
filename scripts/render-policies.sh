#!/usr/bin/env bash
# usage: render-policies.sh <Audit|Deny> [pubkey-file]
# Applies policy/*.yaml; __MODE__ -> Audit|Deny, __PUBKEY__ line -> public key (indent kept)
set -euo pipefail
source "$(dirname "$0")/common.sh"; sg_guard
MODE="${1:?Audit|Deny}"; PUB="${2:-keys/cosign.pub}"
for f in policy/*.yaml; do
  python3 - "$f" "$MODE" "$PUB" <<'PY' | kubectl apply -f -
import sys,re
f,mode,pub=sys.argv[1:4]
key=open(pub).read().strip().splitlines()
out=[]
for line in open(f).read().splitlines():
    if "__PUBKEY__" in line:
        ind=line[:len(line)-len(line.lstrip())]
        out+= [ind+k for k in key]
    else:
        out.append(line.replace("__MODE__",mode))
print("\n".join(out))
PY
done

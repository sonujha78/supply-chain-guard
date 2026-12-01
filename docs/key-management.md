# Key management

- Key pair generated locally with `cosign generate-key-pair`.
- Private key: `keys/cosign.key`, mode 600, ignored by git. Password only in `~/.config/sg/cosign.env` (outside the repo).
- Only `keys/cosign.pub` is committed. `.gitignore` blocks `keys/*` except the public key.
- Why this is enough for a demo: the secret never leaves the machine, is encrypted at rest, and is not in git, CI or reports.
- Production: cloud KMS or HSM (key never exported), or keyless signing with short-lived certificates (GitHub Actions OIDC + Fulcio) and a transparency log.
- Rotation: generate a new pair, re-sign images, run `./scripts/render-policies.sh Deny <new-pub>`. Images signed with the old key are rejected at once (scenario S9).
- Cosign v3 gotcha: local key signing needs `--use-signing-config=false --tlog-upload=false`; verify needs `--insecure-ignore-tlog=true`.

# Secrets and Private Information

Reviewed: 2026-07-26

This repository may be published. Treat every tracked file as public.

## Keep outside Git

- Linode or DigitalOcean API tokens
- passwords and recovery codes
- SSH private keys
- kubeconfigs and k3s node tokens
- real hostnames, IP addresses, account IDs, and inventory
- certificates, private keys, and backup encryption keys
- agent authentication and session state

The repository ignores `.env`, `private/`, `secrets/`, common private-key
extensions, and kubeconfig names. Ignore rules are a safety net, not permission
to store secrets in the project.

## Local operator values

Copy `.env.example` to `.env` only when a local helper requires the documented
inputs:

```bash
cp .env.example .env
```

Use an operating-system keychain, password manager, provider secret store, or
another approved secret-management system for credentials. Do not add provider
tokens to `.env.example`.

Before publishing or committing, run:

```bash
git status --short
git diff --check
scripts/validate.sh
```

If a secret is committed, removing it from the latest file is insufficient.
Revoke or rotate it immediately, then follow an approved repository-history
cleanup process.

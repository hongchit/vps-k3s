## Why

`docs/701-workload-handoff.md` §7.6 documents the *generic mechanics* of
deploying a workload into a provisioned namespace, and
`docs/302-cloudflare-edge.md` §3 documents how to *verify the edge boundary*
once a workload is already live — but nothing in this repository ties them
together end to end. There is no documented exercise that starts from "the
platform layers (edge, host, cluster) are individually verified" and ends at
"a real HTTP request travels Cloudflare → Traefik → a pod → back out, on the
platform's primary hostname, with TLS terminating correctly" — the one thing
an operator actually wants confirmed before handing the platform to a real
portfolio project. A gap here also hides a real footgun: a Cloudflare Origin
CA certificate issued for `*.<PORTFOLIO_DOMAIN>` does not cover the bare
apex `<PORTFOLIO_DOMAIN>` — those are separate SAN entries — so a project
that only ever tested a subdomain can discover a broken apex only when a
real project needs it.

This change documents a disposable, generic smoke-test procedure — a
minimal static-content workload deployed under a placeholder namespace and
hostname, torn down immediately after verification — that exercises the
namespace/RBAC foundation (§4.4), the deployment procedure (§7.6), and the
edge verification checks (302 §3) as one continuous drill. It is
documentation only, matching every other human-run procedure in this
repository; no repository script performs it, and no real hostname,
project name, or workload content is ever written into this repository.

## What Changes

- Add a new `docs/701-workload-handoff.md` section, "7.7 Platform
  readiness smoke test," placed after the existing §7.6 deployment
  procedure and before the closing "Initial platform assumes disposable
  workload state" section. It documents:
  - The purpose: prove the full edge-to-pod path works on the platform's
    real apex hostname before a real project depends on it, using a
    throwaway fixture instead of the eventual portfolio application.
  - The Origin CA SAN gotcha: confirm (via the Cloudflare dashboard or API)
    that the certificate created in `302-cloudflare-edge.md` §1 lists the
    bare apex `<PORTFOLIO_DOMAIN>`, not only `*.<PORTFOLIO_DOMAIN>` —
    reissuing or extending it if not, following the existing revocation/
    reissue guidance in 302 §1.
  - The minimal generic fixture: any container that serves a static 200
    response (for example a stock `nginx:alpine` or `httpd:alpine` image
    with default content — no custom image, no build step, no
    application-specific manifest committed anywhere) deployed via the
    exact §4.4 namespace template and §7.6 procedure, substituting a
    placeholder project name (e.g. `project-smoketest`) and a placeholder
    hostname token (`<PORTFOLIO_DOMAIN>` for the apex, consistent with this
    doc set's existing placeholder convention — never a real domain).
  - Reuse of 302 §3's existing verification commands
    (`dig`/`curl`/direct-origin-should-fail checks) against the smoke-test
    hostname to confirm the full path, plus §7.6's rollout/pod-readiness
    checks.
  - An explicit teardown step (`kubectl delete namespace
    project-smoketest`, removal of the temporary DNS record if one was
    added solely for this test) so the smoke test never lingers as a
    quasi-permanent workload — consistent with this platform's disposable-
    workload posture.
- No change to `101-architecture.md`'s ownership table, non-goals, or any
  existing requirement in `openspec/specs/` — this adds a verification
  procedure within the platform layer's existing scope, not a new
  capability the platform performs on an ongoing basis.

## Capabilities

### New Capabilities

- `platform-readiness-smoke-test`: the documented, generic, human-run,
  disposable procedure that proves the edge-to-pod path (DNS, Origin CA
  TLS including apex SAN coverage, Traefik ingress, namespace/RBAC) works
  end to end on the platform's real hostname, before a real project is
  handed the platform.

### Modified Capabilities

(none)

## Impact

- **Documentation**: `docs/701-workload-handoff.md` (new §7.7), with
  cross-references to `docs/401-k3s-setup.md` §4.4, the Origin TLS Secret
  section, and `docs/302-cloudflare-edge.md` §§1 and 3.
- **No host/cluster state change from this proposal itself**: this change
  adds documentation only. Running the documented smoke test is a separate,
  human-run action the operator performs afterward, and is torn down per
  the documented cleanup step — it does not leave a permanent workload.
- **Domain names stay generic**: every example in the new section uses the
  existing placeholder convention (`<PORTFOLIO_DOMAIN>`,
  `project-smoketest`) already used throughout this doc set
  (`<PORTFOLIO_HOSTNAME>`, `<PROJECT_NAME>`, `<LINODE_PUBLIC_IPV4>`, etc.)
  — no real domain or project name is introduced into the repository.
- **Out of scope**: any actual smoke-test manifest, Dockerfile, or site
  content committed to this repository (this repository holds no workload
  configuration for any project, real or disposable, per §7.1); automating
  the smoke test with a repository script; changing the Origin CA
  provisioning steps in `302-cloudflare-edge.md` §1 beyond noting the SAN
  scope consideration.

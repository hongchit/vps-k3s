## ADDED Requirements

### Requirement: Documented end-to-end readiness smoke test
`docs/701-workload-handoff.md` SHALL document a single procedure, "7.7
Platform readiness smoke test," that exercises the namespace/RBAC
foundation (§4.4), the workload deployment procedure (§7.6), and the edge
verification checks (`302-cloudflare-edge.md` §3) as one continuous drill
proving a real HTTP request reaches a pod through Cloudflare and Traefik on
the platform's real hostname, with TLS terminating correctly.

#### Scenario: Operator runs the readiness smoke test
- **WHEN** an operator follows §7.7 after completing §4.4, §7.6, and 302's
  DNS/Origin CA setup
- **THEN** they deploy a minimal placeholder-named fixture into a
  placeholder namespace, verify it is reachable over HTTPS through
  Cloudflare on the platform's real hostname using 302 §3's existing
  commands, and confirm direct-origin access still fails

### Requirement: Smoke test fixture is generic and never committed
The documented fixture SHALL use a stock, unmodified container image
serving default static content — no custom build, no application logic —
and SHALL NOT be committed to this repository as a manifest, Dockerfile,
or site content, consistent with §7.1's ownership boundary.

#### Scenario: Reader checks for committed workload content
- **WHEN** a reader searches this repository for the smoke test's manifest
  or site content after this change is applied
- **THEN** none exists — §7.7 names the object kinds and a stock image
  reference only, the same pattern §7.6 already uses for real workloads

### Requirement: Domain names stay generic in documentation
Every hostname and project-name example in §7.7 SHALL use this doc set's
existing placeholder-token convention (e.g. `<PORTFOLIO_DOMAIN>`,
`project-smoketest`) and SHALL NOT introduce any real, operator-specific
domain name into the repository.

#### Scenario: Reader checks §7.7 for real domain names
- **WHEN** a reader reviews §7.7's text and command examples
- **THEN** every hostname is a placeholder token consistent with the
  existing convention used elsewhere in this doc set, and no real domain
  appears

### Requirement: Apex certificate coverage is explicitly checked
§7.7 SHALL document verifying that the Cloudflare Origin CA certificate
created in `302-cloudflare-edge.md` §1 covers the bare apex hostname
(`<PORTFOLIO_DOMAIN>`), not only a wildcard (`*.<PORTFOLIO_DOMAIN>`), and
SHALL point to §1's existing reissue/revocation guidance as the
remediation if it does not.

#### Scenario: Apex is not covered by the existing certificate
- **WHEN** an operator checks the existing Origin CA certificate's SAN list
  during §7.7 and finds only the wildcard entry
- **THEN** §7.7 directs them to `302-cloudflare-edge.md` §1's existing
  certificate creation/reissue steps to add apex coverage, rather than
  defining a new certificate procedure

### Requirement: Smoke test fixture is torn down after verification
§7.7 SHALL document an explicit, required teardown step (removing the
smoke-test namespace and any DNS record added solely for the test)
performed immediately after verification, so the fixture does not persist
as a de facto permanent workload.

#### Scenario: Operator completes the smoke test
- **WHEN** an operator finishes the verification steps in §7.7
- **THEN** the documented next step is deleting the smoke-test namespace
  (and any test-only DNS record), leaving no workload running afterward

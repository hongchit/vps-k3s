## Context

Three sections of this doc set each verify one layer in isolation:
`docs/401-k3s-setup.md` §4.4 verifies namespace/RBAC/quota provisioning;
`docs/701-workload-handoff.md` §7.6 (added by
`document-project-deployment-procedure`) verifies a workload rolls out and
its pods become ready; `docs/302-cloudflare-edge.md` §3 verifies the public
edge boundary (Cloudflare-only reachability, TLS, blocked direct-origin
access). None of them, run alone, proves a real client request actually
reaches a pod through the whole chain — and none of them exercises the
platform's apex hostname specifically, only "the portfolio hostname(s)"
generically. A real gap surfaced while scoping this: a wildcard Origin CA
certificate (`*.<PORTFOLIO_DOMAIN>`) does not cover the bare apex
(`<PORTFOLIO_DOMAIN>`) — RFC 6125 / CA/Browser Forum baseline requirements
treat them as distinct SAN entries — so an operator who only ever verified
a subdomain workload could hand off the platform without ever discovering
the apex is unreachable over TLS.

This platform is explicitly framed as supporting "disposable portfolio
demonstrations" (`101-architecture.md`'s opening line) and already accepts
downtime and workload data loss. A throwaway, generic smoke-test fixture —
deployed, verified, and torn down in one sitting — fits that framing
directly: it is strictly *more* disposable than the real portfolio
workload, exists only to produce a pass/fail readiness signal, and leaves
no state behind.

## Goals / Non-Goals

**Goals:**

- Document one continuous procedure that starts from "platform layers are
  individually verified" and ends at "a real request succeeds end to end
  on the platform's real apex hostname, with TLS," reusing the exact
  commands and objects §4.4, §7.6, and 302 §3 already document — no new
  verification mechanism invented.
- Surface the apex-vs-wildcard Origin CA SAN gap explicitly, with a
  concrete check and remediation pointer back to 302 §1's existing
  reissue/revocation guidance.
- Keep the fixture itself maximally generic and disposable: no custom
  image, no committed manifest, no project-specific content — a stock
  static-content image is sufficient to prove the path.
- Use only the placeholder-token convention this doc set already uses
  (`<PORTFOLIO_HOSTNAME>`, `<PROJECT_NAME>`, `<LINODE_PUBLIC_IPV4>`) so no
  real domain name ever appears in this repository.
- Make the teardown step as explicit and mandatory-reading as the setup
  steps, so the smoke test cannot be mistaken for a sanctioned permanent
  workload.

**Non-Goals:**

- Committing any actual manifest, Dockerfile, or static site content to
  this repository — per §7.1, this repository holds no workload
  configuration for any project, and a "generic disposable fixture" is
  still a workload's content by that definition.
- Automating the smoke test with a repository script — it remains a
  documented human-run procedure, like every other remote action in this
  doc set.
- Establishing a recurring/scheduled readiness check — this is a
  point-in-time drill an operator runs when they want the signal (e.g.
  before a real handoff, or after a platform-layer change), not a
  continuously monitored capability. Continuous monitoring is out of scope
  for the same reason Prometheus/Grafana are the Python project's
  responsibility (§7.1).
- Redefining or loosening `701`'s existing ownership boundary — the smoke
  test's fixture is not a "portfolio application" in the sense §7.1 and
  the `portfolio-workload-handoff` spec use that term (no database, no
  business logic, torn down immediately), so this change does not need to
  amend that spec's "no portfolio application ... is deployed by this
  project" scenario. Documenting a disposable verification fixture that an
  *operator* deploys and removes within the same session is consistent
  with that scenario's intent, not a contradiction of it — see "Risks/
  Trade-offs" below for the mitigation if a reader disagrees.

## Decisions

**Place the new procedure in `701-workload-handoff.md` as §7.7, directly
after §7.6, rather than in `401-k3s-setup.md`, `302-cloudflare-edge.md`, or
a new file.**
Alternative considered: split the smoke test across the three files it
touches (a paragraph in each). Rejected — the entire value of this change
is that it's *one procedure a reader follows start to finish*; scattering
it defeats that. Alternative considered: a new top-level file (e.g.
`domain-numbering` would suggest something like `801-` or a cross-cutting
file next to `roadmap.md`). Rejected — `701` already sits at the seam
where namespace provisioning (§4.4), deployment (§7.6), and this platform's
"disposable workload" framing (the file's closing section) all meet; a
reader who just finished §7.6 is exactly the reader who next wants "now
prove it end to end," and finds it without leaving the file. This mirrors
the placement reasoning `document-project-deployment-procedure`'s design.md
already used for §7.6 itself.

**Reference 302 §3's existing verification commands rather than
duplicating or rewriting them.**
Alternative considered: write a self-contained verification block specific
to the smoke test. Rejected — 302 §3 already parameterizes on
`<PORTFOLIO_HOSTNAME>`; the smoke test only needs to point at that section
with the smoke-test hostname substituted, plus the two additions specific
to this drill (the apex SAN check, and §7.6's rollout/pod-readiness check).
Duplicating the commands risks the two copies drifting.

**Specify a stock, unmodified base image (e.g. `nginx:alpine`) with no
custom content, rather than any custom "hello world" page.**
Alternative considered: describe building and pushing a tiny custom image
(closer to what a real project would eventually do). Rejected — building
and pushing an image introduces a registry dependency and a build step
neither necessary nor owned by this platform; the smoke test only needs
*any* container that answers HTTP 200 on port 80, and a stock image's
default page is sufficient to confirm the path. This also keeps the
non-goal (no committed manifest/content) trivially satisfied — there is
nothing project-specific to commit.

**Frame the apex SAN check as a verification step with a pointer to 302
§1's existing reissue procedure, not as a new certificate-provisioning
procedure.**
Alternative considered: write new steps for issuing a cert that explicitly
covers both `<PORTFOLIO_DOMAIN>` and `*.<PORTFOLIO_DOMAIN>` from the start.
Rejected as a *new* procedure — 302 §1 already documents creating an
Origin CA certificate "scoped to the portfolio hostname(s)" (plural) and
already documents revocation/reissue; the smoke test's job is to surface
*whether* the apex was included, not to re-specify how certificates are
issued. A one-line addition to §7.7 pointing back at §1 is enough.

## Risks / Trade-offs

- **[Risk] A reader interprets §7.7 as license to leave the smoke-test
  workload running as an ad hoc "it's just a test page" apex site** →
  Mitigation: the section opens by stating the fixture is torn down
  immediately after verification, states the teardown command as a
  required step (not optional cleanup), and explicitly notes that any
  real apex content is the eventual separate portfolio-directory project's
  responsibility, out of this repository's scope — matching how this
  conversation itself concluded the real directory page belongs outside
  `vps-k3s`.
- **[Risk] §7.7 reads as a second, competing "how to deploy a workload"
  procedure alongside §7.6** → Mitigation: §7.7 explicitly frames itself as
  *applying* §7.6 with a placeholder fixture, not an alternative to it —
  it adds only the verification and teardown framing on top.
- **[Trade-off] `701-workload-handoff.md` keeps growing (now a contract,
  a deployment procedure, and a readiness drill)** → Accepted, same
  reasoning the sibling change already accepted: the file's job is the
  full operator-facing handoff story, and a handoff isn't complete until
  the operator can prove the platform side works.

## Migration Plan

Documentation-only change; no host or cluster state to migrate. An
operator who already completed §4.4, §7.6, and 302 §3 individually can run
the new §7.7 at any time as an optional drill — nothing about the existing
sections changes behaviorally.

**Rollback**: none needed — reverting the doc addition has no effect on
any cluster state, since the smoke test itself is torn down as part of
running it.

## ADDED Requirements

### Requirement: Provider foundation is established before exposure
The guidance SHALL require a human operator to create the Ubuntu 26.04 LTS
Linode, verify provider-console recovery, and attach a default-deny Linode Cloud
Firewall before enabling public workload ingress.

#### Scenario: New VPS bootstrap
- **WHEN** an operator prepares a new Linode
- **THEN** the documented sequence verifies console recovery and firewall attachment before public services are enabled

### Requirement: Public ingress is Cloudflare-only
The guidance SHALL expose portfolio HTTP traffic through proxied Cloudflare DNS
and SHALL restrict origin HTTPS traffic to current published Cloudflare source
ranges at both provider and host boundaries.

#### Scenario: Direct origin request
- **WHEN** a public client connects directly to the origin address rather than through Cloudflare
- **THEN** the provider or host firewall rejects the HTTPS connection

### Requirement: Origin TLS uses Cloudflare strict validation
The guidance SHALL configure a hostname-matching Cloudflare Origin CA
certificate and Full (strict) encryption, and SHALL document private-key
handling and certificate-expiry tracking.

#### Scenario: Cloudflare connects to origin
- **WHEN** Cloudflare proxies an HTTPS request for a configured portfolio hostname
- **THEN** the origin presents an unexpired matching Origin CA certificate accepted by Full (strict) mode

### Requirement: Provider cost and credential safeguards are documented
The guidance SHALL require account MFA, least-privilege API credentials when
automation is used, transfer or usage alerts available to the account, and
placeholders instead of real provider identifiers.

#### Scenario: Repository is published
- **WHEN** the repository and examples are reviewed for publication
- **THEN** they contain no provider token, account identifier, real address, or origin private key

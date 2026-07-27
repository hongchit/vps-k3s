## ADDED Requirements

### Requirement: Platform and portfolio responsibilities are separated
This project SHALL define the reusable host and K3s platform but SHALL leave
Python application, PostgreSQL/pgvector, Kestra, Prometheus, and Grafana
deployment details to the Python portfolio project.

#### Scenario: Platform foundation is completed
- **WHEN** this change is implemented and verified
- **THEN** no portfolio application or database is deployed by this project

### Requirement: All portfolio containers run under K3s
The workload handoff SHALL require every portfolio container, including
PostgreSQL, to be managed by K3s/containerd rather than a parallel Docker
Compose or host-service deployment.

#### Scenario: Python project supplies PostgreSQL
- **WHEN** the Python project deploys its PostgreSQL or pgvector service
- **THEN** it supplies Kubernetes resources or a reviewed Helm release for its assigned namespace

### Requirement: Workload handoff defines minimum safeguards
The platform SHALL document that each consuming project must supply explicit
image versions, Kubernetes resource bounds, secrets outside Git, ingress
classification, authentication controls, and verification steps.

#### Scenario: Public Python service is handed off
- **WHEN** the Python project adds its public service
- **THEN** its deployment declares Google Login protection, bounded usage, resource limits, and Cloudflare-routed ingress

### Requirement: Initial platform assumes disposable workload state
The guidance SHALL state that HA, formal recovery objectives, external object
storage, and off-site backups are not provided by this platform phase, while
preserving enough documented configuration to recreate the server.

#### Scenario: VPS is rebuilt
- **WHEN** the operator replaces the disposable portfolio VPS
- **THEN** the repository documents how to reconstruct the platform without claiming recovery of application data

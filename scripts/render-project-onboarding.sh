#!/usr/bin/env bash
set -euo pipefail

# Renders the per-environment Kubernetes YAML (Namespace, ServiceAccount,
# Role, RoleBinding, LimitRange, ResourceQuota, Flux GitRepository, Flux
# Kustomization) and the sanitized deployment-target descriptor for one
# portfolio project, from a non-secret project-onboarding config file. This
# script never invokes `kubectl`, `flux`, `helm`, `ssh`, `tailscale`, or
# `linode-cli`: it only reads the local config file and writes local files,
# consistent with this repository's prohibition on tracked scripts touching
# the Kubernetes API (scripts/validate.sh's PROHIBITED_REMOTE_PATTERN
# check). Applying the rendered resources is a separate, documented human
# step — see docs/402-flux-gitops.md.
#
# Requires `yq` (mikefarah/yq specifically — https://github.com/mikefarah/yq
# — not the similarly-named Python/jq-wrapper 'yq' some distros install
# under `apt install yq`) and `jq`, both already relied on by
# scripts/validate.sh. `check_yq()` below verifies this at runtime.

readonly GITREPOSITORY_INTERVAL='5m'
readonly KUSTOMIZATION_INTERVAL='10m'
readonly KUSTOMIZATION_TIMEOUT='3m'
readonly SUPPORTED_QUOTA_PROFILES='small'

log() { printf '%s\n' "$*"; }
err() { printf 'error: %s\n' "$*" >&2; }

usage() {
  cat <<'USAGE'
Usage: render-project-onboarding.sh --config <project-onboarding.yaml> --output <dir>

Renders one directory per environment (Namespace, ServiceAccount, Role,
RoleBinding, LimitRange, ResourceQuota, GitRepository, Kustomization) plus
a top-level deployment-target.yaml descriptor, from a non-secret project
onboarding config. Review every rendered file before applying any of them
(see docs/402-flux-gitops.md) — this script does not apply anything itself.
USAGE
}

is_valid_k8s_name() {
  [[ "$1" =~ ^[a-z0-9]([-a-z0-9]*[a-z0-9])?$ && ${#1} -le 63 ]]
}

check_yq() {
  if ! command -v yq >/dev/null 2>&1; then
    err "yq not found on PATH — this script requires mikefarah/yq (https://github.com/mikefarah/yq)"
    err "see docs/402-flux-gitops.md for the pinned installation steps"
    exit 1
  fi
  local version_output
  version_output=$(yq --version 2>&1 || true)
  if [[ "${version_output}" != *mikefarah* ]]; then
    err "the installed 'yq' is not mikefarah/yq (Go implementation) — it reports: ${version_output}"
    err "on many distros, 'apt install yq' installs a different, incompatible tool"
    err "(the Python/jq-wrapper 'yq' by kislyuk) that fails with a confusing"
    err "'jq: Unknown option -o' error on this script's -o=json flag"
    err "see docs/402-flux-gitops.md for the pinned mikefarah/yq installation steps"
    exit 1
  fi
}

render_namespace() {
  cat <<EOF
apiVersion: v1
kind: Namespace
metadata:
  name: ${1}
EOF
}

render_serviceaccount() {
  cat <<EOF
apiVersion: v1
kind: ServiceAccount
metadata:
  name: flux-deployer
  namespace: ${1}
EOF
}

render_role() {
  cat <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: flux-deployer
  namespace: ${1}
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: ["networking.k8s.io"]
    resources: ["ingresses"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: [""]
    resources: ["services"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: ["apps"]
    resources: ["replicasets"]
    verbs: ["get", "list", "watch"]
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list", "watch"]
EOF
}

render_rolebinding() {
  cat <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: flux-deployer-binding
  namespace: ${1}
subjects:
  - kind: ServiceAccount
    name: flux-deployer
    namespace: ${1}
roleRef:
  kind: Role
  name: flux-deployer
  apiGroup: rbac.authorization.k8s.io
EOF
}

render_limitrange() {
  cat <<EOF
apiVersion: v1
kind: LimitRange
metadata:
  name: default-bounds
  namespace: ${1}
spec:
  limits:
    - type: Container
      default:
        cpu: "500m"
        memory: "512Mi"
      defaultRequest:
        cpu: "100m"
        memory: "128Mi"
EOF
}

render_resourcequota() {
  # $1=namespace $2=quotaProfile (only "small" is currently supported)
  cat <<EOF
apiVersion: v1
kind: ResourceQuota
metadata:
  name: default-quota
  namespace: ${1}
spec:
  hard:
    requests.cpu: "1"
    requests.memory: "1Gi"
    limits.cpu: "2"
    limits.memory: "2Gi"
    pods: "10"
EOF
}

render_gitrepository() {
  # $1=name $2=namespace $3=repository $4=branch
  cat <<EOF
apiVersion: source.toolkit.fluxcd.io/v1
kind: GitRepository
metadata:
  name: ${1}
  namespace: ${2}
spec:
  interval: ${GITREPOSITORY_INTERVAL}
  url: ${3}
  ref:
    branch: ${4}
EOF
}

render_kustomization() {
  # $1=name $2=namespace $3=path $4=gitRepositoryName
  cat <<EOF
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: ${1}
  namespace: ${2}
spec:
  interval: ${KUSTOMIZATION_INTERVAL}
  timeout: ${KUSTOMIZATION_TIMEOUT}
  path: ${3}
  prune: true
  wait: true
  serviceAccountName: flux-deployer
  targetNamespace: ${2}
  sourceRef:
    kind: GitRepository
    name: ${4}
EOF
}

main() {
  local config_file='' output_dir=''
  while (($#)); do
    case "$1" in
      --config)
        config_file="$2"
        shift 2
        ;;
      --output)
        output_dir="$2"
        shift 2
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        err "unknown argument: $1"
        usage
        exit 1
        ;;
    esac
  done

  if [[ -z "${config_file}" || -z "${output_dir}" ]]; then
    usage
    exit 1
  fi
  if [[ ! -f "${config_file}" ]]; then
    err "config file not found: ${config_file}"
    exit 1
  fi

  check_yq

  local config_json
  config_json=$(yq -o=json '.' "${config_file}")

  local project_name project_repository project_branch quota_profile
  project_name=$(jq -r '.project.name // empty' <<<"${config_json}")
  project_repository=$(jq -r '.project.repository // empty' <<<"${config_json}")
  project_branch=$(jq -r '.project.branch // empty' <<<"${config_json}")
  quota_profile=$(jq -r '.resources.quotaProfile // empty' <<<"${config_json}")

  if [[ -z "${project_name}" || -z "${project_repository}" || -z "${project_branch}" ]]; then
    err 'project.name, project.repository, and project.branch are required'
    exit 1
  fi
  if ! is_valid_k8s_name "${project_name}"; then
    err "project.name '${project_name}' is not a valid Kubernetes name segment"
    exit 1
  fi
  if [[ "${project_repository}" != https://* ]]; then
    err "project.repository must be an https:// URL (public-repository, credential-free GitRepository): ${project_repository}"
    exit 1
  fi
  if [[ ",${SUPPORTED_QUOTA_PROFILES}," != *",${quota_profile},"* ]]; then
    err "resources.quotaProfile '${quota_profile}' is not one of: ${SUPPORTED_QUOTA_PROFILES}"
    exit 1
  fi

  local env_count
  env_count=$(jq '.environments | length' <<<"${config_json}")
  if ((env_count == 0)); then
    err 'at least one entry under environments is required'
    exit 1
  fi

  mkdir -p "${output_dir}"

  local descriptor_environments=''
  local i env_name env_namespace env_path flux_object_name
  for ((i = 0; i < env_count; i++)); do
    env_name=$(jq -r ".environments[${i}].name" <<<"${config_json}")
    env_namespace=$(jq -r ".environments[${i}].namespace" <<<"${config_json}")
    env_path=$(jq -r ".environments[${i}].path" <<<"${config_json}")

    if [[ -z "${env_name}" || -z "${env_namespace}" || -z "${env_path}" ]]; then
      err "environments[${i}] is missing name, namespace, or path"
      exit 1
    fi
    if ! is_valid_k8s_name "${env_namespace}"; then
      err "environments[${i}].namespace '${env_namespace}' is not a valid Kubernetes namespace name"
      exit 1
    fi

    flux_object_name="${project_name}-${env_name}"
    local env_dir="${output_dir}/${env_name}"
    mkdir -p "${env_dir}"

    render_namespace "${env_namespace}" >"${env_dir}/namespace.yaml"
    render_serviceaccount "${env_namespace}" >"${env_dir}/serviceaccount.yaml"
    render_role "${env_namespace}" >"${env_dir}/role.yaml"
    render_rolebinding "${env_namespace}" >"${env_dir}/rolebinding.yaml"
    render_limitrange "${env_namespace}" >"${env_dir}/limitrange.yaml"
    render_resourcequota "${env_namespace}" "${quota_profile}" >"${env_dir}/resourcequota.yaml"
    render_gitrepository "${flux_object_name}" "${env_namespace}" "${project_repository}" "${project_branch}" >"${env_dir}/gitrepository.yaml"
    render_kustomization "${flux_object_name}" "${env_namespace}" "${env_path}" "${flux_object_name}" >"${env_dir}/flux-kustomization.yaml"

    log "rendered ${env_dir}/ (namespace ${env_namespace}, Flux objects ${flux_object_name})"

    descriptor_environments+="    ${env_name}:
      namespace: ${env_namespace}
      manifestPath: ${env_path}
      fluxKustomization: ${flux_object_name}
"
  done

  local ingress_public tls_mode='platform-default-origin-certificate'
  ingress_public=$(jq -r '.ingress.public // false' <<<"${config_json}")

  cat <<EOF >"${output_dir}/deployment-target.yaml"
apiVersion: portfolio.platform/v1alpha1
kind: DeploymentTarget
metadata:
  name: ${project_name}
spec:
  deploymentModel: flux
  repository:
    trackedBranch: ${project_branch}
  environments:
${descriptor_environments}  ingress:
    controller: traefik
    public: ${ingress_public}
    publicTrafficMustUseCloudflare: true
    tlsMode: ${tls_mode}
  images:
    immutableDigestRequired: true
  reconciliation:
    prune: true
    healthWait: true
EOF

  log "rendered ${output_dir}/deployment-target.yaml"
  log ''
  log 'Review every file above before applying anything. This script does not'
  log 'apply, does not touch the cluster, and generates no Secret.'
}

main "$@"

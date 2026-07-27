FROM mcr.microsoft.com/devcontainers/base:2-noble

ARG YQ_VERSION="v4.53.3"

RUN apt-get update \
    && apt-get install --yes --no-install-recommends \
        ca-certificates \
        curl \
        jq \
        openssh-client \
        shellcheck \
        shfmt \
    && rm -rf /var/lib/apt/lists/* \
    && install -d -o vscode -g vscode /home/vscode/.cache \
    && case "$(dpkg --print-architecture)" in \
        amd64) \
          yq_arch="amd64"; \
          yq_sha256="fa52a4e758c63d38299163fbdd1edfb4c4963247918bf9c1c5d31d84789eded4" \
          ;; \
        arm64) \
          yq_arch="arm64"; \
          yq_sha256="578648e463a11c1b6db6010cbf41eafed6bee79466fcffa1bb446672cf7945ea" \
          ;; \
        *) \
          echo "Unsupported architecture for yq" >&2; \
          exit 1 \
          ;; \
      esac \
    && curl --fail --silent --show-error --location \
      --output /usr/local/bin/yq \
      "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_${yq_arch}" \
    && echo "${yq_sha256}  /usr/local/bin/yq" | sha256sum --check --strict \
    && chmod 0755 /usr/local/bin/yq

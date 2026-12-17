set shell := ["bash", "-euo", "pipefail", "-c"]
set dotenv-load
set positional-arguments

env := env_var_or_default("TF_ENV", "gcp-poc")
env_dir := "infra/envs/" + env

# List available recipes
default:
    @{{just_executable()}} --list

# One-time GCP project bootstrap (APIs, state bucket, tf-worker SA & impersonation)
bootstrap:
    ./bootstrap-gcp.sh

# Initialize OpenTofu for the active env (uses backend.hcl if present, else ${PROJECT_ID}-tfstate)
init *args:
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ -f "{{env_dir}}/backend.hcl" ]]; then
        exec tofu -chdir="{{env_dir}}" init -backend-config=backend.hcl "$@"
    else
        : "${PROJECT_ID:?Set PROJECT_ID in .env or create {{env_dir}}/backend.hcl}"
        exec tofu -chdir="{{env_dir}}" init -backend-config="bucket=${PROJECT_ID}-tfstate" "$@"
    fi

# Preview OpenTofu changes
plan *args:
    @{{just_executable()}} env="{{env}}" _tofu plan "$@"

# Apply OpenTofu changes
apply *args:
    @{{just_executable()}} env="{{env}}" _tofu apply "$@"

# Fetch cluster kubeconfig and merge it into ~/.kube/config
kubeconfig:
    #!/usr/bin/env bash
    set -euo pipefail
    target="$HOME/.kube/config"
    mkdir -p "$HOME/.kube"
    tmp="$(mktemp)"
    trap 'rm -f "$tmp" "${tmp}.merged"' EXIT

    tofu -chdir="{{env_dir}}" output -raw kubeconfig > "$tmp"
    chmod 600 "$tmp"

    ctx="$(kubectl --kubeconfig="$tmp" config view -o jsonpath='{.contexts[0].name}')"
    cluster="$(kubectl --kubeconfig="$tmp" config view -o jsonpath='{.contexts[0].context.cluster}')"
    user="$(kubectl --kubeconfig="$tmp" config view -o jsonpath='{.contexts[0].context.user}')"

    if [[ -z "$ctx" || -z "$cluster" || -z "$user" ]]; then
        echo "ERROR: Could not parse context/cluster/user from OpenTofu kubeconfig output." >&2
        exit 1
    fi

    if [[ -f "$target" ]]; then
        cp "$target" "${target}.bak"
        kubectl --kubeconfig="$target" config delete-context "$ctx" >/dev/null 2>&1 || true
        kubectl --kubeconfig="$target" config delete-cluster "$cluster" >/dev/null 2>&1 || true
        kubectl --kubeconfig="$target" config delete-user "$user" >/dev/null 2>&1 || true

        KUBECONFIG="$target:$tmp" kubectl config view --flatten > "${tmp}.merged"
        mv "${tmp}.merged" "$target"
    else
        cp "$tmp" "$target"
    fi

    chmod 600 "$target"
    kubectl --kubeconfig="$target" config use-context "$ctx" >/dev/null
    echo "==> Merged '${ctx}' into ${target} and set as current context."

# Port-forward the Kelos Web Console to http://localhost:8080 and print its static auth token
kelos-console port="8080":
    #!/usr/bin/env bash
    set -euo pipefail
    token="$(kubectl -n kelos-system get secret kelos-console-auth -o jsonpath='{.data.token}' | base64 -d)"
    echo "==> Kelos Console: http://localhost:{{port}}"
    echo "==> Auth token:    ${token}"
    echo ""
    exec kubectl -n kelos-system port-forward svc/kelos-console-server "{{port}}:80"

# Destroy only the Talos cluster & Flux bootstrap state (keeps foundation/KMS & Talos image; skips health-check refresh)
destroy-cluster *args:
    @{{just_executable()}} env="{{env}}" destroy -refresh=false -target=module.flux_bootstrap -target=module.factory_cluster "$@"

# Destroy OpenTofu resources (pass `-target=module.factory_cluster` to keep foundation/KMS)
[confirm("Destroy OpenTofu resources? [y/N]")]
destroy *args:
    #!/usr/bin/env bash
    set -euo pipefail
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT

    ctx=""
    cluster=""
    user=""
    if tofu -chdir="{{env_dir}}" output -raw kubeconfig > "$tmp" 2>/dev/null && [[ -s "$tmp" ]]; then
        ctx="$(kubectl --kubeconfig="$tmp" config view -o jsonpath='{.contexts[0].name}' 2>/dev/null || true)"
        cluster="$(kubectl --kubeconfig="$tmp" config view -o jsonpath='{.contexts[0].context.cluster}' 2>/dev/null || true)"
        user="$(kubectl --kubeconfig="$tmp" config view -o jsonpath='{.contexts[0].context.user}' 2>/dev/null || true)"
    fi

    {{just_executable()}} env="{{env}}" _tofu destroy "$@"

    remaining="$(tofu -chdir="{{env_dir}}" output -raw kubeconfig 2>/dev/null || true)"
    if [[ -n "$ctx" && -z "$remaining" ]]; then
        target="$HOME/.kube/config"
        if [[ -f "$target" ]]; then
            kubectl --kubeconfig="$target" config delete-context "$ctx" >/dev/null 2>&1 || true
            [[ -n "$cluster" ]] && kubectl --kubeconfig="$target" config delete-cluster "$cluster" >/dev/null 2>&1 || true
            [[ -n "$user" ]] && kubectl --kubeconfig="$target" config delete-user "$user" >/dev/null 2>&1 || true

            if [[ "$(kubectl --kubeconfig="$target" config current-context 2>/dev/null || true)" == "$ctx" ]]; then
                next_ctx="$(kubectl --kubeconfig="$target" config get-contexts -o name 2>/dev/null | head -n 1 || true)"
                if [[ -n "$next_ctx" ]]; then
                    kubectl --kubeconfig="$target" config use-context "$next_ctx" >/dev/null
                else
                    kubectl --kubeconfig="$target" config unset current-context >/dev/null 2>&1 || true
                fi
            fi
            echo "==> Removed '${ctx}' from ${target}."
        fi
        rm -f kubeconfig
    fi

# Internal wrapper: auto-populates TF_VAR_impersonate_service_account and TF_VAR_admin_cidrs
[private]
_tofu cmd *args:
    #!/usr/bin/env bash
    set -euo pipefail
    cmd="$1"
    shift

    if [[ -z "${TF_VAR_impersonate_service_account:-}" && -n "${PROJECT_ID:-}" ]]; then
        export TF_VAR_impersonate_service_account="tf-worker@${PROJECT_ID}.iam.gserviceaccount.com"
    fi

    if [[ -z "${TF_VAR_admin_cidrs:-}" ]] && ! grep -qE '^\s*admin_cidrs\s*=' "{{env_dir}}/terraform.tfvars" 2>/dev/null; then
        ip="$(curl -4 -fsS --max-time 5 https://ifconfig.me 2>/dev/null || curl -4 -fsS --max-time 5 https://api.ipify.org)"
        ip="${ip//$'\r'/}"
        ip="${ip//$'\n'/}"
        if [[ ! "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            echo "ERROR: Could not detect valid public IPv4 address (got: '${ip}')." >&2
            exit 1
        fi
        echo "==> Using detected admin CIDR: ${ip}/32" >&2
        export TF_VAR_admin_cidrs="[\"${ip}/32\"]"
    fi

    exec tofu -chdir="{{env_dir}}" "$cmd" "$@"

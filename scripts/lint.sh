#!/usr/bin/env bash
# Static checks, run locally and in CI. Fast, and never touches your .env.
#
# Prefer tools from PATH (mise install). Without them, hadolint and shellcheck
# fall back to pinned images; actionlint, zizmor and gitleaks are skipped
# unless CI=true (then they are required).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
env_file="$tmp/.env" failures=0

check() {
	local name="$1"
	shift
	if "$@"; then printf '  ok    %s\n' "$name"; else printf '  FAIL  %s\n' "$name"; failures=$((failures + 1)); fi
}

# A local binary if it runs (a version-manager shim without a pin does not), else empty.
have() { command -v "$1" > /dev/null 2>&1 && "$1" --version > /dev/null 2>&1; }

# Every shell script in the repository, the image's included.
shell_scripts=(scripts/*.sh image/*.sh)

hadolint_dockerfile() {
	if have hadolint; then hadolint Dockerfile
	else docker run --rm -i hadolint/hadolint:2.15.1-alpine < Dockerfile; fi
}

shellcheck_scripts() {
	if have shellcheck; then shellcheck "${shell_scripts[@]}"
	else docker run --rm -v "$PWD:/work:ro" -w /work koalaman/shellcheck:v0.11.0 "${shell_scripts[@]}"; fi
}

actionlint_workflows() {
	if have actionlint; then actionlint
	elif [[ "${CI:-}" = true ]]; then
		printf 'actionlint required in CI (mise install)\n' >&2
		return 1
	else
		printf 'skip (install actionlint or run mise install)\n'
		return 0
	fi
}

zizmor_workflows() {
	if ! have zizmor; then
		if [[ "${CI:-}" = true ]]; then
			printf 'zizmor required in CI (mise install)\n' >&2
			return 1
		fi
		printf 'skip (install zizmor or run mise install)\n'
		return 0
	fi
	if [[ -n "${GH_TOKEN:-}" ]]; then
		zizmor --no-progress .github/workflows
	else
		env -u GH_TOKEN zizmor --no-progress --offline .github/workflows
	fi
}

gitleaks_history() {
	if have gitleaks; then gitleaks git --no-banner --redact --log-level=warn .
	elif [[ "${CI:-}" = true ]]; then
		printf 'gitleaks required in CI (mise install)\n' >&2
		return 1
	else
		printf 'skip (install gitleaks or run mise install)\n'
		return 0
	fi
}

compose_json() { docker compose --env-file "$1" config --format json | tr -d '\n '; }

# The README's first command must produce a file compose accepts.
compose_config_is_valid() { docker compose --env-file "$env_file" config --quiet; }

# No WORKSPACE, no guess: compose must stop and say what to set and how, not
# mount some other folder as the session's home.
compose_refuses_without_a_workspace() {
	local out
	grep -v '^WORKSPACE=' "$env_file" > "$tmp/partial.env" || true
	if out="$(docker compose --env-file "$tmp/partial.env" config 2>&1)"; then
		printf 'compose accepted an .env with no WORKSPACE\n' >&2
		return 1
	fi
	printf '%s\n' "$out" | grep -q WORKSPACE && printf '%s\n' "$out" | grep -q 'write-env.sh'
}

# The workspace is mounted at its own path (a drifted target breaks every
# absolute path in it), it is the only host path the container sees, and the
# port listens on loopback unless BIND_ADDRESS says otherwise.
compose_exposes_only_the_workspace_on_loopback() {
	local json binds folder
	json="$(compose_json "$env_file")" || return 1
	folder="$(sed -n "s/^WORKSPACE='\(.*\)'\$/\1/p" "$env_file")"
	printf '%s' "$json" | grep -qF "\"type\":\"bind\",\"source\":\"$folder\",\"target\":\"$folder\"" ||
		{ printf 'workspace %s not mounted at its own path\n' "$folder" >&2; return 1; }
	binds="$(printf '%s' "$json" | grep -o '"type":"bind"' | wc -l | tr -d ' ')"
	[[ "$binds" = 1 ]] || { printf 'expected 1 bind mount, got %s\n' "$binds" >&2; return 1; }
	printf '%s' "$json" | grep -qF '"host_ip":"127.0.0.1"' ||
		{ printf 'port not bound to 127.0.0.1 by default\n' >&2; return 1; }
}

# A $ or " #" in the folder's path must reach compose as part of the path.
odd_workspace_survives_compose() {
	local folder="$tmp/a \$dollar #hash"
	mkdir -p "$folder"
	# write-env.sh resolves links (macOS's /var is /private/var); compare with that.
	folder="$(cd "$folder" && pwd -P)"
	WRITE_ENV_TARGET="$tmp/odd.env" scripts/write-env.sh "$folder" > /dev/null 2>&1 || return 1
	docker compose --env-file "$tmp/odd.env" config --format json | grep -qF "\"source\": \"${folder//\$/\$\$}\""
}

# Every variable compose reads is documented in .env.example.
env_example_documents_compose() {
	local var missing=0
	while read -r var; do
		grep -qE "^#?$var=" .env.example || { printf '%s is not in .env.example\n' "$var" >&2; missing=1; }
	done < <(grep -oE '[$][{][A-Z_]+' compose.yaml | cut -c3- | sort -u)
	return "$missing"
}

# The workspace is the user's own folder: nothing may change its ownership. The
# only recursive chown allowed is the entrypoint's, of the state volume; the
# account is created without a home (-M), and never moved (-m) or renumbered
# (usermod -u re-owns everything under the home).
image_never_reowns_the_workspace() {
	local code
	code="$(grep -hv '^[[:space:]]*#' Dockerfile image/*)"
	# The pattern is the entrypoint's literal text, $ signs included.
	# shellcheck disable=SC2016
	if printf '%s\n' "$code" | grep -E '\bchown\b[^|;&]*[[:space:]]-[a-zA-Z]*R' |
		grep -vqxE '[[:space:]]*chown -hR "\$puid:\$pgid" "\$state"'; then
		printf 'a recursive chown other than the state volume\n' >&2
		return 1
	fi
	printf '%s\n' "$code" | grep -E '\buseradd\b' | grep -qv -- ' -M ' &&
		{ printf 'useradd without -M\n' >&2; return 1; }
	! printf '%s\n' "$code" | grep -qE '\busermod\b.*([[:space:]]-[a-zA-Z]*[mu]|--move-home|--uid)'
}

# The settings of the old layout (before 0.2) survive only where they belong:
# the changelog's history and write-env.sh's migration. Anywhere else they
# would document or read a setting that no longer exists.
no_retired_settings() {
	local found
	found="$(git ls-files --cached --others --exclude-standard |
		grep -vxE 'CHANGELOG.md|scripts/write-env.sh|scripts/lint.sh' |
		xargs grep -nwE 'HOME_DIR|HOST_USER|HOST_UID|HOST_GID|HOST_SHADOW|DISABLE_AUTH' 2> /dev/null || true)"
	[[ -z "$found" ]] || { printf '%s\n' "$found" >&2; return 1; }
}

WRITE_ENV_TARGET="$env_file" scripts/write-env.sh > /dev/null 2>&1

check "Dockerfile (hadolint)" hadolint_dockerfile
check "shell scripts (shellcheck)" shellcheck_scripts
check "workflows (actionlint)" actionlint_workflows
check "workflows (zizmor)" zizmor_workflows
check "secrets (gitleaks)" gitleaks_history
check "compose config is valid" compose_config_is_valid
check "compose refuses without WORKSPACE" compose_refuses_without_a_workspace
check "only the workspace is mounted, at its own path; port on loopback" compose_exposes_only_the_workspace_on_loopback
check "a folder with \$ and # survives compose" odd_workspace_survives_compose
check ".env.example documents every compose variable" env_example_documents_compose
check "the image never re-owns the workspace" image_never_reowns_the_workspace
check "no setting of the old layout outside the changelog and migration" no_retired_settings

[[ "$failures" -eq 0 ]] || { printf '\n%s check(s) failed\n' "$failures"; exit 1; }
printf '\nall lint checks passed\n'

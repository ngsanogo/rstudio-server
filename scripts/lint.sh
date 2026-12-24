#!/usr/bin/env bash
# Static checks, run locally and in CI. Fast, and never touches your .env.
#
# The linters come from PATH: `mise install` provides the versions pinned in
# mise.toml. One that is missing is skipped locally and a failure in CI.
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

# linter NAME ARGS...: run it if it is installed and runs (a version-manager
# shim without a pin does not).
linter() {
	if command -v "$1" > /dev/null 2>&1 && "$1" --version > /dev/null 2>&1; then
		"$@"
	elif [[ "${CI:-}" = true ]]; then
		printf '%s is required in CI (mise install)\n' "$1" >&2
		return 1
	else
		printf 'skip: %s is not installed (mise install)\n' "$1"
	fi
}

# zizmor's online audits need a token; without one (an empty GH_TOKEN counts as
# none) it runs offline.
zizmor_workflows() {
	if [[ -n "${GH_TOKEN:-}" ]]; then
		linter zizmor --no-progress .github/workflows
	else
		(unset GH_TOKEN && linter zizmor --no-progress --offline .github/workflows)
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

# Compose builds from this clone. A registry name would pull a package instead.
compose_builds_from_this_clone() {
	local json
	json="$(compose_json "$env_file")" || return 1
	printf '%s' "$json" | grep -q '"image":"rstudio-server:local"' ||
		{ printf 'compose default image is not rstudio-server:local\n' >&2; return 1; }
	printf '%s' "$json" | grep -q '"pull_policy":"build"' ||
		{ printf 'compose does not build from this clone\n' >&2; return 1; }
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

WRITE_ENV_TARGET="$env_file" scripts/write-env.sh > /dev/null 2>&1

check "Dockerfile (hadolint)" linter hadolint Dockerfile
check "shell scripts (shellcheck)" linter shellcheck scripts/*.sh image/*.sh
check "workflows (actionlint)" linter actionlint
check "workflows (zizmor)" zizmor_workflows
check "secrets (gitleaks)" linter gitleaks git --no-banner --redact --log-level=warn .
check "compose config is valid" compose_config_is_valid
check "compose builds from this clone" compose_builds_from_this_clone
check "compose refuses without WORKSPACE" compose_refuses_without_a_workspace
check "only the workspace is mounted, at its own path; port on loopback" compose_exposes_only_the_workspace_on_loopback
check "a folder with \$ and # survives compose" odd_workspace_survives_compose
check ".env.example documents every compose variable" env_example_documents_compose
check "the image never re-owns the workspace" image_never_reowns_the_workspace

[[ "$failures" -eq 0 ]] || { printf '\n%s check(s) failed\n' "$failures"; exit 1; }
printf '\nall lint checks passed\n'

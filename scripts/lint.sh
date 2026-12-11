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
have() { command -v "$1" >/dev/null 2>&1 && "$1" --version >/dev/null 2>&1; }

hadolint_dockerfile() {
	if have hadolint; then hadolint Dockerfile
	else docker run --rm -i hadolint/hadolint:2.15.1-alpine < Dockerfile; fi
}

shellcheck_scripts() {
	if have shellcheck; then shellcheck scripts/*.sh
	else docker run --rm -v "$PWD:/work:ro" -w /work koalaman/shellcheck:v0.11.0 scripts/*.sh; fi
}

actionlint_workflows() {
	if have actionlint; then actionlint
	elif [ "${CI:-}" = true ]; then
		printf 'actionlint required in CI (mise install)\n' >&2
		return 1
	else
		printf 'skip (install actionlint or run mise install)\n'
		return 0
	fi
}

zizmor_workflows() {
	if ! have zizmor; then
		if [ "${CI:-}" = true ]; then
			printf 'zizmor required in CI (mise install)\n' >&2
			return 1
		fi
		printf 'skip (install zizmor or run mise install)\n'
		return 0
	fi
	if [ -n "${GH_TOKEN:-}" ]; then
		zizmor --no-progress .github/workflows
	else
		env -u GH_TOKEN zizmor --no-progress --offline .github/workflows
	fi
}

gitleaks_history() {
	if have gitleaks; then gitleaks git --no-banner --redact --log-level=warn .
	elif [ "${CI:-}" = true ]; then
		printf 'gitleaks required in CI (mise install)\n' >&2
		return 1
	else
		printf 'skip (install gitleaks or run mise install)\n'
		return 0
	fi
}

# The README's first command must produce a file compose accepts.
compose_config_is_valid() { docker compose --env-file "$env_file" config --quiet; }

# No HOME_DIR or HOST_USER, no guess: compose must stop and say what to run,
# not mount some other tree as your home.
compose_refuses_without_the_host_account() {
	local key out
	for key in HOME_DIR HOST_USER; do
		grep -v "^$key=" "$env_file" > "$tmp/partial.env" || true
		if out="$(docker compose --env-file "$tmp/partial.env" config 2>&1)"; then
			printf 'compose accepted an .env with no %s\n' "$key" >&2
			return 1
		fi
		printf '%s\n' "$out" | grep -q "$key" && printf '%s\n' "$out" | grep -q 'write-env.sh' || return 1
	done
}

# The home is mounted at its own path (a drifted target breaks every absolute
# path in it) and the host's password hashes read-only (a writable one would let
# the session's sudo change host passwords). Only those two binds leave the host.
compose_mounts_are_safe() {
	local json
	json="$(docker compose --env-file "$env_file" config --format json | tr -d '\n ')" || return 1
	printf '%s' "$json" | grep -qF "\"type\":\"bind\",\"source\":\"$HOME\",\"target\":\"$HOME\"" || return 1
	printf '%s' "$json" | grep -qF '"source":"/etc/shadow","target":"/run/host/shadow","read_only":true' || return 1
	# No other host binds (workbench state must be named volumes).
	local binds
	binds="$(printf '%s' "$json" | grep -o '"type":"bind"' | wc -l | tr -d ' ')"
	[ "$binds" = 2 ] || { printf 'expected 2 bind mounts, got %s\n' "$binds" >&2; return 1; }
}

# A $ or " #" in the home path must reach compose as part of the path.
odd_home_survives_compose() {
	local home="$tmp/a \$dollar #hash"
	mkdir -p "$home"
	HOME="$home" WRITE_ENV_TARGET="$tmp/odd.env" scripts/write-env.sh >/dev/null 2>&1 || return 1
	docker compose --env-file "$tmp/odd.env" config --format json | grep -qF "\"source\": \"${home//\$/\$\$}\""
}

# rocker's 02_userconf runs `chown -R` through the mounted home. Ours replaces it.
dockerfile_replaces_userconf_without_chown_r() {
	grep -qE '^COPY .* /etc/cont-init\.d/02_userconf$' Dockerfile || return 1
	! grep -v '^[[:space:]]*#' Dockerfile | grep -qE 'chown +(-[a-zA-Z]*R|--recursive)'
}

WRITE_ENV_TARGET="$env_file" scripts/write-env.sh >/dev/null 2>&1

check "Dockerfile (hadolint)" hadolint_dockerfile
check "scripts (shellcheck)" shellcheck_scripts
check "workflows (actionlint)" actionlint_workflows
check "workflows (zizmor)" zizmor_workflows
check "secrets (gitleaks)" gitleaks_history
check "compose config is valid" compose_config_is_valid
check "compose refuses without HOME_DIR or HOST_USER" compose_refuses_without_the_host_account
check "home mounted in place, shadow read-only, two binds only" compose_mounts_are_safe
check "home with \$ and # survives compose" odd_home_survives_compose
check "Dockerfile replaces 02_userconf, no chown -R" dockerfile_replaces_userconf_without_chown_r

[ "$failures" -eq 0 ] || { printf '\n%s check(s) failed\n' "$failures"; exit 1; }
printf '\nall lint checks passed\n'

#!/usr/bin/env bash
# Static checks, run locally and in CI. Fast, and never touches your .env.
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

# A local binary if it runs (a version-manager shim without a pin does not), else the image.
have() { "$1" --version >/dev/null 2>&1; }

hadolint_dockerfile() {
	if have hadolint; then hadolint Dockerfile; else docker run --rm -i hadolint/hadolint:2.12.0-alpine < Dockerfile; fi
}

shellcheck_scripts() {
	if have shellcheck; then shellcheck scripts/*.sh
	else docker run --rm -v "$PWD:/work:ro" -w /work koalaman/shellcheck:v0.11.0 scripts/*.sh; fi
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
# the session's sudo change host passwords).
compose_mounts_are_safe() {
	local json
	json="$(docker compose --env-file "$env_file" config --format json | tr -d '\n ')" || return 1
	printf '%s' "$json" | grep -qF "\"type\":\"bind\",\"source\":\"$HOME\",\"target\":\"$HOME\"" || return 1
	printf '%s' "$json" | grep -qF '"source":"/etc/shadow","target":"/run/host/shadow","read_only":true'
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
check "compose config is valid" compose_config_is_valid
check "compose refuses without HOME_DIR or HOST_USER" compose_refuses_without_the_host_account
check "home mounted in place, shadow read-only" compose_mounts_are_safe
check "home with \$ and # survives compose" odd_home_survives_compose
check "Dockerfile replaces 02_userconf, no chown -R" dockerfile_replaces_userconf_without_chown_r

[ "$failures" -eq 0 ] || { printf '\n%s check(s) failed\n' "$failures"; exit 1; }
printf '\nall lint checks passed\n'

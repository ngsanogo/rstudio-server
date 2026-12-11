#!/usr/bin/env bash
# Builds the image and starts it on an isolated compose project (own port,
# home and shadow), so it is safe next to a live workbench.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

PROJECT="${SMOKE_PROJECT:-rstudio-smoke}"
PORT="${SMOKE_PORT:-18787}"
IMAGE="rstudio-workbench:smoke"
ACCOUNT="${SMOKE_USER:-workbench}" # not the caller's name: it must rename the image's rstudio account
BROWSER="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"

workdir="$(mktemp -d)"
env_file="$workdir/env" home="$workdir/home" failures=0
compose() { docker compose --env-file "$env_file" -p "$PROJECT" "$@"; }
in_container() { compose exec -T --user "$ACCOUNT" rstudio "$@"; }
owner_of() { stat -c %u "$1" 2>/dev/null || stat -f %u "$1"; }
trap 'compose down --volumes --remove-orphans >/dev/null 2>&1 || true; rm -rf "$workdir"' EXIT

check() {
	local name="$1" output
	shift
	if output="$("$@" 2>&1)"; then printf '  ok    %s\n' "$name"
	else printf '  FAIL  %s\n%s\n' "$name" "$(printf '%s\n' "$output" | sed 's/^/          /')"; failures=$((failures + 1)); fi
}

session_is_the_host_account() {
	local seen
	# shellcheck disable=SC2016
	seen="$(in_container bash -c 'printf "%s %s %s" "$(id -un)" "$(id -u)" "$HOME"')"
	[ "$seen" = "$ACCOUNT $(id -u) $home" ] || { printf 'got "%s"\n' "$seen"; return 1; }
	if compose exec -T rstudio getent passwd rstudio; then return 1; fi # the image's own account is gone
	[ "$(compose exec -T rstudio getent shadow "$ACCOUNT" | cut -d: -f2)" = "$hash" ]
}

# What rocker's own 02_userconf got wrong: files in the home must stay the caller's.
home_files_belong_to_the_caller() {
	in_container touch "$home/probe" || return 1
	[ "$(owner_of "$home/probe")" = "$(id -u)" ] && [ "$(owner_of "$home/existing")" = "$(id -u)" ]
}

workbench_state_is_writable() {
	# shellcheck disable=SC2016
	in_container bash -c '
		uid="$(id -u)"
		for dir in /var/lib/workbench/r-library /var/lib/workbench/rstudio-state /var/lib/workbench/rstudio-config; do
			[ "$(stat -c %u "$dir")" = "$uid" ] || { printf "%s not owned by session user\n" "$dir"; exit 1; }
		done
	'
	in_container Rscript -e 'p <- .libPaths()[1]; stopifnot(startsWith(p, "/var/lib/workbench/r-library/"), file.access(p, 2) == 0)'
}

rstudio_serves_the_sign_in_page() {
	local url
	url="$(curl -fsS -L -A "$BROWSER" -o /dev/null -w '%{url_effective}' "http://127.0.0.1:$PORT/")"
	case "$url" in *auth-sign-in*) ;; *) printf 'landed on %s\n' "$url"; return 1 ;; esac
}

mkdir -p "$home"
touch "$home/existing"
cat > "$env_file" <<EOF
HOST_USER=$ACCOUNT
HOST_UID=$(id -u)
HOST_GID=$(id -g)
HOME_DIR=$home
HOST_SHADOW=$workdir/shadow
PORT=$PORT
IMAGE=$IMAGE
EOF

compose build
hash="$(printf 'smoke-%s' "$$" | docker run --rm -i --entrypoint openssl "$IMAGE" passwd -6 -stdin)"
printf '%s:%s:20000:0:99999:7:::\n' "$ACCOUNT" "$hash" > "$workdir/shadow"
compose up --detach --wait --wait-timeout 180 # waits for the compose healthcheck: RStudio answering

check "session account is the host account at the mounted home" session_is_the_host_account
check "files in the home stay the caller's" home_files_belong_to_the_caller
check "workbench volumes are owned by the session, R library is writable" workbench_state_is_writable
check "an unauthenticated visit lands on sign-in" rstudio_serves_the_sign_in_page

[ "$failures" -eq 0 ] || { printf '\n%s check(s) failed\n' "$failures"; exit 1; }
printf '\nall checks passed\n'

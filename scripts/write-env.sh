#!/usr/bin/env bash
# Writes .env: who you are on this machine and where your home is.
# On hosts without /etc/shadow (macOS), also creates host-shadow for sign-in.
#
#   scripts/write-env.sh        # refuses to clobber an existing .env
#   scripts/write-env.sh -f     # overwrite it, keeping your own overrides
#
# HOST_UID / HOST_GID, not UID / GID: the shell's UID is readonly and an exported
# one would silently win over .env. WRITE_ENV_TARGET overrides the destination
# (scripts/lint.sh uses it so it never touches your real .env).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

target="${WRITE_ENV_TARGET:-.env}"
force=false
case "${1-}" in
	-f | --force) force=true ;;
	"") ;;
	*) printf 'usage: %s [-f]\n' "$0" >&2; exit 2 ;;
esac

if [ -e "$target" ] && [ "$force" = false ]; then
	printf '%s already exists. Pass -f to overwrite it.\n' "$target" >&2
	exit 1
fi

# /etc/localtime links into the zoneinfo tree on macOS and Linux; UTC otherwise.
link="$(readlink /etc/localtime 2>/dev/null || true)"
case "$link" in
	*/zoneinfo/*) timezone="${link#*/zoneinfo/}" ;;
	*) timezone=Etc/UTC ;;
esac

# On -f keep what the user set (HOME_DIR, PORT, HOST_SHADOW, ...); refresh the rest.
preserve=""
if [ -e "$target" ]; then
	preserve="$(grep -E -v '^(#|$|HOST_USER=|HOST_UID=|HOST_GID=|TZ=)' "$target" || true)"
fi

# Single-quoted so compose reads `$` and ` #` in the path literally.
home_dir_line=""
if ! printf '%s\n' "$preserve" | grep -q '^HOME_DIR='; then
	home="${HOME:?is unset, so the home to mount cannot be resolved -- set HOME_DIR in $target by hand}"
	case "$home" in
	*"'"*) printf '%s contains a single quote -- set HOME_DIR in %s by hand\n' "$home" "$target" >&2; exit 1 ;;
	esac
	home_dir_line="HOME_DIR='$home'"
fi

# Assemble beside the target and rename, so a failure leaves the old .env intact.
tmp="$(mktemp "$target.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
chmod 0600 "$tmp"
{
	printf '# Written by scripts/write-env.sh. See .env.example for the rest.\n'
	printf 'HOST_USER=%s\nHOST_UID=%s\nHOST_GID=%s\nTZ=%s\n' "$(id -un)" "$(id -u)" "$(id -g)" "$timezone"
	[ -z "$home_dir_line" ] || printf '%s\n' "$home_dir_line"
	[ -z "$preserve" ] || printf '%s\n' "$preserve"
} > "$tmp"
mv "$tmp" "$target"
trap - EXIT

# Hosts without /etc/shadow need a local password file for RStudio sign-in.
# Skip when writing a non-default target (lint) or when stdin is not a TTY.
ensure_host_shadow() {
	local image shadow_path hash pw env_tmp
	if [ -e /etc/shadow ]; then
		return 0
	fi
	if [ "$target" != .env ]; then
		return 0
	fi
	if [ ! -t 0 ]; then
		printf 'no /etc/shadow and no TTY: set HOST_SHADOW in %s before starting\n' "$target" >&2
		return 0
	fi
	if grep -q '^HOST_SHADOW=' "$target" && [ "$force" = false ]; then
		return 0
	fi

	shadow_path="$PWD/host-shadow"
	image="$(grep -E '^IMAGE=' "$target" 2>/dev/null | head -1 | cut -d= -f2- || true)"
	image="${image:-rstudio-workbench}"

	if ! docker image inspect "$image" >/dev/null 2>&1; then
		printf 'building image %s (needed to hash the sign-in password)\n' "$image" >&2
		IMAGE="$image" docker compose build
	fi

	printf 'Password for RStudio sign-in: ' >&2
	stty -echo
	IFS= read -r pw
	stty echo
	printf '\n' >&2
	if [ -z "$pw" ]; then
		printf 'empty password refused\n' >&2
		exit 1
	fi
	hash="$(printf '%s' "$pw" | docker run --rm -i --entrypoint openssl "$image" passwd -6 -stdin)"
	unset pw

	(umask 077; printf '%s:%s:\n' "$(id -un)" "$hash" > "$shadow_path")

	# Drop any prior HOST_SHADOW line, then append the absolute path.
	env_tmp="$(mktemp "$target.XXXXXX")"
	grep -v '^HOST_SHADOW=' "$target" > "$env_tmp" || true
	printf 'HOST_SHADOW=%s\n' "$shadow_path" >> "$env_tmp"
	chmod 0600 "$env_tmp"
	mv "$env_tmp" "$target"

	printf 'wrote %s and set HOST_SHADOW\n' "$shadow_path"
}

ensure_host_shadow

printf 'wrote %s:\n' "$target"
sed 's/^/  /' "$target"
printf '\nNext: docker compose up -d --wait\nThen open http://localhost:8787\n'

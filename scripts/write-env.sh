#!/usr/bin/env bash
# Writes .env: who you are on this machine and where your home is.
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

# On -f keep what the user set (HOME_DIR, DATA_DIR, PORT, ...); refresh the rest.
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

printf 'wrote %s:\n' "$target"
sed 's/^/  /' "$target"

# macOS keeps no /etc/shadow; say what to do before `compose up` fails on the mount.
if [ ! -e /etc/shadow ] && ! grep -q '^HOST_SHADOW=' "$target"; then
	printf '\nthis host has no /etc/shadow: set HOST_SHADOW before starting (README, "On macOS")\n' >&2
fi

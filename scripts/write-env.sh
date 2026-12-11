#!/usr/bin/env bash
# Writes .env for this machine: your account name and ids, your time zone, and
# the folder to open in RStudio.
#
#   scripts/write-env.sh              # WORKSPACE = your home
#   scripts/write-env.sh ~/projects   # WORKSPACE = that folder
#   scripts/write-env.sh -f [folder]  # rewrite an existing .env, keeping your
#                                     # other settings (PASSWORD, PORT, ...)
#
# -f also migrates an .env from before 0.2 (HOME_DIR, HOST_USER, HOST_UID,
# HOST_GID, HOST_SHADOW, DISABLE_AUTH, DATA_DIR, and an IMAGE pointing at the
# old locally built rstudio-workbench). WRITE_ENV_TARGET overrides the
# destination (scripts/lint.sh uses it so it never touches your .env).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

target="${WRITE_ENV_TARGET:-.env}"
force=false folder=""
usage() {
	printf 'usage: %s [-f] [folder]\n' "$0" >&2
	exit 2
}
while [[ $# -gt 0 ]]; do
	case "$1" in
	-f | --force) force=true ;;
	-h | --help) usage ;;
	-*) usage ;;
	*) [[ -z "$folder" ]] || usage; folder="$1" ;;
	esac
	shift
done

if [[ -e "$target" ]] && [[ "$force" = false ]]; then
	printf '%s already exists. Pass -f to rewrite it (your other settings are kept).\n' "$target" >&2
	exit 1
fi

# Keys this script owns, and keys of the old layout it replaces.
managed='ACCOUNT|PUID|PGID|TZ|WORKSPACE'
retired='HOME_DIR|HOST_USER|HOST_UID|HOST_GID|HOST_SHADOW|DISABLE_AUTH|DATA_DIR|IMAGE=rstudio-workbench(:[^[:space:]]*)?'
value_of() { sed -n "s/^$1=//p" "$target" 2> /dev/null | tail -n 1 | sed "s/^'\(.*\)'\$/\1/"; }

# The folder: the argument, else the one already set (or an old HOME_DIR), else $HOME.
if [[ -z "$folder" ]] && [[ -e "$target" ]]; then
	folder="$(value_of WORKSPACE)"
	[[ -n "$folder" ]] || folder="$(value_of HOME_DIR)"
fi
folder="${folder:-${HOME:?is unset: pass the folder to open as an argument}}"
[[ -d "$folder" ]] || { printf '%s is not a directory\n' "$folder" >&2; exit 1; }
folder="$(cd "$folder" && pwd -P)"
case "$folder" in
*"'"*) printf '%s contains a single quote: set WORKSPACE in %s by hand\n' "$folder" "$target" >&2; exit 1 ;;
esac

# Your login name if RStudio accepts it as an account name, else the default.
account="$(id -un)"
if ! [[ $account =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
	printf 'note: "%s" is not a valid account name in the container; using "rstudio"\n' "$account" >&2
	account=rstudio
fi

# /etc/localtime links into the zoneinfo tree on macOS and Linux; UTC otherwise.
link="$(readlink /etc/localtime 2> /dev/null || true)"
case "$link" in
*/zoneinfo/*) timezone="${link#*/zoneinfo/}" ;;
*) timezone=Etc/UTC ;;
esac

kept=""
if [[ -e "$target" ]]; then
	kept="$(grep -E -v "^(#|\$|($managed|$retired)(=|\$))" "$target" || true)"
	if grep -qE "^($retired)(=|\$)" "$target"; then
		printf 'migrated %s from the old layout (HOME_DIR, HOST_*, DISABLE_AUTH, DATA_DIR and the old local image are gone)\n' "$target" >&2
		if grep -q '^HOST_SHADOW=' "$target"; then
			printf 'note: the host-shadow file is no longer used; set PASSWORD in %s if you want a sign-in, then delete host-shadow\n' "$target" >&2
		fi
	fi
fi

# Assemble beside the target and rename, so a failure leaves the old file intact.
tmp="$(mktemp "$target.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
chmod 0600 "$tmp"
{
	printf '# Written by scripts/write-env.sh. Every setting: .env.example.\n'
	# Single quotes: Compose reads `$` and ` #` in the path literally.
	printf "WORKSPACE='%s'\n" "$folder"
	printf 'ACCOUNT=%s\nPUID=%s\nPGID=%s\nTZ=%s\n' "$account" "$(id -u)" "$(id -g)" "$timezone"
	[[ -z "$kept" ]] || printf '%s\n' "$kept"
} > "$tmp"
mv "$tmp" "$target"
trap - EXIT

printf 'wrote %s:\n' "$target"
sed -E 's/^(PASSWORD=).+/\1(hidden)/; s/^/  /' "$target"
printf '\nNext: docker compose up -d --wait\nThen open http://localhost:%s\n' "$(value_of PORT | grep . || echo 8787)"

#!/usr/bin/env bash
# Moves the Dockerfile to the latest R and RStudio Server releases that exist
# for both architectures, with the SHA-256 of each package. Dependabot handles
# the base images; it cannot read these ARGs.
#
#   scripts/update-versions.sh           rewrite the ARGs (downloads ~500 MB to hash)
#   scripts/update-versions.sh --check   report only; exits 1 when out of date
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

check_only=false
case "${1-}" in
--check) check_only=true ;;
"") ;;
*) printf 'usage: %s [--check]\n' "$0" >&2; exit 2 ;;
esac

arg() { sed -n "s/^ARG $1=//p" Dockerfile; }
# Every request, and every redirect it follows, over HTTPS only.
https() { curl --proto '=https' --proto-redir '=https' --tlsv1.2 "$@"; }
exists() { https -fsSIL -o /dev/null "$1"; }

r_url() { printf 'https://cdn.posit.co/r/ubuntu-2604/pkgs/r-%s_1_%s.deb' "$1" "$2"; }
rstudio_url() {
	case "$2" in
	amd64) printf 'https://download2.rstudio.org/server/jammy/amd64/rstudio-server-%s-amd64.deb' "$1" ;;
	arm64) printf 'https://s3.amazonaws.com/rstudio-ide-build/server/jammy/arm64/rstudio-server-%s-arm64.deb' "$1" ;;
	esac
}

# The newest R release Posit has built for this Ubuntu, on both architectures.
latest_r() {
	local version
	for version in $(https -fsSL https://cdn.posit.co/r/versions.json | grep -oE '"[0-9]+\.[0-9]+\.[0-9]+"' | tr -d '"'); do
		if exists "$(r_url "$version" amd64)" && exists "$(r_url "$version" arm64)"; then
			printf '%s\n' "$version"
			return
		fi
	done
	return 1
}

# The current stable RStudio Server, if its arm64 build is published too.
latest_rstudio() {
	local url version
	url="$(https -fsSI -o /dev/null -w '%{redirect_url}' \
		https://rstudio.org/download/latest/stable/server/jammy/rstudio-server-latest-amd64.deb)"
	version="$(printf '%s\n' "$url" | sed -n 's/.*rstudio-server-\(.*\)-amd64\.deb$/\1/p')"
	[[ -n "$version" ]] || return 1
	exists "$(rstudio_url "$version" arm64)" || { printf 'RStudio %s has no arm64 build yet\n' "$version" >&2; return 1; }
	printf '%s\n' "$version"
}

sha256_of() { https -fsSL "$1" | { sha256sum 2> /dev/null || shasum -a 256; } | cut -d' ' -f1; }

set_arg() {
	local tmp
	tmp="$(mktemp)"
	sed "s|^ARG $1=.*|ARG $1=$2|" Dockerfile > "$tmp"
	cat "$tmp" > Dockerfile
	rm -f "$tmp"
}

r_now="$(arg R_VERSION)" rstudio_now="$(arg RSTUDIO_VERSION)"
r_new="$(latest_r)" || { printf 'could not find an R release for both architectures\n' >&2; exit 1; }
rstudio_new="$(latest_rstudio)" || rstudio_new="$rstudio_now"

outdated=0
report() {
	if [[ "$2" = "$3" ]]; then
		printf '%-15s %s (latest)\n' "$1" "$2"
	else
		printf '%-15s %s -> %s\n' "$1" "$2" "$3"
		outdated=1
	fi
}
report R "$r_now" "$r_new"
report "RStudio Server" "$rstudio_now" "$rstudio_new"

if [[ "$check_only" = true ]]; then
	exit "$outdated"
fi

if [[ "$r_new" != "$r_now" ]]; then
	set_arg R_VERSION "$r_new"
	set_arg R_SHA256_AMD64 "$(sha256_of "$(r_url "$r_new" amd64)")"
	set_arg R_SHA256_ARM64 "$(sha256_of "$(r_url "$r_new" arm64)")"
fi
if [[ "$rstudio_new" != "$rstudio_now" ]]; then
	set_arg RSTUDIO_VERSION "$rstudio_new"
	set_arg RSTUDIO_SHA256_AMD64 "$(sha256_of "$(rstudio_url "$rstudio_new" amd64)")"
	set_arg RSTUDIO_SHA256_ARM64 "$(sha256_of "$(rstudio_url "$rstudio_new" arm64)")"
fi
[[ "$outdated" -eq 0 ]] || printf '\nDockerfile updated: rebuild and run the tests.\n'

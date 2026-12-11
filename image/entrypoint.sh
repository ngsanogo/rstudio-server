#!/usr/bin/env bash
# Starts RStudio Server for one person.
#
# Runs as root under tini at every container start, `docker restart` included,
# so every step is idempotent. It creates the session account from ACCOUNT,
# PUID and PGID, applies PASSWORD (or turns sign-in off), sets TZ and LOCALE,
# prepares the state volume, points RStudio at WORKSPACE, then runs rserver in
# the foreground until the container stops.
#
# Two places, kept apart:
#   - WORKSPACE, your folder, bind-mounted from the host at the same path. It
#     only ever receives the files you make; nothing here changes its ownership.
#   - /var/lib/state, a Docker volume: the account's home (dotfiles, RStudio's
#     state and preferences, caches, anything tools install for themselves) and
#     the R package library. The only place ever re-owned.
set -euo pipefail

state=/var/lib/state
home="$state/home"
r_etc="/opt/R/${R_VERSION:?}/lib/R/etc"
rserver=/usr/lib/rstudio-server/bin/rserver

log() { printf 'entrypoint: %s\n' "$*" >&2; }
fail() {
	log "$*"
	exit 1
}

username="${ACCOUNT:-rstudio}"
puid="${PUID:-1000}"
pgid="${PGID:-1000}"
workspace="${WORKSPACE:-}"
tz="${TZ:-Etc/UTC}"
lang="${LOCALE:-en_US.UTF-8}"
# Read once, then out of the environment: rserver, the R sessions and the
# terminal must never see it.
password="${PASSWORD-}"
unset PASSWORD

# --- Check the settings before touching anything --------------------------------

[[ $username =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] ||
	fail "ACCOUNT=$username: use lowercase letters, digits, - and _ (32 at most, not starting with a digit or -)"
[[ $puid =~ ^[0-9]+$ ]] && [[ "$puid" -gt 0 ]] ||
	fail "PUID=$puid: give a numeric user id other than 0 (on the host: id -u)"
[[ $pgid =~ ^[0-9]+$ ]] && [[ "$pgid" -gt 0 ]] ||
	fail "PGID=$pgid: give a numeric group id other than 0 (on the host: id -g)"
[[ -z "$workspace" ]] || [[ $workspace == /* ]] || fail "WORKSPACE=$workspace must be an absolute path"
case "$workspace" in "$state" | "$state"/*) fail "WORKSPACE cannot be inside $state" ;; esac
[[ $password != *$'\n'* ]] || fail "PASSWORD must fit on one line"
[[ $tz =~ ^[A-Za-z0-9_+/-]+$ ]] && [[ -f "/usr/share/zoneinfo/$tz" ]] ||
	fail "TZ=$tz is not a known time zone (for example Europe/Paris)"
[[ $lang =~ ^[A-Za-z0-9_.@-]+$ ]] || fail "LOCALE=$lang is not a locale name (for example fr_FR.UTF-8)"

# --- The session account -----------------------------------------------------------

account="$(getent passwd "$username" || true)"
if [[ -n "$account" ]]; then
	# Started before (docker restart keeps /etc/passwd): it must be the account
	# this script made, not one of the image's own (root, rstudio-server, ...).
	IFS=: read -r _ _ uid _ _ account_home _ <<< "$account"
	[[ "$uid" = "$puid" ]] && [[ "$account_home" = "$home" ]] ||
		fail "ACCOUNT=$username is an account the image already has; choose another name"
else
	owner="$(getent passwd "$puid" | cut -d: -f1 || true)"
	[[ -z "$owner" ]] || fail "PUID=$puid already belongs to the image's account $owner"
	# The host's group id may already exist here (macOS staff is 20, dialout in
	# Ubuntu): share it rather than renumber anything.
	if ! getent group "$pgid" > /dev/null; then
		! getent group "$username" > /dev/null ||
			fail "a group named $username already exists in the image with another id; choose another ACCOUNT"
		groupadd --gid "$pgid" "$username"
	fi
	# -M: the home lives in the volume and is prepared below.
	# UID_MIN=1: a host id below 1000 (macOS starts at 501) is not a mistake here.
	useradd -M -N -K UID_MIN=1 --uid "$puid" --gid "$pgid" --home-dir "$home" \
		--shell /bin/bash --groups rstudio-users "$username"
fi

# PASSWORD set: the sign-in page asks for it, and sudo accepts it.
# PASSWORD empty: no sign-in page, and no password that sudo could accept;
# root stays reachable from the host with `docker compose exec -u root`.
if [[ -n "$password" ]]; then
	printf '%s:%s\n' "$username" "$password" | chpasswd
	usermod -a -G sudo "$username"
	auth=password
else
	usermod -p '*' "$username"
	gpasswd -d "$username" sudo > /dev/null 2>&1 || true
	auth=none
fi
unset password

# --- Time zone and language ------------------------------------------------------------

ln -snf "/usr/share/zoneinfo/$tz" /etc/localtime
printf '%s\n' "$tz" > /etc/timezone

# en_US.UTF-8 is built into the image; any other locale is generated on first use.
if [[ -n "$(LC_ALL="$lang" locale 2>&1 > /dev/null)" ]]; then
	if ! locale-gen "$lang" > /dev/null 2>&1; then
		log "LOCALE=$lang is not a locale this system knows; using en_US.UTF-8"
		lang=en_US.UTF-8
	fi
fi
printf 'LANG=%s\n' "$lang" > /etc/default/locale

# --- The state volume and the workspace -------------------------------------------------

# A new volume arrives empty and owned by root; one used under another PUID
# holds that id's files. Either way, hand the whole volume (and nothing else)
# to the account. -h: change a link itself, never what it points to.
if [[ "$(stat -c %u:%g "$state")" != "$puid:$pgid" ]]; then
	chown -hR "$puid:$pgid" "$state"
fi
for dir in "$home" "$state/r-library" "$state/r-library/${R_VERSION%.*}"; do
	install -d -o "$puid" -g "$pgid" "$dir"
done

if [[ -n "$workspace" ]]; then
	if [[ ! -d "$workspace" ]]; then
		# Nothing mounted there: a folder that lives only as long as the container.
		log "WORKSPACE=$workspace is not mounted; creating it inside the container (lost when it is removed)"
		install -d -o "$puid" -g "$pgid" -m 0755 "$workspace"
	fi
	# ~/workspace leads to it from RStudio's Home. A real file of that name is yours.
	if [[ -L "$home/workspace" ]] || [[ ! -e "$home/workspace" ]]; then
		ln -snf "$workspace" "$home/workspace"
		chown -h "$puid:$pgid" "$home/workspace"
	fi
fi

# --- RStudio Server and R configuration --------------------------------------------------

{
	printf '# Written by the entrypoint at every start: edits here do not last.\n'
	printf 'www-port=8787\n'
	printf 'www-address=0.0.0.0\n'
	printf 'rsession-which-r=/usr/local/bin/R\n'
	# Only the session account may sign in, whatever its id (macOS starts at 501).
	printf 'auth-minimum-user-id=%s\n' "$puid"
	printf 'auth-required-user-group=rstudio-users\n'
	[[ "$auth" = password ]] || printf 'auth-none=1\n'
} > /etc/rstudio/rserver.conf

# New sessions, new projects and the terminal start in the workspace.
{
	printf '# Written by the entrypoint at every start: edits here do not last.\n'
	if [[ -n "$workspace" ]]; then
		printf 'session-default-working-dir=%s\n' "$workspace"
		printf 'session-default-new-project-dir=%s\n' "$workspace"
	fi
} > /etc/rstudio/rsession.conf

# R's site environment: where packages go, and the time zone.
{
	cat /usr/local/share/rstudio-server/Renviron.site
	printf '\n# Set by the entrypoint from the container environment.\nTZ=%s\n' "$tz"
} > "$r_etc/Renviron.site"

# --- Run ------------------------------------------------------------------------------------

log "starting RStudio Server as $username (uid $puid, gid $pgid), workspace ${workspace:-none}, sign-in: $auth"

# With auth-none, rserver opens the session as $USER. R sessions inherit LANG
# from rserver, and HOME from the account.
USER="$username" LANG="$lang" "$rserver" --server-daemonize=0 &
rserver_pid=$!

# docker stop: suspend the R sessions to the state volume first, so their
# objects come back after a restart or an image update, then stop rserver.
# shellcheck disable=SC2329 # called by the trap below
stop() {
	trap - TERM INT
	log "stopping: suspending R sessions"
	pkill -USR2 -x rsession 2> /dev/null || true
	for _ in $(seq 1 20); do
		pgrep -x rsession > /dev/null || break
		sleep 0.5
	done
	kill -TERM "$rserver_pid" 2> /dev/null || true
}
trap stop TERM INT

# wait returns early when a trapped signal arrives; wait again for the exit code.
status=0
wait "$rserver_pid" || status=$?
if kill -0 "$rserver_pid" 2> /dev/null; then
	wait "$rserver_pid" || status=$?
fi
exit "$status"

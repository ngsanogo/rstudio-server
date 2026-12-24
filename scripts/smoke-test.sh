#!/usr/bin/env bash
# Builds the image (BUILD=false: tests IMAGE as it is) and checks that it starts
# and behaves as the README says, in both modes: without a password (no sign-in,
# no sudo) and with one (sign-in, sudo). Each mode runs as its own compose
# project, with its own port, folder and volume: safe next to a live copy.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=scripts/test-lib.sh
. scripts/test-lib.sh

PASSWORD_UNDER_TEST="smoke:pass word-$$"

# --- Settings that cannot work are refused before anything starts --------------

# refuses MESSAGE DOCKER-RUN-ARGS...: the container stops on its own, saying so.
refuses() {
	local expected="$1" id out running
	shift
	id="$(docker run --detach "$@" "$IMAGE")"
	for _ in $(seq 1 30); do
		[[ "$(docker inspect -f '{{.State.Running}}' "$id")" = true ]] || break
		sleep 1
	done
	running="$(docker inspect -f '{{.State.Running}}' "$id")"
	out="$(docker logs "$id" 2>&1)"
	docker rm -f "$id" > /dev/null
	[[ "$running" = false ]] || { printf 'still running after 30s:\n%s\n' "$out"; return 1; }
	printf '%s\n' "$out" | grep -q -- "$expected" || { printf 'no "%s" in:\n%s\n' "$expected" "$out"; return 1; }
}
refuses_image_accounts() { refuses 'ACCOUNT=root is an account the image already has' -e ACCOUNT=root; }
refuses_root_ids() { refuses 'PUID=0' -e PUID=0; }
refuses_relative_workspace() { refuses 'must be an absolute path' -e WORKSPACE=projects; }
refuses_unknown_time_zone() { refuses 'not a known time zone' -e TZ=Mars/Olympus; }

# --- Without a password ------------------------------------------------------------

account_is_the_configured_one() {
	local seen
	# shellcheck disable=SC2016 # expanded in the container
	seen="$(as_account bash -c 'printf "%s %s %s %s %s" "$(id -un)" "$(id -u)" "$(id -g)" "$HOME" "$(readlink ~/workspace)"')"
	[[ "$seen" = "$ACCOUNT $(id -u) $(id -g) /var/lib/state/home $workspace" ]] || { printf 'got "%s"\n' "$seen"; return 1; }
	# The base image's ubuntu account (uid 1000) is gone.
	! as_root getent passwd ubuntu
}

# Files in your folder stay yours: the account writes them as PUID, and nothing
# re-owns what was already there.
workspace_files_stay_yours() {
	touch "$workspace/existing"
	as_account touch "$workspace/made-in-the-ide"
	[[ "$(owner_of "$workspace/made-in-the-ide")" = "$(id -u)" ]] && [[ "$(owner_of "$workspace/existing")" = "$(id -u)" ]]
}

packages_go_to_the_volume() {
	# shellcheck disable=SC2016 # expanded in the container
	as_account bash -c '
		for dir in /var/lib/state /var/lib/state/home /var/lib/state/r-library; do
			[[ "$(stat -c %u "$dir")" = "$(id -u)" ]] || { echo "$dir is not owned by the account"; exit 1; }
		done'
	r_session -e "p <- .libPaths()[1]; stopifnot(identical(p, '/var/lib/state/r-library/$r_minor'), file.access(p, 2) == 0)"
}

# However the container is started, nothing anonymous is left behind: the image
# declares no volume, and the stack's only one is the named state.
no_anonymous_volume() {
	local declared mounted
	declared="$(docker image inspect -f '{{len .Config.Volumes}}' "$IMAGE")"
	[[ "$declared" = 0 ]] || { printf 'the image declares %s VOLUME(s)\n' "$declared"; return 1; }
	mounted="$(docker inspect -f '{{range .Mounts}}{{if eq .Type "volume"}}{{.Name}} {{end}}{{end}}' "$(compose ps -q rstudio)")"
	[[ "$mounted" = "${project}_state " ]] || { printf 'volumes mounted: %s\n' "$mounted"; return 1; }
}

opens_without_sign_in() {
	local url
	url="$(landing_url "$test_root/$project.jar")"
	case "$url" in *auth-sign-in*) printf 'sent to sign-in: %s\n' "$url"; return 1 ;; esac
}

an_r_session_starts() {
	open_session "$test_root/$project.jar"
	as_root pgrep -u "$(id -u)" -x rsession > /dev/null
}

# RStudio's own state goes to the home in the volume: nothing appears in your folder.
session_state_stays_out_of_the_workspace() {
	as_root test -d /var/lib/state/home/.local/share/rstudio/sessions
	local stray
	stray="$(find "$workspace" -mindepth 1 -maxdepth 1 ! -name existing ! -name made-in-the-ide)"
	[[ -z "$stray" ]] || { printf 'written to the workspace: %s\n' "$stray"; return 1; }
}

# The session starts in the workspace, with its home in the volume and TZ set.
session_starts_in_the_workspace() {
	local pid cwd
	pid="$(as_root pgrep -u "$(id -u)" -x rsession | head -n 1)"
	cwd="$(as_account readlink "/proc/$pid/cwd")"
	[[ "$cwd" = "$workspace" ]] || { printf 'session working directory: %s\n' "$cwd"; return 1; }
	session_environ | grep -qx 'HOME=/var/lib/state/home' || { printf 'session HOME is not in the volume\n'; return 1; }
	r_session -e 'stopifnot(identical(Sys.timezone(), "Europe/Paris"), identical(format(as.POSIXct("2026-07-01 12:00", tz = "UTC"), tz = "", usetz = TRUE), "2026-07-01 14:00:00 CEST"))'
}

no_sudo_without_a_password() {
	! as_account sudo -n true 2> /dev/null && ! as_account id -nG | grep -qw sudo
}

suspends_on_stop_and_restarts() {
	compose stop
	docker run --rm -v "${project}_state:/s:ro" --entrypoint sh "$IMAGE" -c \
		'ls -d /s/home/.local/share/rstudio/sessions/active/*/suspended-session-data' > /dev/null ||
		{ printf 'no suspended session in the volume\n'; return 1; }
	compose up --detach --wait --wait-timeout 180
	rm -f "$test_root/$project.jar"
	open_session "$test_root/$project.jar"
	account_is_the_configured_one
}

# --- With a password ------------------------------------------------------------------

asks_for_sign_in() {
	local url
	url="$(landing_url "$test_root/$project.anon")"
	case "$url" in *auth-sign-in*) ;; *) printf 'not asked to sign in: %s\n' "$url"; return 1 ;; esac
}

refuses_a_wrong_password() {
	local url
	url="$(sign_in "$ACCOUNT" wrong "$test_root/$project.wrong")"
	case "$url" in *auth-sign-in*error*) ;; *) printf 'wrong password landed on %s\n' "$url"; return 1 ;; esac
}

signs_in_with_the_password() {
	local url
	url="$(sign_in "$ACCOUNT" "$PASSWORD_UNDER_TEST" "$test_root/$project.jar")"
	case "$url" in *auth-sign-in*) printf 'still on sign-in: %s\n' "$url"; return 1 ;; esac
	open_session "$test_root/$project.jar"
}

sudo_takes_the_password() {
	printf '%s\n' "$PASSWORD_UNDER_TEST" | as_account sudo -S -p '' id -u | grep -qx 0
}

# The password reaches chpasswd and nothing else: not the session, not a file
# the account can read.
password_stays_secret() {
	if session_environ | grep -qF "$PASSWORD_UNDER_TEST"; then
		printf 'in the session environment\n'
		return 1
	fi
	# shellcheck disable=SC2016 # expanded in the container
	if as_root sh -c 'grep -rlF "$1" /etc/rstudio /etc/environment /etc/default /opt/R/*/lib/R/etc' sh "$PASSWORD_UNDER_TEST"; then
		printf 'in the files above\n'
		return 1
	fi
}

locale_is_generated() {
	as_root locale -a | grep -qx 'fr_FR.utf8'
	session_environ | grep -qx 'LANG=fr_FR.UTF-8'
}

build_image
r_minor="$(docker run --rm --entrypoint printenv "$IMAGE" R_VERSION | cut -d. -f1,2)"

printf '\nsettings that cannot work\n'
check "refuses an image account as ACCOUNT" refuses_image_accounts
check "refuses PUID=0" refuses_root_ids
check "refuses a relative WORKSPACE" refuses_relative_workspace
check "refuses an unknown TZ" refuses_unknown_time_zone

printf '\nwithout a password\n'
new_project rstudio-smoke-open 18787 TZ=Europe/Paris
check "the session account is ACCOUNT/PUID/PGID, ~/workspace leads to WORKSPACE" account_is_the_configured_one
check "files in the workspace stay yours" workspace_files_stay_yours
check "packages go to the volume, writable by the account" packages_go_to_the_volume
check "no anonymous volume: the only one is the named state" no_anonymous_volume
check "the IDE opens without a sign-in page" opens_without_sign_in
check "an R session starts, as the account" an_r_session_starts
check "RStudio's state stays out of the workspace" session_state_stays_out_of_the_workspace
check "the session starts in the workspace, home in the volume, TZ set" session_starts_in_the_workspace
check "no sudo without a password" no_sudo_without_a_password
check "stop suspends the session; start brings the IDE back" suspends_on_stop_and_restarts

printf '\nwith a password\n'
new_project rstudio-smoke-password 18788 "PASSWORD='$PASSWORD_UNDER_TEST'" LOCALE=fr_FR.UTF-8
check "the IDE asks to sign in" asks_for_sign_in
check "a wrong password is refused" refuses_a_wrong_password
check "the password signs in and opens a session" signs_in_with_the_password
check "sudo accepts the password" sudo_takes_the_password
check "the password is not in the session or any file" password_stays_secret
check "LOCALE is generated and given to the session" locale_is_generated

finish

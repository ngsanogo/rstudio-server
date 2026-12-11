# shellcheck shell=bash
# Helpers shared by smoke-test.sh and capability-test.sh. Sourced, not run.
#
# Each test project is a compose project of its own (name, port, workspace,
# volume), so the tests are safe next to a workbench you are using.
#
#   IMAGE   tag to test (default rstudio-server:test)
#   BUILD   false: test IMAGE as it is, without building it first

IMAGE="${IMAGE:-rstudio-server:test}"
BUILD="${BUILD:-true}"
ACCOUNT="${TEST_ACCOUNT:-tester}"
BROWSER="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"

failures=0
test_root="$(mktemp -d)"
test_projects=()

cleanup() {
	local project
	for project in "${test_projects[@]}"; do
		docker compose -p "$project" down --volumes --remove-orphans > /dev/null 2>&1 || true
	done
	# The session ran as our uid, so whatever it wrote is ours to delete.
	rm -rf "$test_root"
}
trap cleanup EXIT

# check NAME COMMAND...: run one check, print ok/FAIL with its output on failure.
check() {
	local name="$1" output start=$SECONDS
	shift
	if output="$("$@" 2>&1)"; then
		printf '  ok    %-72s %4ss\n' "$name" "$((SECONDS - start))"
	else
		printf '  FAIL  %-72s %4ss\n%s\n' "$name" "$((SECONDS - start))" "$(printf '%s\n' "$output" | tail -n 40 | sed 's/^/          /')"
		failures=$((failures + 1))
	fi
}

finish() {
	[[ "$failures" -eq 0 ]] || { printf '\n%s check(s) failed\n' "$failures"; exit 1; }
	printf '\nall checks passed\n'
}

build_image() {
	if [[ "$BUILD" = false ]]; then
		docker image inspect "$IMAGE" > /dev/null
	else
		docker build --tag "$IMAGE" .
	fi
}

# new_project NAME PORT [KEY=VALUE...]: write the project's .env and workspace,
# start it, and wait until RStudio answers. Sets $project, $env_file, $workspace
# and $base_url for the helpers below.
new_project() {
	project="$1"
	local port="$2"
	shift 2
	workspace="$test_root/$project/workspace"
	env_file="$test_root/$project/env"
	base_url="http://127.0.0.1:$port"
	mkdir -p "$workspace"
	{
		printf "WORKSPACE='%s'\n" "$workspace"
		printf 'ACCOUNT=%s\nPUID=%s\nPGID=%s\n' "$ACCOUNT" "$(id -u)" "$(id -g)"
		printf 'PORT=%s\nIMAGE=%s\n' "$port" "$IMAGE"
		[[ $# -eq 0 ]] || printf '%s\n' "$@"
	} > "$env_file"
	test_projects+=("$project")
	compose up --detach --wait --wait-timeout 180
}

compose() { docker compose --env-file "$env_file" -p "$project" "$@"; }
as_root() { compose exec -T rstudio "$@"; }
as_account() { compose exec -T --user "$ACCOUNT" rstudio "$@"; }

# Rscript as the session account, in a login shell: the environment an RStudio
# session gets (library, caches, TZ, LANG), from the workspace.
r_session() { as_account bash -lc 'cd ~ && Rscript "$@"' Rscript "$@"; }

# session_environ: the environment of the account's running R session.
session_environ() {
	# shellcheck disable=SC2016 # expanded in the container
	as_account bash -c 'tr "\0" "\n" < "/proc/$(pgrep -u "$(id -u)" -x rsession | head -n 1)/environ"'
}

# open_session JAR: what a browser does on its first visit when sign-in is off
# (or after sign-in): load the IDE, then call client_init, which starts the R
# session. Succeeds once the session answers.
open_session() {
	local jar="$1" csrf reply attempt
	curl -fsS -L -c "$jar" -b "$jar" -A "$BROWSER" -o /dev/null "$base_url/"
	csrf="$(awk '$6 == "rs-csrf-token" { print $7 }' "$jar" | tail -n 1)"
	for attempt in $(seq 1 30); do
		reply="$(curl -sS -c "$jar" -b "$jar" -A "$BROWSER" \
			-H 'Content-Type: application/json' -H "X-RS-CSRF-Token: $csrf" \
			--data '{"method":"client_init","params":["'"$base_url"'/"],"clientId":"33e600bb-c1b1-46bf-b562-ab5cba070b0e","clientVersion":""}' \
			"$base_url/rpc/client_init" || true)"
		case "$reply" in *'"result"'*) return 0 ;; esac
		[[ "$attempt" -lt 30 ]] && sleep 2
	done
	printf 'client_init never answered; last reply: %s\n' "${reply:0:300}"
	return 1
}

# landing_url JAR: where an anonymous browser visit to / ends up.
landing_url() {
	curl -fsS -L -c "$1" -b "$1" -A "$BROWSER" -o /dev/null -w '%{url_effective}' "$base_url/"
}

# sign_in ACCOUNT PASSWORD JAR: submit the sign-in form the way the page's
# script does (the credentials RSA-encrypted with the server's key) and print
# where the browser lands.
sign_in() {
	local user="$1" pass="$2" jar="$3" dir csrf key payload
	dir="$(mktemp -d "$test_root/signin.XXXXXX")"
	csrf="$(curl -fsS -c "$jar" -b "$jar" -A "$BROWSER" "$base_url/auth-sign-in" |
		sed -n 's/.*name="rs-csrf-token" value="\([^"]*\)".*/\1/p' | head -n 1)"
	key="$(curl -fsS -c "$jar" -b "$jar" -A "$BROWSER" "$base_url/auth-public-key")"
	printf 'asn1=SEQUENCE:k\n[k]\nn=INTEGER:0x%s\ne=INTEGER:0x%s\n' "${key#*:}" "${key%%:*}" > "$dir/key.cnf"
	openssl asn1parse -genconf "$dir/key.cnf" -out "$dir/key.der" -noout
	openssl rsa -RSAPublicKey_in -inform DER -in "$dir/key.der" -pubout -out "$dir/key.pem" 2> /dev/null
	payload="$(printf '%s\n%s' "$user" "$pass" |
		openssl pkeyutl -encrypt -pubin -inkey "$dir/key.pem" -pkeyopt rsa_padding_mode:pkcs1 | base64 | tr -d '\n')"
	curl -sS -L -c "$jar" -b "$jar" -A "$BROWSER" -o /dev/null -w '%{url_effective}' \
		--data-urlencode persist=0 --data-urlencode "rs-csrf-token=$csrf" --data-urlencode appUri= \
		--data-urlencode clientPath=/auth-sign-in --data-urlencode "v=$payload" "$base_url/auth-do-sign-in"
}

# owner_of PATH: numeric owner, on Linux and macOS.
owner_of() { stat -c %u "$1" 2> /dev/null || stat -f %u "$1"; }

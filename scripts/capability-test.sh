#!/usr/bin/env bash
# What the image is for: installing and running anything R is used for. Starts
# the image as its own compose project (safe next to a live copy) and, as the
# session account:
#
#   1. installs tests/capability/packages.txt (pak, BiocManager: binaries);
#   2. loads every one of them, each in a fresh R process;
#   3. runs each tests/capability/workflows/*.R in a fresh folder of the
#      workspace: documents, apps, Python, compiled code, source builds,
#      spatial, databases, ...
#
#   BUILD=false IMAGE=tag   test an image already built (CI builds once)
#   ONLY="shiny reticulate" run only these workflows (after install and load)
#   SKIP_INSTALL=true       with ONLY, on a project left running by KEEP=true
#   KEEP=true               leave the project running afterwards, to poke at it
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=scripts/test-lib.sh
. scripts/test-lib.sh

if [[ "${KEEP:-false}" = true ]]; then
	trap - EXIT
	printf 'KEEP=true: the project stays up; remove it with\n  docker compose -p rstudio-capability down -v\n'
fi

workflows=()
if [[ -n "${ONLY:-}" ]]; then
	read -ra workflows <<< "$ONLY"
else
	for file in tests/capability/workflows/*.R; do
		workflows+=("$(basename "$file" .R)")
	done
fi

# in_capability SCRIPT [ARGS]: Rscript as the account, from its copy of the suite.
# shellcheck disable=SC2016 # expanded in the container
in_capability() { as_account bash -lc 'cd "$WORKSPACE/capability" && Rscript "$@"' Rscript "$@"; }
install_packages() { in_capability install.R; }
load_packages() { in_capability load.R; }

# run_workflow NAME: the workflow's script, in a folder of its own in the workspace.
run_workflow() {
	# shellcheck disable=SC2016 # expanded in the container
	as_account bash -lc '
		dir="$WORKSPACE/runs/$1"
		rm -rf "$dir" && mkdir -p "$dir" && cd "$dir"
		Rscript "$WORKSPACE/capability/workflows/$1.R"' run "$1"
}

build_image
if [[ "${SKIP_INSTALL:-false}" = true ]]; then
	project=rstudio-capability
	workspace="$(docker compose -p "$project" exec -T rstudio printenv WORKSPACE)"
	env_file="$(dirname "$workspace")/env"
	base_url=""
else
	new_project rstudio-capability 18789
fi

# The suite goes into the workspace, as files a person would have there.
rm -rf "$workspace/capability"
cp -R tests/capability "$workspace/capability"

if [[ "${SKIP_INSTALL:-false}" != true ]]; then
	printf '\npackages\n'
	check "install packages.txt (pak, BiocManager)" install_packages
	check "every package loads in a fresh session" load_packages
fi

printf '\nworkflows\n'
for name in "${workflows[@]}"; do
	check "$name" run_workflow "$name"
done

printf '\nstate volume: %s\n' "$(as_root du -sh /var/lib/state | cut -f1)"
finish

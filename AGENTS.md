# Notes for coding agents

R and RStudio Server in one Docker image, for one person (a home server, a
laptop used as a web IDE). General-purpose: no use case is announced, and any
R package must install and run. Not a package, not a multi-user product.

## Where the truth is

Code first, prose second. When they disagree, fix the prose.

- `Dockerfile`: the image (Ubuntu LTS, Posit's R and RStudio builds pinned by
  version and SHA-256, system libraries, uv).
- `image/entrypoint.sh`: what happens at every start (account, password or
  none, state volume, RStudio configuration).
- `compose.yaml` and `.env.example`: the settings people use.
- `scripts/`: `lint.sh` (static), `smoke-test.sh` (startup and both sign-in
  modes), `capability-test.sh` with `tests/capability/` (packages and
  workflows), `write-env.sh`, `update-versions.sh`.

## Rules that tests enforce

- The workspace is the user's folder: never re-own it, never `chown -R` outside
  `/var/lib/state` (`lint.sh` fails otherwise).
- `PASSWORD` reaches `chpasswd` only (`smoke-test.sh` greps for it).
- Every variable compose reads is documented in `.env.example`.
- Settings of the old layout (before 0.2) appear only in `CHANGELOG.md` and the
  migration in `write-env.sh`; `lint.sh` lists the names it rejects.

## Before you hand back

- `scripts/lint.sh`; `scripts/smoke-test.sh` when the image or compose changes;
  `scripts/capability-test.sh` (or `ONLY=<workflow>`) when system libraries,
  R, RStudio or the package set change.
- A user-visible change gets a line in `CHANGELOG.md` under Unreleased.
- Repository content in English. Conventional Commits, no `Co-authored-by:`
  trailers, no "Generated with" lines.

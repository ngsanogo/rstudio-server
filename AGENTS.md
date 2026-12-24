# Notes for coding agents

R and RStudio Server in one Docker image, for one person (a home server, a
laptop used as a web IDE). General-purpose: no use case is announced, and any
R package must install and run. Not a package, not a multi-user product.

- Code first, prose second. When they disagree, fix the prose.
- The workspace is the user's folder: never re-own it, never `chown -R` outside
  `/var/lib/state` (`lint.sh` fails otherwise).
- `PASSWORD` reaches `chpasswd` only (`smoke-test.sh` checks it).
- No anonymous volume: the image declares no `VOLUME`, and the stack's only
  volume is the named `state` (`smoke-test.sh` checks it).
- Before you hand back: `scripts/lint.sh`; `scripts/smoke-test.sh` when the
  image or compose changes; `scripts/capability-test.sh` (or `ONLY=<workflow>`)
  when system libraries, R, RStudio or the package set change.
- A user-visible change gets a line in `CHANGELOG.md` under Unreleased.
- Repository content in English. Conventional Commits, no `Co-authored-by:`
  trailers, no "Generated with" lines.

# Contributing

Issues and pull requests are welcome, in English or French.

Accepted contributions are published under the [MIT License](LICENSE). By
opening a pull request you agree that your contribution may be distributed
under that license. This project does not ask contributors to assign copyright.

## Getting started

```bash
mise install                # optional: actionlint, shellcheck, zizmor, hadolint, gitleaks
scripts/lint.sh             # Dockerfile, shell, workflows, secrets, compose guards
scripts/smoke-test.sh       # build, start, account, both sign-in modes (needs Docker)
scripts/capability-test.sh  # packages and workflows (needs Docker, ~15 min)
```

Without mise, `lint.sh` still runs hadolint and shellcheck via Docker images;
actionlint, zizmor and gitleaks are skipped locally and required in CI.

`smoke-test.sh` and `capability-test.sh` build the image unless you pass
`BUILD=false IMAGE=<tag>`; `ONLY="shiny quarto"` runs only those workflows.
To add a capability, add the package to `tests/capability/packages.txt` and,
for a whole workflow, a script in `tests/capability/workflows/` that stops
with an error when it does not work.

Quality and security on every pull request: CI (`lint`, then `image` on amd64
and arm64 with smoke and capability, summed up by `ci-ok`), CodeQL (GitHub
Actions), dependency-review, Trivy config scan. SonarCloud uses Automatic
Analysis (GitHub App) with [`.sonarcloud.properties`](.sonarcloud.properties).

## Conventions

- Keep changes small and focused. For a new feature, open an issue first:
  the image stays general-purpose and for one person.
- A change a user will notice gets a line in `CHANGELOG.md` under Unreleased.
- Do not commit `.env`, passwords, or host-specific paths.
- Commits follow [Conventional Commits](https://www.conventionalcommits.org)
  (`feat:`, `fix:`, `docs:`, `chore:`). Do not add `Co-authored-by:` trailers.

## From issue to pull request

1. Report vulnerabilities privately ([`SECURITY.md`](SECURITY.md)).
2. Branch from `main`: `fix/short-name` or `feat/short-name`.
3. Run `scripts/lint.sh`; run `scripts/smoke-test.sh` when the image or
   compose file changes, and `scripts/capability-test.sh` when system
   libraries, R, RStudio or the package set change.
4. Open a pull request against `main`.

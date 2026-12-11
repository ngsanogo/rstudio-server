# Contributing

Issues and pull requests are welcome, in English or French.

Accepted contributions are published under the [MIT License](LICENSE). By
opening a pull request you agree that your contribution may be distributed
under that license. This project does not ask contributors to assign copyright.

## Getting started

```bash
mise install           # optional: actionlint, shellcheck, zizmor, hadolint, gitleaks
scripts/lint.sh        # Dockerfile, shell, workflows, secrets, compose guards
scripts/smoke-test.sh  # build, start, ownership, sign-in page (needs Docker)
```

Without mise, `lint.sh` still runs hadolint and shellcheck via Docker images;
actionlint, zizmor and gitleaks are skipped locally and required in CI.

Quality and security on every pull request: CI (`lint`, `smoke`, `ci-ok`),
CodeQL (GitHub Actions), dependency-review, Trivy config scan. SonarCloud uses
Automatic Analysis (GitHub App) with [`.sonarcloud.properties`](.sonarcloud.properties).

## Conventions

- Keep changes small and focused.
- Do not commit `.env`, `host-shadow`, password hashes, or host-specific paths.
- Commits follow [Conventional Commits](https://www.conventionalcommits.org)
  (`feat:`, `fix:`, `docs:`, `chore:`). Do not add `Co-authored-by:` trailers.

## From issue to pull request

1. Report vulnerabilities privately ([`SECURITY.md`](SECURITY.md)).
2. Branch from `main`: `fix/short-name` or `feat/short-name`.
3. Run `scripts/lint.sh`; run `scripts/smoke-test.sh` when the image or compose
   file changes.
4. Open a pull request against `main`.

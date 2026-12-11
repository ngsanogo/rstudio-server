# Contributing

Issues and pull requests are welcome, in English or French.

Accepted contributions are published under the [MIT License](LICENSE). By
opening a pull request you agree that your contribution may be distributed
under that license. This project does not ask contributors to assign copyright.

## Getting started

```bash
scripts/lint.sh        # hadolint, shellcheck, compose config and safety guards
scripts/smoke-test.sh  # build, start, ownership, sign-in page (needs Docker)
```

## Conventions

- Keep changes small and focused.
- Do not commit `.env`, `.data/`, password hashes, or host-specific paths.
- Commits follow [Conventional Commits](https://www.conventionalcommits.org)
  (`feat:`, `fix:`, `docs:`, `chore:`). Do not add `Co-authored-by:` trailers.

## From issue to pull request

1. Report vulnerabilities privately ([`SECURITY.md`](SECURITY.md)).
2. Branch from `main`: `fix/short-name` or `feat/short-name`.
3. Run `scripts/lint.sh`; run `scripts/smoke-test.sh` when the image or compose
   file changes.
4. Open a pull request against `main`.

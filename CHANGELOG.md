# Changelog

## Unreleased

### Breaking

- Workbench state (R library, IDE state, preferences) uses Docker named volumes
  instead of a `.data/` bind mount on the repo disk. `DATA_DIR` is removed.
  An existing `.data/` tree is no longer mounted; start fresh or copy into the
  volumes by hand if you need the old library.
- A second workbench is `PORT=8788 docker compose -p other up -d` (no
  `DATA_DIR`).

### Changed

- The image applies Ubuntu's pending package updates when it is built, so it
  no longer carries system packages with known, already corrected
  vulnerabilities between two releases of the base image.
- `scripts/write-env.sh` creates `host-shadow` and sets `HOST_SHADOW` on hosts
  without `/etc/shadow` (macOS), so setup is the same two commands everywhere.
- Documentation rewritten for a shorter, neutral install path.

### Added

- CodeQL (`actions`, security-extended), SonarCloud properties, Trivy
  (config + image), dependency-review, gitleaks, actionlint and zizmor.
  `.trivyignore` documents why the image starts as root (s6 / user remap).
- `mise.toml` pins the lint tools; CI installs them via mise-action.
- `ci-ok` aggregates lint and smoke for a single required check.
- `CODEOWNERS` and a pull request template: a contributor's pull request gets
  a reviewer and the list of what to check before asking for one.

## 0.1.0

- Initial public release under the MIT License.

## What and why

<!-- What this changes and why. Link the issue if there is one: Fixes #123 -->

## Test plan

<!-- How you checked it: scripts/lint.sh, scripts/smoke-test.sh, scripts/capability-test.sh, … -->

-

## Checklist

- [ ] `scripts/lint.sh` passes
- [ ] `scripts/smoke-test.sh` passes (when the image or the compose file changed)
- [ ] `scripts/capability-test.sh` passes (when system libraries, R, RStudio or the package set changed)
- [ ] `CHANGELOG.md` updated if a user will notice
- [ ] README and `.env.example` still match the entrypoint and `compose.yaml`
- [ ] No `.env`, password or host-specific path in the diff
- [ ] A new or bumped image, package or action is pinned and under an OSI-approved licence

# Security policy

## Reporting a vulnerability

Please report (suspected) security vulnerabilities privately through
[GitHub security advisories](https://github.com/ngsanogo/rstudio-server/security/advisories/new).
Do not open a public issue.

- You will receive an answer within 7 working days.
- Include the version or image digest, what an attacker could do, and how to
  reproduce it — with passwords and host paths redacted.

## Supported versions

Security fixes go into the latest release on `main`. Until 1.0, no earlier
version receives a separate fix.

## Scope

In scope: flaws that let an untrusted person break confidentiality, integrity,
or availability of a workbench instance (for example escaping the container in
an unexpected way, or exposing the IDE beyond loopback through a default
configuration).

Out of scope: mounting a host home that already contains secrets (that is the
intended design), or publishing the port beyond loopback.

## Automated checks

Pull requests and `main` run CodeQL (GitHub Actions), dependency-review, Trivy
(config always; image on `main` and on a daily schedule), gitleaks, actionlint
and zizmor, plus the existing lint and smoke jobs. Findings from CodeQL and
Trivy appear in the repository Security tab when code scanning is enabled.

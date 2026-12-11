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

In scope: flaws that let an untrusted person break the confidentiality,
integrity or availability of an instance, for example: the IDE reachable
beyond loopback with the default settings; `PASSWORD` leaking into the
session, a file or the logs; the sign-in page accepting anyone when
`PASSWORD` is set; the container changing ownership of host files other than
the state volume; a published image that differs from what CI tested.

Out of scope, by design: no sign-in when `PASSWORD` is empty (whoever reaches
the port has the session, which is why it listens on loopback); what you
choose to mount as `WORKSPACE`; opening the port with `BIND_ADDRESS` without a
`PASSWORD`; vulnerabilities in R packages you install.

## Automated checks

Pull requests and `main` run CodeQL (GitHub Actions), dependency-review, Trivy
(config always; image on `main` and on a daily schedule), gitleaks, actionlint
and zizmor, plus lint, smoke and capability on amd64 and arm64. The published
image carries a provenance attestation:
`gh attestation verify oci://ghcr.io/ngsanogo/rstudio-server:latest --owner ngsanogo`. Findings from CodeQL and
Trivy appear in the repository Security tab when code scanning is enabled.

# rstudio-server

[![CI](https://github.com/ngsanogo/rstudio-server/actions/workflows/ci.yml/badge.svg)](https://github.com/ngsanogo/rstudio-server/actions/workflows/ci.yml)

RStudio Server in a container, running as your host account. Sign in with the
same name and password; the session opens in `HOME_DIR` at the same path as on
the host.

R, RStudio and TeX stay in the image. Packages, IDE state and preferences stay
in Docker volumes. The only host paths mounted for your work are `HOME_DIR` and
a read-only password file for sign-in.

## Use

```sh
scripts/write-env.sh
docker compose up -d --wait
```

Open <http://localhost:8787> and sign in as yourself. The server listens on
loopback only; on a remote host, use a reverse proxy or an SSH tunnel.

```sh
docker compose down     # stop
docker compose logs -f  # follow
docker compose build    # rebuild after editing the Dockerfile
```

`write-env.sh` writes `.env` (`HOST_USER`, `HOST_UID`, `HOST_GID`, `TZ`,
`HOME_DIR`). On hosts without `/etc/shadow` (macOS), it also creates
`host-shadow` and sets `HOST_SHADOW`. Re-run with `-f` to refresh the account
fields or to set a new sign-in password there.

## Layout

| On the host | In the session | Role |
| --- | --- | --- |
| `HOME_DIR` (default: `$HOME`) | the same path | your files |
| Docker volume `r-library` | `/var/lib/workbench/r-library` | packages from `install.packages()` |
| Docker volume `rstudio-state` | `/var/lib/workbench/rstudio-state` | open files, panes, history |
| Docker volume `rstudio-config` | `/var/lib/workbench/rstudio-config` | editor preferences |
| Docker volume `r-cache` | `/var/lib/workbench/cache` | renv / pak download cache |

Workbench state is kept out of your home on purpose. R does not search
`~/R/...`, so a native R library on the host cannot load ahead of the image's.

Volumes survive `docker compose down`. They are removed by `docker compose down
-v` or a Docker purge. The R library is scoped by minor version (`r-library/4.6`);
after an R upgrade the old tree remains until you delete that volume.

If you previously used a `.data/` directory on disk, it is no longer mounted.
Start fresh, or copy its contents into the new volumes by hand if you need them.

## Configuration

Machine-specific values live in `.env`. Run `scripts/write-env.sh` for the
required ones; the rest are optional.

| Variable | Default | What it is |
| --- | --- | --- |
| `HOST_USER` | *required* | account the session runs as and signs in with |
| `HOST_UID`, `HOST_GID` | *required* | ownership of files written under `HOME_DIR` |
| `HOME_DIR` | *required*, seeded to `$HOME` | host directory mounted as the session home |
| `HOST_SHADOW` | `/etc/shadow` | password hashes for sign-in (read-only) |
| `TZ` | `Etc/UTC` | session timezone |
| `PORT` | `8787` | loopback port |
| `IMAGE` | `rstudio-server` | local image tag |

`HOME_DIR` must be absolute. You can point it at a smaller tree than `$HOME`
(for example a projects folder). Local overrides belong in
`compose.override.yaml` (git-ignored).

A second workbench needs another project name and port:

```sh
PORT=8788 docker compose -p other up -d
```

R version, TinyTeX release and the LaTeX package set are fixed in the
`Dockerfile`: edit and rebuild to change them.

## Sign-in

At every start, the image renames its `rstudio` account to `HOST_USER`, sets
`HOST_UID` / `HOST_GID`, homes it at `HOME_DIR`, and applies the password hash
from `HOST_SHADOW`. Only that account may sign in.

If the hash is missing or the name/uid clashes with an image account (`root`,
`rstudio-server`), the container stops instead of serving an IDE nobody can
use. Check `docker compose logs` after `02_userconf: executing`.

## What is in the image

`rocker/tidyverse` (R, RStudio Server, tidyverse) plus TinyTeX and the LaTeX
packages a typical R Markdown PDF needs. The image is multi-arch (including
arm64).

The LaTeX tree is fixed at build time. To add a package, list it in the
`Dockerfile` and rebuild.

## Notes

- The session uses the host timezone (`TZ`).
- `sudo` in the session uses the same password as sign-in. `apt` installs do
  not survive `--force-recreate`; put lasting system packages in the Dockerfile.
- Default IDE prefs (no `.RData`, no history) are in the image; your prefs in
  the config volume override them key by key.
- Whatever is under `HOME_DIR` is visible in the session (including
  `~/.gitconfig` and SSH keys if that directory is your real home). Keep the
  port on loopback.
- Project dependencies belong in the project (`renv` or its own image), not in
  the workbench library alone.

## Checking it still works

```sh
mise install           # optional local pins for the lint tools
scripts/lint.sh        # Dockerfile, shell, workflows, secrets, compose guards
scripts/smoke-test.sh  # build, start, account, ownership, sign-in page
```

`lint.sh` does not touch your `.env`. `smoke-test.sh` uses its own compose
project, port, image tag, home and shadow, so it is safe next to a live
workbench. CI runs lint and smoke (`ci-ok` aggregates them), plus CodeQL,
dependency-review and Trivy. The runner is amd64, so run smoke locally for
arm64.

## Versions

The base image is pinned by digest and updated by Dependabot (Mondays, images
at least a week old). Minor and patch bumps of CI actions merge when green; the
base image and majors wait for you. Bump `TINYTEX_VERSION` in the `Dockerfile`
against [tinytex-releases](https://github.com/rstudio/tinytex-releases/releases).

## License

MIT — see [LICENSE](LICENSE). That license covers what is in this repository:
the `Dockerfile`, the Compose file and the scripts.

This project publishes no image. The one you build holds software that keeps
its own licenses, among them R (GPL-2 or GPL-3), the open-source edition of
RStudio Server (AGPL-3.0), what the Rocker Project's image adds, TinyTeX with
its TeX Live packages, and Ubuntu's packages. If you pass a built image on to
someone else, those licenses apply to what you hand over.

## Trademarks

RStudio and Posit are trademarks of Posit Software, PBC. This is an
independent project: it is not affiliated with, endorsed by, or sponsored by
Posit, the R Foundation, the Rocker Project, or Docker, Inc. Their names
appear only to say what the image contains. "Workbench" in this repository
means the environment you run here; it is not Posit Workbench, Posit's
commercial product, and contains none of it.

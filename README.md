# rstudio-server

[![CI](https://github.com/ngsanogo/rstudio-server/actions/workflows/ci.yml/badge.svg)](https://github.com/ngsanogo/rstudio-server/actions/workflows/ci.yml)

RStudio Server in a container, running as you. You sign in with your account on
the machine it runs on — the same name, the same password — and the session
opens in your home, at the same path as outside. Nothing is installed on the
host: R, RStudio and TeX live in the image, and the workbench's own state (R
library, IDE preferences) stays inside this clone under `.data/`, so a Docker
purge does not wipe it.

## Use

```sh
scripts/write-env.sh    # once: your user, ids, timezone and home
docker compose up -d --wait
```

Then open <http://localhost:8787> and sign in as yourself. On a server, reach it
through a reverse proxy or an SSH tunnel: it only listens on loopback.

```sh
docker compose down     # stop
docker compose logs -f  # follow
docker compose build    # rebuild after editing the Dockerfile
```

`.env` is not committed, because it describes your machine. `write-env.sh`
writes `HOST_USER`, `HOST_UID`, `HOST_GID`, `TZ` and `HOME_DIR` (your `$HOME`,
spelled out because compose does not expand a tilde). Compose has no default for
the first four and `HOME_DIR`: a missing one stops with a message naming the
script. The ids are not called `UID` / `GID` because the shell has a readonly
`UID`, and an exported one would silently override `.env`.

## How you are you

At every start, the image turns its `rstudio` account into yours: renamed to
`HOST_USER`, given `HOST_UID` / `HOST_GID`, homed at `HOME_DIR`, and given the
password hash `HOST_USER` has in the host's `/etc/shadow`, which compose mounts
read-only. Change your password on the host, restart, and the new one applies.
Only that account may sign in (rserver requires a group only it is in). A
`HOST_USER` or `HOST_UID` the image already uses (`root`, `rstudio-server`) is
refused rather than taken over.

If startup cannot do this — no usable hash, a clashing name or uid — the
container stops instead of starting an IDE nobody can sign in to, and
`restart: unless-stopped` keeps trying, visibly. `docker compose logs` gives the
reason after `02_userconf: executing`.

The home is mounted at its own path, so absolute paths and symlinks in it
resolve the same inside the session as outside.

**Never `chown -R` the home.** The Dockerfile replaces rocker's own user script
instead of configuring it, because that script runs `chown -R` over
`/home/rstudio` whenever your uid is not 1000 — through anything mounted
beneath it, which with a host home meant every file in it, at every start.
`scripts/lint.sh` fails on a recursive chown in the Dockerfile, and the smoke
test checks that files written in the home stay yours.

### On macOS

macOS keeps no `/etc/shadow`. Give the workbench a file of its own in the same
format and point `HOST_SHADOW` at it in `.env`:

```sh
scripts/write-env.sh
docker compose build
printf 'Password: '; stty -echo; IFS= read -r pw; stty echo; echo
hash="$(printf '%s' "$pw" | docker run --rm -i --entrypoint openssl rstudio-workbench passwd -6 -stdin)"
unset pw
(umask 077; printf '%s:%s:\n' "$(id -un)" "$hash" > .data/shadow)
echo "HOST_SHADOW=$PWD/.data/shadow" >> .env
docker compose up -d --wait
```

The image has to exist first (its `openssl` does the hashing; `rstudio-workbench`
is a local tag). Mounting a whole macOS home through Docker Desktop is slow;
`HOME_DIR` can be any directory, `~/Dev` for instance.

## Layout

| Path on the host | In the session | Role |
| --- | --- | --- |
| `HOME_DIR` (your `$HOME`) | the same path | your home, and the session's |
| `.data/r-library/` | `/var/lib/workbench/r-library` | packages from `install.packages()` |
| `.data/rstudio-state/` | `/var/lib/workbench/rstudio-state` | open files, panes, history |
| `.data/rstudio-config/` | `/var/lib/workbench/rstudio-config` | editor preferences |

The workbench's state is kept out of your home on purpose, under
`/var/lib/workbench`, where the image points RStudio (`RSTUDIO_DATA_HOME`,
`RSTUDIO_CONFIG_HOME`) and R (`R_LIBS`, `R_LIBS_USER`, `R_USER_CACHE_DIR`). R's
default `~/R/<platform>-library` is not on the search path, so packages a native
R on the host installed there never load ahead of the image's.

`.data/` (and any `.data*` you point `DATA_DIR` at) is git-ignored and survives
`docker compose down` and a Docker purge. The image creates and chowns the three
directories at startup — never recursively. The library is scoped by R version
(`r-library/4.6`): compiled packages break across minors, so an R upgrade starts
from an empty library and the old one sits there until you delete it.

The only Docker named volume is `r-cache` (renv / pak download cache), which is
disposable.

## Configuration

Everything that varies between machines lives in `.env`. All of it is optional
except what `write-env.sh` writes.

| Variable | Default | What it is |
| --- | --- | --- |
| `HOST_USER` | *required* | the account the session runs as, and signs in with |
| `HOST_UID`, `HOST_GID` | *required* | who files written from the IDE belong to on the host |
| `HOME_DIR` | *required*, seeded to `$HOME` | host directory that becomes the session's home |
| `HOST_SHADOW` | `/etc/shadow` | where `HOST_USER`'s password hash is read from |
| `DATA_DIR` | `.data` | where durable bind mounts live on disk |
| `TZ` | `Etc/UTC` | the session's timezone |
| `PORT` | `8787` | the loopback port the IDE is published on |
| `IMAGE` | `rstudio-workbench` | the tag the image is built into |

`HOME_DIR` must be absolute. `DATA_DIR` is resolved against `compose.yaml`; leave
it at the default so a Docker purge cannot take your library. Anything else local
goes in the git-ignored `compose.override.yaml`. Two workbenches at once need a
second project name, port and `DATA_DIR`:
`PORT=8788 DATA_DIR=.data-other docker compose -p other up -d`.

What is *in* the image (R version, TinyTeX release, LaTeX package set) is fixed
in the `Dockerfile`, not configurable: edit it and rebuild.

## What is in the image

`rocker/tidyverse` — R, RStudio Server and the tidyverse — plus TinyTeX and the
LaTeX packages an R Markdown document usually needs, so knitting to PDF works
out of the box. It is multi-arch, so it runs native on arm64; `rocker/verse`
would have brought TeX ready-made but is amd64 only.

The LaTeX tree is owned by root and the package set is fixed at build time.
That is not tidiness: making it writable so `tinytex` could install packages
during a render breaks the engine formats (`tlmgr` run as the session user
regenerates them in *user* mode against a *sys* tree) and nothing compiles
afterwards. A missing package fails the render with a clear message; add it to
the list in the `Dockerfile` and rebuild.

## Deliberate choices

- **Timezone.** The session runs on your host's timezone. R reads it from
  `Renviron.site`, which rocker rewrites from the container environment at
  startup, hence `TZ`.
- **sudo, with your password.** A package needing a system library is not a dead
  end. `apt` installs vanish on `--force-recreate`; add them to the `Dockerfile`
  if they matter. It asks for the password because root in the session reaches
  further than the container: the home is mounted without `nosuid` and the
  shadow file is readable.
- **IDE defaults** (no `.RData`, no history) live in
  `/etc/rstudio/rstudio-prefs.json`, so your own preferences still override them
  key by key.
- **Your home comes with what is in it**: `~/.gitconfig` and SSH keys are
  readable in the session. That is the point of running as you, and the reason
  not to publish the port beyond loopback.
- **Reproducible dependencies** are a project's job (`renv` or its own image),
  not what this workbench has accumulated.

## Checking it still works

```sh
scripts/lint.sh        # hadolint, shellcheck, compose config and its safety guards
scripts/smoke-test.sh  # build, start, check account, ownership, mounts, sign-in page
```

`lint.sh` runs in seconds and never touches your `.env`. `smoke-test.sh` builds
the image and starts it on its own compose project, port, image tag and
throwaway `DATA_DIR` / home / shadow, so it is safe next to a live workbench.
CI runs both; the runner is amd64, so the local run stays the last word on
anything arm64-specific.

## Versions

The base image is pinned by digest and kept current by Dependabot (Mondays,
nothing younger than a week). Minor and patch bumps of the CI actions merge
themselves once CI is green; the base image and any major wait for you.
`TINYTEX_VERSION` in the `Dockerfile` is bumped by hand against
[the release list](https://github.com/rstudio/tinytex-releases/releases).

## License

MIT — see [LICENSE](LICENSE).

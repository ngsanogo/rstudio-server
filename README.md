# rstudio-server

[![CI](https://github.com/ngsanogo/rstudio-server/actions/workflows/ci.yml/badge.svg)](https://github.com/ngsanogo/rstudio-server/actions/workflows/ci.yml)

R and RStudio Server in one Docker image. For one person. Open a folder, start the container, use the IDE in the browser. No password unless you set one.

The image is built from this clone. There is no package to pull.

## Start

```sh
git clone https://github.com/ngsanogo/rstudio-server.git && cd rstudio-server
scripts/write-env.sh ~/projects   # folder to work in; default: your home
docker compose up -d --wait
```

Open <http://localhost:8787>. The first start builds the image from the [`Dockerfile`](Dockerfile).

`write-env.sh` fills account name, ids and time zone. All options: [`.env.example`](.env.example).

```sh
docker compose stop                          # stop; sessions resume later
docker compose logs -f
git pull && docker compose up -d --wait      # update: rebuild from this clone
docker compose exec -u root rstudio bash     # root shell
```

## Layout

| Path | Role |
| --- | --- |
| `WORKSPACE` | Your folder, same path in the container. RStudio starts there. |
| volume `state` | Home, RStudio prefs, caches, R packages. Survives image rebuilds. |

A rebuild updates the image. Your packages stay. `docker compose down -v` wipes the volume.

After an R minor upgrade (4.6 → 4.7), reinstall packages.

The container sees no other host folder: set your git identity and SSH key once in the IDE (Tools → Global Options → Git/SVN); they stay in the volume.

## Settings

Edit `.env`. Details: [`.env.example`](.env.example). Then `docker compose up -d`.

| Variable | Default | Meaning |
| --- | --- | --- |
| `WORKSPACE` | *required* | Work folder (absolute path) |
| `ACCOUNT` | `rstudio` | Login name in the IDE |
| `PUID`, `PGID` | `1000` | File owner (Linux: `id -u` / `id -g`) |
| `PASSWORD` | empty | Empty = no sign-in. Set = sign-in + sudo |
| `BIND_ADDRESS` | `127.0.0.1` | Use `0.0.0.0` only with a password |
| `PORT` | `8787` | Host port |
| `TZ` | `Etc/UTC` | e.g. `Europe/Paris` |
| `LOCALE` | `en_US.UTF-8` | e.g. `fr_FR.UTF-8` |
| `IMAGE` | `rstudio-server:local` | Local tag Compose builds |
| `EXTRA_APT_PACKAGES` | empty | Extra apt packages baked into the image |

### Remote access

Default bind is localhost only.

- SSH tunnel: `ssh -L 8787:localhost:8787 server` → <http://localhost:8787>
- Or VPN / reverse proxy (websockets required): set `PASSWORD`, then `BIND_ADDRESS`
- LAN: `PASSWORD` + `BIND_ADDRESS=0.0.0.0`

No password + open port = anyone on that port has your session. Keep loopback then.

## Packages and tools

- **R**: `install.packages()`, `pak`, `renv`, etc. Binaries from [Posit Package Manager](https://p3m.dev).
- **Missing system lib**: `sudo apt install …` (needs `PASSWORD`, or root via compose). Persist with `EXTRA_APT_PACKAGES`.
- **Python**: `python3` + [uv](https://docs.astral.sh/uv/). With reticulate: `py_require("pandas")`.
- **Quarto / pandoc**: on `PATH`. LaTeX: `tinytex::install_tinytex()` once.
- **Java**: JDK ready for rJava.

### Extra apt packages

```sh
EXTRA_APT_PACKAGES="cargo ffmpeg"
```

Then `docker compose up -d --wait`. Versions live in the [`Dockerfile`](Dockerfile); `scripts/update-versions.sh` bumps them.

## Develop

```sh
mise install                 # the linters, pinned in mise.toml
scripts/lint.sh              # static checks
scripts/smoke-test.sh        # build, start, both sign-in modes
scripts/capability-test.sh   # packages and workflows, ~15 min; ONLY="shiny quarto" for a subset
```

CI runs lint, smoke and capability on amd64 and arm64: the [most-used packages](tests/capability/packages.txt) install and load, and [workflows](tests/capability/workflows) from Shiny to Quarto, reticulate, Stan or source builds run end to end. To cover something new, add a package to `packages.txt` or a script to `workflows/` that stops with an error when it does not work.

Issues and pull requests are welcome. Report a vulnerability privately, through a [security advisory](https://github.com/ngsanogo/rstudio-server/security/advisories/new).

## License

MIT for this repo ([LICENSE](LICENSE)). The image also ships R, RStudio Server (AGPL-3.0), Quarto, pandoc, uv and Ubuntu packages — each under its own license.

RStudio and Posit are trademarks of Posit Software, PBC. This project is independent and unaffiliated.

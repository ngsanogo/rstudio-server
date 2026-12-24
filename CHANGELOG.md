# Changelog

## Unreleased

A new image, built from a bare Ubuntu instead of `rocker/tidyverse`, and a
simpler setup. It is meant for one person and for any use of R: the image no
longer leans towards any kind of work, and CI proves on amd64 and arm64 that
the most-used packages install and that the main workflows run.

### Breaking

- **No published image.** Clone this repository and
  `docker compose up -d --wait`: Compose builds `rstudio-server:local` from
  the Dockerfile. CI no longer pushes to GHCR. Update with `git pull` and
  `docker compose up -d --wait`.
- **Settings renamed.** `HOME_DIR` becomes `WORKSPACE`, `HOST_USER` becomes
  `ACCOUNT`, `HOST_UID`/`HOST_GID` become `PUID`/`PGID`. `HOST_SHADOW`,
  `DISABLE_AUTH` and `DATA_DIR` are gone. Write a new `.env` with
  `scripts/write-env.sh`.
- **Sign-in comes from `PASSWORD`**, no longer from the host's `/etc/shadow`
  or a `host-shadow` file: empty (the default) means no sign-in page and no
  sudo; set, the sign-in page and sudo both ask for it. Delete `host-shadow`.
- **The workspace is no longer the session's home.** It is mounted at the same
  path and RStudio starts in it (`~/workspace` leads there), but the home is
  in the state volume, so dotfiles, RStudio's state and tools such as TinyTeX
  never land in your folder. Your host `~/.gitconfig` and `~/.ssh` are no
  longer seen: set them up once in the IDE, they persist.
- **One `state` volume** replaces `r-library`, `rstudio-state`,
  `rstudio-config` and `r-cache`. Reinstall your packages (binaries, so it is
  quick); remove the old volumes when you no longer need them:
  `docker volume rm rstudio-server_r-library rstudio-server_rstudio-state
  rstudio-server_rstudio-config rstudio-server_r-cache`.
- **No packages in the image.** The tidyverse and the rest of the rocker stack
  are no longer preinstalled: install what you use, into the volume, where it
  survives updates. The TeX tree and `/opt/venv` are gone too:
  `tinytex::install_tinytex()` and reticulate's `py_require()` replace them.

### Added

- `PASSWORD`, `BIND_ADDRESS` (loopback by default), `LOCALE` (any locale,
  generated on first start), `EXTRA_APT_PACKAGES` baked in at build time.
- R sessions are suspended on `docker compose stop` and resume on start.
- Python 3 with uv; Quarto and pandoc on the `PATH`; a JDK set up for rJava.
- The capability suite (`scripts/capability-test.sh`): 140 popular packages
  installed and loaded, and 23 workflows run end to end (documents, Shiny,
  plumber, reticulate, compiled code, Stan, package development, renv, spatial,
  databases, graphics, models, text, parallel, Java, builds from source...).
- CI on native amd64 and arm64 runners, including a Monday rebuild, and a
  weekly check that opens an issue when R or RStudio Server has a newer
  release (`scripts/update-versions.sh` applies it).
- Notes for coding agents (`AGENTS.md`).

### Changed

- RStudio Server 2026.12.1-304.
- R and RStudio Server come from Posit's builds, pinned by version and
  checksum; R packages come from Posit's package manager as binaries for the
  image's Ubuntu release.
- The README is shorter: start, layout, settings, then the rest. Details stay
  in `.env.example`.
- The README says what the MIT license covers (this repository, not the
  software inside the image) and carries a trademark notice.
- The image applies Ubuntu's pending package updates when it is built.
- Every pull request is linted (hadolint, shellcheck, actionlint, zizmor,
  gitleaks) before the image is built and tested; `ci-ok` is the one required
  check.

## 0.1.0

- Initial public release under the MIT License.

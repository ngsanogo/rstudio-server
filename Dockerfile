# syntax=docker/dockerfile:1

# uv, the Python package and project manager: reticulate uses it to provide
# Python packages (py_require), and it is on the PATH for the terminal. Taken
# from its own image so Dependabot bumps it like the base.
FROM ghcr.io/astral-sh/uv:0.13.14@sha256:c27ad011934a5ce853963fef628d402706dac38f6621bf9ccdae416e8fb225e8 AS uv

# Plain Ubuntu LTS, nothing else underneath. Not Debian: Posit Public Package
# Manager serves prebuilt R packages for Ubuntu on amd64 *and* arm64, while for
# Debian arm64 gets sources only, so every install would compile on Apple
# Silicon or a Raspberry Pi. RStudio Server ships for Ubuntu too. Multi-arch,
# pinned by digest, bumped by Dependabot.
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

# Every RUN below, heredocs included, runs in bash: dash has no pipefail.
# hadolint 2.15 reads a heredoc as POSIX sh unless SHELL is the instruction
# right before it, hence the SC3040 (pipefail) and SC3054 (arrays) ignores.
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG TARGETARCH
ARG DEBIAN_FRONTEND=noninteractive

# R and RStudio Server: exact versions of Posit's own builds, checked against a
# SHA-256 per architecture. scripts/update-versions.sh rewrites these lines
# (Dependabot does not read ARGs).
ARG R_VERSION=4.6.2
ARG R_SHA256_AMD64=a32545ed879b04c86474b9de0dc33202933cd51dc19a9520b0dbff7c478118d9
ARG R_SHA256_ARM64=0727e08caf0c5ba1a5af27e7a5ee08ae90364141b941e369886ebc77c2321935
ARG RSTUDIO_VERSION=2026.11.1-204
ARG RSTUDIO_SHA256_AMD64=9119d8a833dc3ffb12c27f66d9f42e35159fdf57da18c640608c82dfa3e8c1d2
ARG RSTUDIO_SHA256_ARM64=85db669c933a175459e5c6323dd78fb3c9c1fc24b91dbb64f2dab15082808ca1

ENV LANG=en_US.UTF-8 \
    R_VERSION=${R_VERSION} \
    RSTUDIO_VERSION=${RSTUDIO_VERSION}

# The system: what R packages need to build or load, so that installing a
# package does not stop at a missing library. Grouped by what asks for it.
#
# The upgrade comes first: the base image is rebuilt less often than Ubuntu
# publishes fixes, and the published image is rebuilt every week to take them.
#
# The base image's own `ubuntu` account holds uid 1000, the id most hosts give
# their first user: it goes, so the session account can take it.
# hadolint ignore=DL3008,SC3040,SC3054
RUN <<'EOF'
set -euxo pipefail
userdel --remove ubuntu
packages=(
  # the container itself
  ca-certificates curl locales tzdata tini sudo gnupg
  # terminal
  git openssh-client less nano procps file unzip zip xz-utils bzip2
  # compilers and build tools, for packages built from source
  build-essential gfortran cmake pkg-config autoconf automake libtool
  # network, web, crypto, git
  libcurl4-openssl-dev libssl-dev libxml2-dev libxslt1-dev libgit2-dev
  libssh-dev libssh2-1-dev libsodium-dev libsecret-1-dev
  # fonts, text shaping, images, graphics devices, 3D
  libfontconfig1-dev libfreetype-dev libharfbuzz-dev libfribidi-dev
  libpng-dev libjpeg-dev libtiff-dev libwebp-dev libcairo2-dev libxt-dev
  librsvg2-dev libglu1-mesa-dev libmagick++-dev
  # documents and OCR
  libpoppler-cpp-dev libtesseract-dev libleptonica-dev tesseract-ocr-eng
  qpdf ghostscript fonts-dejavu-core fonts-liberation2
  # geospatial
  libgdal-dev libgeos-dev libproj-dev libudunits2-dev
  # databases; gdal already brings the MySQL headers, which conflict with
  # MariaDB's, so MariaDB gets its runtime library only
  libpq-dev libmariadb3 unixodbc-dev libsqlite3-dev
  # numerics, scientific formats, messaging, parsing
  libgmp-dev libmpfr-dev libgsl-dev libfftw3-dev libglpk-dev
  libhdf5-dev libnetcdf-dev libzmq3-dev libicu-dev libarchive-dev
  libjq-dev libprotobuf-dev protobuf-compiler
  # Java, for rJava and the packages built on it
  default-jdk-headless
  # Python, for reticulate
  python3 python3-dev python3-venv
)
apt-get update
apt-get upgrade -y --no-install-recommends
apt-get install -y --no-install-recommends "${packages[@]}"
sed -i 's/^# *\(en_US.UTF-8\)/\1/' /etc/locale.gen
locale-gen
rm -rf /var/lib/apt/lists/*
EOF

# R, from Posit's prebuilt packages (installed under /opt/R/<version>), and
# RStudio Server. On arm64, RStudio's build comes from Posit's build bucket:
# its download page lists amd64 only.
# hadolint ignore=SC3040,SC3054
RUN <<'EOF'
set -euxo pipefail
case "$TARGETARCH" in
  amd64) r_sha="$R_SHA256_AMD64" rs_sha="$RSTUDIO_SHA256_AMD64" rs_host=https://download2.rstudio.org ;;
  arm64) r_sha="$R_SHA256_ARM64" rs_sha="$RSTUDIO_SHA256_ARM64" rs_host=https://s3.amazonaws.com/rstudio-ide-build ;;
  *) echo "unsupported architecture: $TARGETARCH" >&2; exit 1 ;;
esac
curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSLo /tmp/r.deb "https://cdn.posit.co/r/ubuntu-2604/pkgs/r-${R_VERSION}_1_${TARGETARCH}.deb"
curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSLo /tmp/rstudio.deb "$rs_host/server/jammy/$TARGETARCH/rstudio-server-${RSTUDIO_VERSION}-${TARGETARCH}.deb"
printf '%s  %s\n' "$r_sha" /tmp/r.deb "$rs_sha" /tmp/rstudio.deb | sha256sum --check --strict
apt-get update
apt-get install -y --no-install-recommends /tmp/r.deb /tmp/rstudio.deb
rm -rf /var/lib/apt/lists/* /tmp/*.deb
ln -s "/opt/R/$R_VERSION/bin/R" /usr/local/bin/R
ln -s "/opt/R/$R_VERSION/bin/Rscript" /usr/local/bin/Rscript
# RStudio bundles Quarto and pandoc: put them on everyone's PATH.
ln -s /usr/lib/rstudio-server/bin/quarto/bin/quarto /usr/local/bin/quarto
ln -s /usr/lib/rstudio-server/bin/quarto/bin/tools/*/pandoc /usr/local/bin/pandoc
R CMD javareconf > /dev/null
R --version | head -n 1
rstudio-server version
quarto --version
pandoc --version | head -n 1
EOF

COPY --from=uv /uv /uvx /usr/local/bin/

# Configuration. The entrypoint writes rserver.conf, rsession.conf and R's
# Renviron.site at every start; these are the parts that do not change.
#   - Rprofile.site: package repositories (prebuilt binaries for this release);
#   - Renviron.site: where installed packages go (the state volume);
#   - rstudio-prefs.json: IDE defaults (no .RData, no history, the terminal
#     opens in the working directory); your own preferences override them key
#     by key.
# The rstudio-users group is the only one allowed to sign in.
COPY --chmod=0644 image/Rprofile.site /opt/R/${R_VERSION}/lib/R/etc/Rprofile.site
COPY --chmod=0644 image/Renviron.site /usr/local/share/rstudio-server/Renviron.site
COPY --chmod=0644 image/rstudio-prefs.json /etc/rstudio/rstudio-prefs.json
COPY --chmod=0755 image/entrypoint.sh /usr/local/bin/rstudio-entrypoint
# hadolint ignore=SC3040,SC3054
RUN <<'EOF'
set -euxo pipefail
. /etc/os-release
sed -i "s/@CODENAME@/$VERSION_CODENAME/" "/opt/R/$R_VERSION/lib/R/etc/Rprofile.site"
groupadd --system rstudio-users
install -d /var/lib/state
EOF

# Your own additions, baked in at build time: EXTRA_APT_PACKAGES in .env, then
# `docker compose up -d --build`.
ARG EXTRA_APT_PACKAGES=""
# hadolint ignore=DL3008,SC3040,SC3054
RUN <<'EOF'
set -euxo pipefail
read -ra extra <<< "$EXTRA_APT_PACKAGES"
if [ "${#extra[@]}" -gt 0 ]; then
  apt-get update
  apt-get install -y --no-install-recommends "${extra[@]}"
  rm -rf /var/lib/apt/lists/*
fi
EOF

# Licenses: this repository (MIT), R (GPL-2 or GPL-3), RStudio Server's
# open-source edition (AGPL-3.0). Ubuntu's packages keep their own, listed in
# /usr/share/doc/*/copyright.
LABEL org.opencontainers.image.title="rstudio-server" \
      org.opencontainers.image.description="R and RStudio Server for one person: a home server, a laptop, a web IDE" \
      org.opencontainers.image.source="https://github.com/ngsanogo/rstudio-server" \
      org.opencontainers.image.licenses="MIT AND (GPL-2.0-only OR GPL-3.0-only) AND AGPL-3.0-only"

EXPOSE 8787
VOLUME ["/var/lib/state"]

# RStudio answers once it listens; with sign-in on, / redirects (302), which
# curl -f still counts as an answer.
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD ["curl", "-fsS", "-o", "/dev/null", "http://localhost:8787/"]

# The entrypoint runs as root to create the session account; RStudio then runs
# each R session as that account. tini reaps processes and forwards signals.
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/rstudio-entrypoint"]

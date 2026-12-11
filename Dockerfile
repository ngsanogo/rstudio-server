# syntax=docker/dockerfile:1

# rocker/tidyverse is multi-arch (native on Apple Silicon); rocker/verse ships TeX
# but is amd64 only. Pinned by digest, bumped by Dependabot rather than :latest.
FROM rocker/tidyverse:4.6.2@sha256:9241ac461c924334777dd3fb047c6e5e0fd1435a85acc171f1a32836861d0a69

# dash has no pipefail.
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# What TinyTeX needs to fetch and unpack itself (curl, xz-utils), tlmgr's
# signature check (gnupg), and XeTeX (fontconfig).
#
# The upgrade comes first: the base image is pinned by digest and is rebuilt
# less often than Ubuntu publishes corrections, so without it a build carries
# system packages (the C library, dbus, the kernel headers) with known and
# already corrected vulnerabilities.
# hadolint ignore=DL3008
RUN apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl fontconfig gnupg xz-utils \
 && rm -rf /var/lib/apt/lists/*

# TeX, so knitting to PDF works out of the box. First because it is the slow,
# rarely changing layer.
#
# The tree stays owned by root with a fixed package set. Do NOT make it writable
# so tinytex can install on demand: `tlmgr install` as the session user rebuilds
# the engine formats in user mode against a sys tree, deletes latex.fmt and
# friends, and fails to rebuild them -- nothing compiles afterwards. A missing
# package fails the render clearly instead; add it below and rebuild.
#
# fmtutil-sys is required: without it no formats exist and the first render dies
# with "-user mode but path setup is -sys type". The probe renders a real
# document because `xelatex --version` passes with no format file at all.
#
# `update --self --all` is required too: a TinyTeX bundle goes stale within weeks
# and tlmgr then refuses every install. TINYTEX_VERSION is bumped by hand
# (Dependabot does not read ARGs).
ENV TINYTEX_DIR=/opt/TinyTeX
ARG TINYTEX_VERSION=2026.10
RUN set -eux; \
    Rscript -e 'tinytex::install_tinytex(version = Sys.getenv("TINYTEX_VERSION"), dir = Sys.getenv("TINYTEX_DIR"), force = TRUE)'; \
    tlmgr="$(echo "$TINYTEX_DIR"/bin/*/tlmgr)"; \
    "$tlmgr" option sys_bin /usr/local/bin; \
    "$tlmgr" path add; \
    "$tlmgr" update --self --all; \
    "$tlmgr" install \
      academicons amsmath booktabs caption enumitem environ etoolbox fancyhdr \
      fancyvrb float fontawesome fontspec framed geometry hyperref ifmtarg \
      koma-script microtype multirow parskip pgf ragged2e setspace sourcesans \
      tcolorbox tikzfill trimspaces unicode-math upquote xcolor xifthen xurl; \
    "$(dirname "$tlmgr")"/fmtutil-sys --all > /dev/null; \
    printf '%s' '\documentclass{article}\usepackage{fontspec}\begin{document}ok\end{document}' > /tmp/probe.tex; \
    xelatex -interaction=batchmode -output-directory=/tmp /tmp/probe.tex > /dev/null; \
    test -f /tmp/probe.pdf; \
    rm -f /tmp/probe.*

# Workbench state lives under /var/lib/workbench, never in the home (the host's
# home is mounted at its own path). compose mounts named volumes there.
# S6_BEHAVIOUR_IF_STAGE2_FAILS=2 stops the container when a cont-init hook fails
# (restart: unless-stopped then retries visibly) instead of starting an IDE
# nobody can sign in to.
ENV RSTUDIO_DATA_HOME=/var/lib/workbench/rstudio-state \
    RSTUDIO_CONFIG_HOME=/var/lib/workbench/rstudio-config \
    R_USER_CACHE_DIR=/var/lib/workbench/cache \
    S6_BEHAVIOUR_IF_STAGE2_FAILS=2

# Package library, scoped by R minor version: compiled packages break across
# minors, and the library outlives the image. Set here, not in compose, because
# rocker's 01_set_env rewrites Renviron.site from the container environment at
# every start. R_LIBS_USER is pinned too so a native R's ~/R/... library in the
# host home cannot load ahead of the image's packages. The 03 hook reads this
# back rather than repeating the path.
# Single quotes deliberate: $major/$minor are R syntax.
# hadolint ignore=SC2016
RUN set -eux; \
    r_lib="/var/lib/workbench/r-library/$(Rscript -e 'cat(paste(R.version$major, sub("[.].*", "", R.version$minor), sep = "."))')"; \
    renviron=/usr/local/lib/R/etc/Renviron.site; \
    sed -i '/^R_LIBS=/d; /^R_LIBS_USER=/d' "$renviron"; \
    printf 'R_LIBS=%s\nR_LIBS_USER=%s\n' "$r_lib" "$r_lib" >> "$renviron"

# The session runs as the host user: same name, ids, home and password hash.
#
# This REPLACES rocker's 02_userconf rather than configuring it. Whenever the uid
# is not 1000 that script deletes and recreates the user and runs `chown -R` over
# /home/rstudio -- through everything mounted beneath it, i.e. every file in a
# host home. NEVER reintroduce a recursive chown of the home. (scripts/lint.sh
# fails on one.) The base image is overwritten by name so a bump that renames
# the hook breaks the build instead of running two scripts against one account.
#
# The image's rstudio account has the password "rstudio"; it is renamed to the
# host user at startup and locked here so no half-run startup leaves it open.
RUN test -f /etc/cont-init.d/02_userconf && usermod -L rstudio
COPY --chmod=755 <<'HOOK' /etc/cont-init.d/02_userconf
#!/usr/bin/with-contenv bash
# Idempotent: `docker restart` runs it again on an already-converted container.
set -eu

user="${HOST_USER:?}"
uid="${HOST_UID:?}"
gid="${HOST_GID:?}"
home="${HOME_DIR:?}"
shadow=/run/host/shadow

fail() {
	printf '02_userconf: %s\n' "$*" >&2
	exit 1
}

# rstudio becomes the host user. Any *other* pre-existing account of that name
# (root, rstudio-server) is the image's own: taking it over would give it a home,
# a password and sudo.
if ! getent passwd "$user" > /dev/null; then
	usermod -l "$user" rstudio
elif [ "$user" != rstudio ] && [ "$(getent passwd "$user" | cut -d: -f3,6)" != "$uid:$home" ]; then
	fail "HOST_USER=$user is an account this image already has; the workbench cannot run as it"
fi
owner="$(getent passwd "$uid" | cut -d: -f1)"
if [ -n "$owner" ] && [ "$owner" != "$user" ]; then
	fail "HOST_UID=$uid already belongs to $owner in this image"
fi
# -o: the host gid may collide (macOS staff is 20, Ubuntu dialout); sharing a gid is harmless.
groupmod -o -g "$gid" "$(id -gn "$user")"

# usermod re-owns the old uid's files under the home when the uid changes; point
# it at a nonexistent home for that step so it has nothing to walk.
usermod -u "$uid" -d /nonexistent "$user" > /dev/null
usermod -d "$home" -s /bin/bash "$user"

# The host's hash, read at every start. No usable one (absent, locked, unset)
# stops the container instead of starting an IDE nobody can sign in to.
hash="$(awk -F: -v u="$user" '$1 == u { print $2 }' "$shadow")"
case "$hash" in
'' | '!'* | '*'*)
	fail "no usable password for $user in $shadow"
	;;
esac
usermod -p "$hash" "$user"

# sudo with a password, never passwordless: the home is mounted without nosuid,
# so root in the session can leave a setuid binary the host will honour.
# staff owns R's site library.
usermod -a -G sudo,staff "$user"

# Only this account may sign in: rocker's install scripts recreate rstudio with
# the password "rstudio" when they find none. rserver also refuses uids < 1000
# unless told otherwise (a macOS account is 501).
getent group workbench > /dev/null || groupadd --system workbench
usermod -a -G workbench "$user"
sed -i '/^auth-minimum-user-id=/d; /^auth-required-user-group=/d' /etc/rstudio/rserver.conf
printf 'auth-minimum-user-id=%s\nauth-required-user-group=workbench\n' "$uid" >> /etc/rstudio/rserver.conf

# Zone for processes that do not inherit TZ.
ln -snf "/usr/share/zoneinfo/${TZ:-Etc/UTC}" /etc/localtime
printf '%s\n' "${TZ:-Etc/UTC}" > /etc/timezone
HOOK

# Bind mounts arrive empty and root-owned (unlike named volumes, which are seeded
# from the image): create the durable directories and hand them to the session
# user. Non-recursive on purpose; idempotent; runs after 02_userconf.
COPY --chmod=755 <<'HOOK' /etc/cont-init.d/03_durable_state
#!/usr/bin/with-contenv bash
set -eu

renviron=/usr/local/lib/R/etc/Renviron.site
# The versioned library path is defined once, above, as R_LIBS in Renviron.site.
# 01_set_env may have appended an outside R_LIBS; the last one wins, and the first
# entry of that search path is the one R installs into.
r_libs="$(sed -n 's/^R_LIBS=//p' "$renviron" | tail -n 1)"
r_libs="${r_libs%%:*}"
if [ -z "$r_libs" ]; then
	printf '03_durable_state: no R_LIBS line in %s\n' "$renviron" >&2
	exit 1
fi

for dir in \
	/var/lib/workbench/r-library \
	"$r_libs" \
	/var/lib/workbench/rstudio-state \
	/var/lib/workbench/rstudio-config \
	/var/lib/workbench/cache; do
	mkdir -p "$dir"
	chown "${HOST_UID:?}:${HOST_GID:?}" "$dir"
done
HOOK

# rocker's IDE defaults (no .RData, no history) sit in the rstudio user's prefs,
# which the session no longer reads (config home is a bind mount). At the system
# location they still apply and the user's own prefs override them per key.
RUN set -eux; \
    mv /home/rstudio/.config/rstudio/rstudio-prefs.json /etc/rstudio/rstudio-prefs.json; \
    chown root:root /etc/rstudio/rstudio-prefs.json; \
    chmod 0644 /etc/rstudio/rstudio-prefs.json

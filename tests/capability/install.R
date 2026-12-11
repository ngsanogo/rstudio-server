# Installs every package in packages.txt the way a person would: pak for CRAN,
# BiocManager for Bioconductor, both from the repositories the image
# configures (prebuilt binaries). Runs as the session account, into its library
# in the state volume.
source("packages.R")
pkgs <- read_packages()

lib <- .libPaths()[1]
stopifnot(startsWith(lib, "/var/lib/state/r-library/"))

started <- Sys.time()
install.packages("pak")
pak::pkg_install(pkgs$cran, lib = lib, upgrade = FALSE, ask = FALSE)
if (length(pkgs$bioc)) {
  BiocManager::install(pkgs$bioc, lib = lib, update = FALSE, ask = FALSE)
}
missing <- setdiff(pkgs$all, rownames(installed.packages()))
if (length(missing)) stop("not installed: ", paste(missing, collapse = ", "), call. = FALSE)

minutes <- round(as.numeric(difftime(Sys.time(), started, units = "mins")), 1)
cat(sprintf("%d packages asked, %d in the library, in %s min\n",
            length(pkgs$all), nrow(installed.packages(lib)), minutes))

# Packages built from source, as happens for anything not available prebuilt
# (a GitHub package, a release newer than the binaries): one package per family
# of system libraries in the image, compiled into a throwaway library, then
# loaded from it. Their dependencies come from the account's library.
pkgs <- c(
  "xml2", "curl", "openssl", "sodium", "gert", "ssh",              # libxml2, curl, ssl, sodium, git2, ssh
  "units", "sf",                                                   # udunits2, gdal, geos, proj
  "ragg", "textshaping", "systemfonts", "Cairo", "rsvg", "magick", # graphics and fonts
  "pdftools", "tesseract",                                         # poppler, tesseract
  "RPostgres", "RMariaDB", "odbc",                                 # libpq, mysqlclient, unixODBC
  "gmp", "Rmpfr", "gsl", "ncdf4", "hdf5r", "jqr", "protolite",     # gmp, mpfr, gsl, netcdf, hdf5, jq, protobuf
  "archive", "rgl", "rJava", "quadprog"                            # libarchive, GL, JDK, Fortran
)
lib <- file.path(getwd(), "lib")
dir.create(lib)
src <- c(CRAN = "https://p3m.dev/cran/latest")  # sources, not the Linux binaries
started <- Sys.time()
install.packages(pkgs, lib = lib, repos = src, type = "source", quiet = TRUE,
                 Ncpus = max(2L, parallel::detectCores()), dependencies = c("Depends", "Imports", "LinkingTo"))
built <- intersect(pkgs, list.files(lib))
missing <- setdiff(pkgs, built)
if (length(missing)) stop("did not build from source: ", paste(missing, collapse = ", "))
for (p in pkgs) {
  status <- system2(file.path(R.home("bin"), "Rscript"),
                    c("-e", shQuote(sprintf("library(%s, lib.loc = '%s')", p, lib))), stdout = FALSE, stderr = FALSE)
  if (status != 0) stop(p, " built from source but does not load")
}
cat(length(pkgs), "packages compiled from source and loaded in",
    round(as.numeric(difftime(Sys.time(), started, units = "mins")), 1), "min\n")

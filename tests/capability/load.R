# Loads every package in packages.txt, each in a fresh R process (several at a
# time): a package that installs but cannot load (a missing shared library, an
# ABI mismatch) fails here.
source("packages.R")
pkgs <- read_packages()$all

load_one <- function(p) {
  out <- suppressWarnings(system2(
    file.path(R.home("bin"), "Rscript"),
    c("-e", shQuote(sprintf("suppressPackageStartupMessages(library(%s))", p))),
    stdout = TRUE, stderr = TRUE
  ))
  status <- attr(out, "status")
  if (is.null(status) || status == 0) NULL else paste(c(p, out), collapse = "\n  ")
}
failed <- Filter(Negate(is.null), parallel::mclapply(pkgs, load_one, mc.cores = getOption("Ncpus", 2L)))
if (length(failed)) {
  cat(unlist(failed), sep = "\n")
  stop(length(failed), " of ", length(pkgs), " packages failed to load", call. = FALSE)
}
cat(length(pkgs), "packages load\n")

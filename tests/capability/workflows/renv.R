# A project with its own library: renv records it, rebuilds it from the
# lockfile, and keeps its package cache in the state volume.
renv::init(bare = TRUE, restart = FALSE)
renv::install("cli", prompt = FALSE)
writeLines("library(cli)", "analysis.R")
renv::snapshot(prompt = FALSE)
stopifnot("cli" %in% names(renv::lockfile_read()$Packages))
unlink(renv::paths$library(), recursive = TRUE)
renv::restore(prompt = FALSE)
stopifnot(requireNamespace("cli", lib.loc = renv::paths$library(), quietly = TRUE))
stopifnot(startsWith(renv::paths$cache(), "/var/lib/state/"))
cat("renv restored the project from its lockfile; cache in", renv::paths$cache(), "\n")

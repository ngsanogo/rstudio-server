# Parallel work and pipelines: forked and multisession workers, mirai daemons,
# a targets pipeline run in a separate process.
stopifnot(identical(unlist(parallel::mclapply(1:4, function(i) i^2, mc.cores = 2)), c(1, 4, 9, 16)))
future::plan(future::multisession, workers = 2)
stopifnot(identical(unlist(furrr::future_map(1:4, ~ .x * 2)), c(2, 4, 6, 8)))
future::plan(future::sequential)
mirai::daemons(2)
stopifnot(mirai::mirai(21 * 2)[] == 42)
mirai::daemons(0)

writeLines(c(
  "library(targets)",
  "list(tar_target(data, mtcars), tar_target(model, lm(mpg ~ wt, data)))"
), "_targets.R")
targets::tar_make(reporter = "silent")
stopifnot(inherits(targets::tar_read(model), "lm"))
cat("mclapply, future, mirai and targets ran\n")

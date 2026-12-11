# The plain base R way: install.packages() of something not installed yet
# lands in the account's library, from the prebuilt binaries.
pkg <- "cowsay"
if (pkg %in% rownames(installed.packages())) remove.packages(pkg)
started <- Sys.time()
install.packages(pkg)
seconds <- as.numeric(difftime(Sys.time(), started, units = "secs"))
stopifnot(requireNamespace(pkg, quietly = TRUE))
stopifnot(startsWith(find.package(pkg), .libPaths()[1]), startsWith(.libPaths()[1], "/var/lib/state/r-library/"))
cat(pkg, "installed into", .libPaths()[1], "in", round(seconds, 1), "s\n")

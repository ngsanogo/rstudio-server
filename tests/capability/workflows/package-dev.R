# Writing a package: usethis creates it, roxygen2 documents it, testthat tests
# it, R CMD check passes, pkgdown builds its site, gert commits it.
pkg <- file.path(getwd(), "probe")
usethis::create_package(pkg, open = FALSE, rstudio = TRUE,
                        fields = list(`Authors@R` = 'person("A", "B", email = "a@b.c", role = c("aut", "cre"))'))
usethis::local_project(pkg, quiet = TRUE)
usethis::use_mit_license("A B")
writeLines(c(
  "#' Double a number",
  "#' @param x A number.",
  "#' @return `x` times two.",
  "#' @export",
  "#' @examples",
  "#' double_it(2)",
  "double_it <- function(x) 2 * x"
), "R/double_it.R")
usethis::use_testthat()
writeLines('test_that("it doubles", expect_equal(double_it(2), 4))', "tests/testthat/test-double_it.R")
devtools::document(quiet = TRUE)
results <- as.data.frame(devtools::test(reporter = "silent"))
stopifnot(sum(results$failed) == 0, sum(results$nb) > 0)
check <- rcmdcheck::rcmdcheck(args = c("--no-manual"), error_on = "never", quiet = TRUE)
if (length(check$errors) || length(check$warnings)) {
  stop("R CMD check:\n", paste(c(check$errors, check$warnings), collapse = "\n"))
}
pkgdown::build_site(preview = FALSE, quiet = TRUE)
stopifnot(file.exists("docs/index.html"))
gert::git_init(".")
gert::git_config_set("user.name", "A B")
gert::git_config_set("user.email", "a@b.c")
gert::git_add(".")
gert::git_commit("Initial package")
stopifnot(nrow(gert::git_log()) == 1)
cat("package created, documented, tested, checked (", length(check$notes), "note(s)), site built, committed\n")

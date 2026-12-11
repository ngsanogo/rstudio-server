# Python from R: reticulate provisions numpy and pandas itself (py_require,
# through uv, as the account), then data goes both ways.
library(reticulate)
py_require(c("numpy", "pandas"))
np <- import("numpy")
stopifnot(sum(np$arange(5L)) == 10)
pd <- import("pandas", convert = FALSE)
df <- r_to_py(head(mtcars))
stopifnot(identical(py_to_r(df$shape), list(6L, 11L)))
back <- py_to_r(df)
stopifnot(all.equal(back$mpg, head(mtcars)$mpg))
py_run_string("squares = [i * i for i in range(4)]")
stopifnot(identical(as.integer(unlist(py$squares)), c(0L, 1L, 4L, 9L)))
cat("Python", format(py_config()$version), "with numpy", format(np$`__version__`), "\n")

# The toolchain from inside R: C++ through Rcpp, C and Fortran through R CMD SHLIB.
Rcpp::cppFunction("int twice(int x) { return 2 * x; }")
stopifnot(twice(21L) == 42L)

writeLines("void triple(int *x) { *x *= 3; }", "triple.c")
writeLines(c("      subroutine quad(x)", "      double precision x", "      x = 4 * x", "      end"), "quad.f")
for (src in c("triple.c", "quad.f")) {
  status <- system2(file.path(R.home("bin"), "R"), c("CMD", "SHLIB", src), stdout = FALSE)
  stopifnot(status == 0)
}
dyn.load(paste0("triple", .Platform$dynlib.ext))
dyn.load(paste0("quad", .Platform$dynlib.ext))
stopifnot(.C("triple", x = 5L)$x == 15L, .Fortran("quad", x = 2.5)$x == 10)
cat("C++, C and Fortran compiled and called\n")

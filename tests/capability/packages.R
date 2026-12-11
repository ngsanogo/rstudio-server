# Reads packages.txt: one package per line, "#" comments, "bioc::" for
# Bioconductor. Sourced by install.R and load.R.
read_packages <- function(file = "packages.txt") {
  lines <- trimws(sub("#.*", "", readLines(file)))
  lines <- lines[nzchar(lines)]
  bioc <- startsWith(lines, "bioc::")
  list(cran = lines[!bioc], bioc = sub("^bioc::", "", lines[bioc]), all = sub("^bioc::", "", lines))
}

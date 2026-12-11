# PDF through LaTeX: TinyTeX installed by the account itself (no root, into the
# state volume), then an R Markdown PDF. tinytex installs the LaTeX packages a
# document needs on first use, so any LaTeX package is one render away.
if (!tinytex::is_tinytex()) tinytex::install_tinytex(force = TRUE)
root <- tinytex::tinytex_root()
stopifnot(startsWith(root, "/var/lib/state/"))
writeLines(c(
  "---",
  "title: Probe",
  "output: pdf_document",
  "header-includes:",
  "  - \\usepackage{fontawesome5}",
  "---",
  "",
  "Some text and $e^{i\\pi} + 1 = 0$. \\faRProject",
  "",
  "```{r}",
  "plot(pressure)",
  "```"
), "probe.Rmd")
rmarkdown::render("probe.Rmd", quiet = TRUE)
stopifnot(file.size("probe.pdf") > 0)
cat("probe.pdf rendered with TinyTeX in", root, "\n")

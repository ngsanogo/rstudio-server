# Quarto (bundled with RStudio) renders an R document to HTML, and to PDF
# through Typst, which needs no LaTeX.
writeLines(c(
  "---",
  "title: Probe",
  "format:",
  "  html: default",
  "  typst: default",
  "---",
  "",
  "```{r}",
  "summary(cars)",
  "```"
), "probe.qmd")
quarto::quarto_render("probe.qmd", output_format = "all", quiet = TRUE)
stopifnot(file.size("probe.html") > 0, file.size("probe.pdf") > 0)
cat("probe.html and probe.pdf rendered by quarto", as.character(quarto::quarto_version()), "\n")

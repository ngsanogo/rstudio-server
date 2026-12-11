# R Markdown to HTML, with a chunk that draws a plot: knitr, rmarkdown, pandoc
# (bundled with RStudio) and a graphics device.
writeLines(c(
  "---",
  "title: Probe",
  "output: html_document",
  "---",
  "",
  "```{r plot}",
  "library(ggplot2)",
  "ggplot(mtcars, aes(wt, mpg)) + geom_point()",
  "```"
), "probe.Rmd")
rmarkdown::render("probe.Rmd", quiet = TRUE)
html <- readLines("probe.html", warn = FALSE)
stopifnot(any(grepl("<img[^>]*src=\"data:image/png;base64,", html)))
cat("probe.html:", file.size("probe.html"), "bytes, plot embedded\n")

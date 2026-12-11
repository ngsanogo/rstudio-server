# A two-chapter bookdown book to HTML (gitbook).
writeLines(c("---", "title: Probe book", "site: bookdown::bookdown_site", "---", "", "# Preface {-}", "", "Hello."), "index.Rmd")
writeLines(c("# Chapter", "", "```{r}", "head(iris)", "```"), "01-chapter.Rmd")
bookdown::render_book("index.Rmd", "bookdown::gitbook", quiet = TRUE)
stopifnot(file.exists("_book/index.html"), length(list.files("_book", "\\.html$")) >= 2)
cat("book built:", length(list.files("_book", "\\.html$")), "pages\n")

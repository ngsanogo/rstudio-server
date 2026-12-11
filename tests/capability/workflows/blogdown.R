# A blogdown site: Hugo installed by the account, a site from the default
# theme, and an R Markdown post built to HTML.
blogdown::install_hugo()
blogdown::new_site(dir = "site", serve = FALSE, sample = TRUE)
setwd("site")
blogdown::new_post("Probe", ext = ".Rmd", open = FALSE, slug = "probe")
blogdown::build_site(build_rmd = TRUE)
pages <- list.files("public", "index\\.html$", recursive = TRUE)
stopifnot(file.exists("public/index.html"), any(grepl("probe", pages)))
cat("site built with Hugo", as.character(blogdown::hugo_version()), "-", length(pages), "pages\n")

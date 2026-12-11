# A plumber API runs and answers JSON over HTTP.
writeLines(c(
  "#* @get /mean",
  "function(n = 10) list(mean = mean(seq_len(as.integer(n))))"
), "api.R")
port <- httpuv::randomPort()
api <- callr::r_bg(function(file, port) plumber::pr_run(plumber::pr(file), port = port),
                   args = list(file = normalizePath("api.R"), port = port))
on.exit(api$kill())
res <- NULL
for (i in 1:60) {
  res <- tryCatch(httr2::req_perform(httr2::request(sprintf("http://127.0.0.1:%d/mean?n=4", port))),
                  error = function(e) NULL)
  if (!is.null(res)) break
  Sys.sleep(1)
}
if (is.null(res)) stop("the API never answered:\n", paste(api$read_all_error_lines(), collapse = "\n"))
stopifnot(identical(httr2::resp_body_json(res)$mean[[1]], 2.5))
cat("plumber API answered on port", port, "\n")

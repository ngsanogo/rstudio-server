# A Shiny app runs and answers over HTTP, the way RStudio's Run App serves it.
writeLines(c(
  "library(shiny)",
  "ui <- fluidPage(titlePanel('capability probe'), sliderInput('n', 'n', 1, 10, 5), plotOutput('p'))",
  "server <- function(input, output) output$p <- renderPlot(hist(rnorm(input$n * 10)))",
  "shinyApp(ui, server)"
), "app.R")
port <- httpuv::randomPort()
app <- callr::r_bg(function(dir, port) shiny::runApp(dir, port = port, launch.browser = FALSE),
                   args = list(dir = getwd(), port = port))
on.exit(app$kill())
body <- NULL
for (i in 1:60) {
  body <- tryCatch(rawToChar(curl::curl_fetch_memory(sprintf("http://127.0.0.1:%d/", port))$content),
                   error = function(e) NULL)
  if (!is.null(body)) break
  Sys.sleep(1)
}
if (is.null(body)) stop("the app never answered:\n", paste(app$read_all_error_lines(), collapse = "\n"))
stopifnot(grepl("capability probe", body, fixed = TRUE))
cat("shiny app answered on port", port, "\n")

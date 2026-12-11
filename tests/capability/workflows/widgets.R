# HTML widgets saved as self-contained pages, which needs pandoc.
widgets <- list(
  plotly = plotly::plot_ly(mtcars, x = ~wt, y = ~mpg, type = "scatter", mode = "markers"),
  leaflet = leaflet::addMarkers(leaflet::addTiles(leaflet::leaflet()), lng = 2.35, lat = 48.85),
  dt = DT::datatable(iris),
  reactable = reactable::reactable(mtcars)
)
for (name in names(widgets)) {
  file <- paste0(name, ".html")
  htmlwidgets::saveWidget(widgets[[name]], file, selfcontained = TRUE)
  stopifnot(file.size(file) > 10000)
}
gt::gtsave(gt::gt(head(mtcars)), "table.html")
flextable::save_as_docx(flextable::flextable(head(iris)), path = "table.docx")
stopifnot(file.exists("table.html"), file.size("table.docx") > 0)
cat("self-contained widgets, a gt table and a Word table written\n")

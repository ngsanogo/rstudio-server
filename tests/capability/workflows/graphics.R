# Graphics devices and images: ragg, svglite, Cairo PDF, magick, and an rgl
# scene saved as a web widget (no display needed).
library(ggplot2)
p <- ggplot(mtcars, aes(wt, mpg, colour = factor(cyl))) + geom_point() + labs(title = "Ünïcødé ✓")
ragg::agg_png("plot.png", width = 600, height = 400); print(p); dev.off()
svglite::svglite("plot.svg"); print(p); dev.off()
cairo_pdf("plot.pdf"); print(p); dev.off()
png("base.png", type = "cairo"); plot(1:10); dev.off()
for (f in c("plot.png", "plot.svg", "plot.pdf", "base.png")) stopifnot(file.size(f) > 1000)

img <- magick::image_read("plot.png")
magick::image_write(magick::image_scale(img, "300"), "small.jpg", format = "jpeg")
stopifnot(magick::image_info(magick::image_read("small.jpg"))$width == 300)

options(rgl.useNULL = TRUE)
rgl::plot3d(rnorm(50), rnorm(50), rnorm(50))
htmlwidgets::saveWidget(rgl::rglwidget(), "scene.html", selfcontained = FALSE)
stopifnot(file.exists("scene.html"))
cat("PNG, SVG, PDF, JPEG and a 3D widget written\n")

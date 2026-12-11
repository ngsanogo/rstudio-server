# Geospatial: vectors (sf on GDAL, GEOS, PROJ), rasters (terra, stars), a
# reprojection that needs the PROJ database, and a GeoPackage written and read.
library(sf)
nc <- st_read(system.file("shape/nc.shp", package = "sf"), quiet = TRUE)
nc_m <- st_transform(nc, 32119)
stopifnot(st_crs(nc_m)$epsg == 32119, all(as.numeric(st_area(nc_m)) > 0))
st_write(nc_m, "nc.gpkg", quiet = TRUE)
stopifnot(nrow(st_read("nc.gpkg", quiet = TRUE)) == 100)
stopifnot(nrow(st_intersection(nc_m[1:5, ], st_buffer(nc_m[1, ], 1000))) > 0)

library(terra)
elev <- rast(system.file("ex/elev.tif", package = "terra"))
projected <- project(elev, "EPSG:3857")
stopifnot(global(projected, "mean", na.rm = TRUE)[[1]] > 0)

tif <- stars::read_stars(system.file("tif/L7_ETMs.tif", package = "stars"))
stopifnot(length(dim(tif)) == 3)
cat("sf", as.character(packageVersion("sf")), "with GDAL", sf_extSoftVersion()[["GDAL"]],
    "and PROJ", sf_extSoftVersion()[["PROJ"]], "\n")

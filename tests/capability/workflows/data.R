# Data in and out: SQL engines, columnar formats, spreadsheets, statistical
# formats, fast CSV.
library(DBI)
con <- dbConnect(RSQLite::SQLite(), ":memory:")
dbWriteTable(con, "mtcars", mtcars)
stopifnot(dbGetQuery(con, "select count(*) as n from mtcars")$n == 32)
dbDisconnect(con)

duck <- dbConnect(duckdb::duckdb())
duckdb::duckdb_register(duck, "iris", iris)
stopifnot(nrow(dbGetQuery(duck, "select Species, avg(\"Sepal.Length\") from iris group by 1")) == 3)
dbDisconnect(duck, shutdown = TRUE)

arrow::write_parquet(mtcars, "cars.parquet")
stopifnot(identical(dim(as.data.frame(arrow::read_parquet("cars.parquet"))), dim(mtcars)))
stopifnot(nrow(nanoparquet::read_parquet("cars.parquet")) == 32)

data.table::fwrite(iris, "iris.csv")
stopifnot(nrow(data.table::fread("iris.csv")) == 150, nrow(vroom::vroom("iris.csv", show_col_types = FALSE)) == 150)

writexl::write_xlsx(iris, "iris.xlsx")
stopifnot(nrow(readxl::read_excel("iris.xlsx")) == 150)
openxlsx::write.xlsx(mtcars, "cars.xlsx")
stopifnot(nrow(openxlsx::read.xlsx("cars.xlsx")) == 32)

haven::write_dta(mtcars, "cars.dta")
stopifnot(nrow(haven::read_dta("cars.dta")) == 32)

library(dplyr)
stopifnot(nrow(mtcars |> group_by(cyl) |> summarise(mpg = mean(mpg))) == 3)
cat("SQLite, DuckDB, Parquet, CSV, Excel, Stata and dplyr round trips\n")

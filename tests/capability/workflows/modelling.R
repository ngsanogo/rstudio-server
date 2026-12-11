# Statistics and machine learning across the usual engines.
library(tidymodels)
fit <- workflow(recipe(mpg ~ wt + hp, mtcars) |> step_normalize(all_predictors()), linear_reg()) |> fit(mtcars)
stopifnot(nrow(predict(fit, mtcars)) == 32)

x <- as.matrix(mtcars[, -1]); y <- mtcars$mpg
booster <- xgboost::xgboost(x, y, nrounds = 5)
stopifnot(length(predict(booster, x)) == 32)
stopifnot(ranger::ranger(Species ~ ., iris, num.trees = 50)$prediction.error < 0.2)
stopifnot(inherits(glmnet::cv.glmnet(x, y, nfolds = 3), "cv.glmnet"))
stopifnot(inherits(lme4::lmer(Reaction ~ Days + (Days | Subject), lme4::sleepstudy), "merMod"))
stopifnot(inherits(caret::train(Species ~ ., iris, method = "rpart", trControl = caret::trainControl("cv", 3)), "train"))
fc <- forecast::forecast(forecast::auto.arima(AirPassengers), h = 12)
stopifnot(length(fc$mean) == 12)
g <- igraph::sample_gnp(50, 0.1)
stopifnot(igraph::vcount(g) == 50)
cat("tidymodels, xgboost, ranger, glmnet, lme4, caret, forecast and igraph fitted\n")

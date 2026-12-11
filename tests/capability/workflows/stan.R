# Bayesian models: Stan compiles a model to C++ and samples from it.
library(rstan)
model <- stan_model(model_code = "
  data { int<lower=0> n; vector[n] y; }
  parameters { real mu; real<lower=0> sigma; }
  model { y ~ normal(mu, sigma); }
")
set.seed(1)
fit <- sampling(model, data = list(n = 50, y = rnorm(50, 3)), chains = 2, iter = 500, refresh = 0)
mu <- mean(extract(fit)$mu)
stopifnot(abs(mu - 3) < 0.5)
cat("Stan model compiled and sampled, mu =", round(mu, 2), "\n")

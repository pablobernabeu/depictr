# Diagnostics of models with prior weights, factor responses and aliased terms.

qq_of <- function(model) {
  residual_diagnostics_plot(model, which = "qq", seed = 1)[[1]]
}

test_that("a success is any level but the first of a factor response", {
  set.seed(3)
  x <- rnorm(200)
  r <- factor(sample(c("none", "mild", "severe"), 200, TRUE),
              levels = c("none", "mild", "severe"))
  by_factor <- qq_of(glm(r ~ x, family = binomial))
  by_logical <- qq_of(glm(r != "none" ~ x, family = binomial))
  expect_equal(by_factor$data$sample, by_logical$data$sample)
  expect_lt(max(abs(by_factor$data$sample)), 5)
})

test_that("rows with zero prior weight stay out of every panel", {
  set.seed(3)
  d <- data.frame(x = rnorm(60), w = rep(0:2, 20))
  d$y <- d$x + rnorm(60)
  d$b <- rbinom(60, 1, plogis(d$x))
  d$x[c(5, 59)] <- NA
  used <- d[d$w > 0 & !is.na(d$x), ]
  for (na in list(na.omit, na.exclude)) {
    fits <- list(
      list(lm(y ~ x, d, weights = w, na.action = na),
           lm(y ~ x, used, weights = w)),
      list(glm(b ~ x, binomial, d, weights = w, na.action = na),
           glm(b ~ x, binomial, used, weights = w))
    )
    for (f in fits) {
      a <- residual_diagnostics_plot(f[[1]], which = "resid_leverage")[[1]]$data
      b <- residual_diagnostics_plot(f[[2]], which = "resid_leverage")[[1]]$data
      expect_equal(a, b)
      expect_equal(nrow(qq_of(f[[1]])$data), nrow(used))
      expect_equal(influence_plot(f[[1]])$data, influence_plot(f[[2]])$data)
    }
  }
})

test_that("a binomial glm with fractional weights gets deviance residuals", {
  set.seed(1)
  x <- rnorm(80)
  y <- rbinom(80, 1, plogis(x))
  w <- runif(80, 0.5, 1.5)
  w[1:5] <- 0
  fit <- suppressWarnings(glm(y ~ x, family = binomial, weights = w))
  expect_no_warning(p <- qq_of(fit))
  expect_equal(p$labels$y, "Deviance residuals")
  expect_equal(p$data$sample, unname(residuals(fit))[-(1:5)])
})

test_that("the leverage guide of influence_plot() is twice the mean leverage", {
  set.seed(3)
  d <- data.frame(x = rnorm(60), z = rnorm(60))
  d$x2 <- 2 * d$x
  d$y <- d$x + rnorm(60)
  fit <- lm(y ~ x + z + x2, d)
  expect_equal(influence_plot(fit)$layers[[2]]$data$xintercept,
               2 * mean(hatvalues(fit)))
})

test_that("qq_plot() draws the rows in the fit under na.exclude", {
  set.seed(3)
  d <- data.frame(x = c(rnorm(59), NA), w = rep(0:2, 20))
  d$y <- rnorm(60)
  fit <- lm(y ~ x, d, weights = w, na.action = na.exclude)
  used <- lm(y ~ x, d[d$w > 0 & !is.na(d$x), ], weights = w)
  expect_equal(qq_plot(fit)$data$sample, unname(rstandard(used)))
  expect_s3_class(model_report(fit), "ggplot")
})

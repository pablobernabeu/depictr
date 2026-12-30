# Predictor types and names that the prediction plots have to carry through the
# grid: logicals, dates, durations, percentiles that coincide and columns called
# after a prediction.

# This file is among the slowest of the suite. CRAN's check of the whole
# package must stay under ten minutes, so the file skips on CRAN and runs in
# CI, where NOT_CRAN is set, on Linux, Windows and macOS.
skip_on_cran()

line_y <- function(p, i = 1) ggplot2::ggplot_build(p)$data[[i]]$y

test_that("a logical predictor can be varied, held and used as a moderator", {
  set.seed(1)
  d <- data.frame(x = rnorm(90), on = rep(c(TRUE, FALSE, FALSE), 30))
  d$y <- d$x + 2 * d$on + rnorm(90, sd = 0.2)
  d$hit <- as.integer(d$y > 0.5)
  for (fit in list(
    lm(y ~ x * on, data = d),
    suppressWarnings(glm(hit ~ x + on, data = d, family = binomial))
  )) {
    held <- effects_plot(fit, "x")
    expect_identical(unique(held$data$on), FALSE)
    nd <- data.frame(x = held$data$x, on = FALSE)
    expect_equal(held$data$fit,
                 unname(predict(fit, newdata = nd, type = "response")),
                 tolerance = 1e-8)
    focal <- effects_plot(fit, "on")
    expect_identical(levels(focal$data$on), c("FALSE", "TRUE"))
    expect_no_error(ggplot2::ggplot_build(focal))
    by_on <- interaction_plot(fit, "x", "on")
    expect_identical(levels(by_on$data$.mod), c("FALSE", "TRUE"))
    expect_false(anyNA(by_on$data$.mod))
    expect_identical(as.character(by_on$data$.mod), as.character(by_on$data$on))
    expect_no_error(ggplot2::ggplot_build(interaction_plot(fit, "on", "x")))
  }
  skip_if_not_installed("lme4")
  d$g <- gl(9, 10)
  fit <- suppressMessages(lme4::lmer(y ~ x * on + (1 | g), data = d))
  expect_no_error(effects_plot(fit, "x"))
  expect_no_error(interaction_plot(fit, "x", "on"))
})

test_that("levels of unequal width name the moderator's lines", {
  set.seed(2)
  d <- data.frame(x = rnorm(60), g = rep(c("a", "long name"), 30))
  d$y <- d$x + (d$g == "a") + rnorm(60)
  p <- interaction_plot(lm(y ~ x * g, data = d), "x", "g")
  expect_identical(levels(p$data$.mod), c("a", "long name"))
  expect_identical(as.character(p$data$.mod), as.character(p$data$g))
})

test_that("a predictor called fit, lwr or upr keeps its values on the axis", {
  set.seed(3)
  d <- data.frame(fit = runif(50, 10, 20), lwr = rnorm(50))
  d$y <- 3 * d$fit + d$lwr + rnorm(50)
  m <- lm(y ~ fit * lwr, data = d)
  for (p in list(effects_plot(m, "fit"), interaction_plot(m, "fit", "lwr"))) {
    x <- ggplot2::ggplot_build(p)$data[[1]]$x
    expect_equal(range(x), range(d$fit))
  }
  expect_identical(nlevels(interaction_plot(m, "fit", "lwr")$data$.mod), 3L)
})

test_that("percentiles of the moderator that coincide give one line each", {
  set.seed(4)
  d <- data.frame(x = rnorm(200), z = rep(0:1, c(170, 30)),
                  w = rep(0:1, c(195, 5)))
  d$y <- d$x * (1 + d$z + d$w) + rnorm(200)
  tied <- interaction_plot(lm(y ~ x * z, data = d), "x", "z")
  expect_identical(levels(tied$data$.mod), c("0", "1"))
  # All three percentiles of w are 0, which leaves nothing to compare.
  all_tied <- interaction_plot(lm(y ~ x * w, data = d), "x", "w")
  expect_identical(levels(all_tied$data$.mod), c("0", "1"))
  again <- interaction_plot(lm(y ~ x * z, data = d), "x", "z",
                            moderator_values = c(1, 1, 0))
  expect_identical(levels(again$data$.mod), c("1", "0"))
})

test_that("moderator values that agree to seven digits keep a line each", {
  set.seed(5)
  d <- data.frame(x = rnorm(90), z = 1e6 + rnorm(90, sd = 0.01))
  d$y <- d$x + rnorm(90)
  p <- suppressWarnings(interaction_plot(lm(y ~ x + z, data = d), "x", "z"))
  expect_identical(nlevels(p$data$.mod), 3L)
  expect_false(anyNA(p$data$.mod))
})

test_that("dates, date-times and durations are swept as continuous predictors", {
  set.seed(6)
  days <- 0:59
  d <- data.frame(day = as.Date("2024-01-01") + days,
                  time = as.POSIXct("2024-01-01", tz = "UTC") + 3600 * days,
                  wait = as.difftime(runif(60, 1, 9), units = "hours"),
                  x = rnorm(60))
  d$y <- 0.1 * days + d$x + rnorm(60, sd = 0.1)
  m <- lm(y ~ day + x, data = d)
  p <- effects_plot(m, "day")
  expect_s3_class(p$data$day, "Date")
  expect_identical(nrow(p$data), 100L)
  expect_equal(range(p$data$day), range(d$day))
  expect_equal(p$data$fit,
               unname(predict(m, newdata = data.frame(day = p$data$day,
                                                      x = mean(d$x)))),
               tolerance = 1e-8)
  # Held at its mean, not at the first of 60 equally frequent days.
  expect_equal(unique(effects_plot(m, "x")$data$day), mean(d$day))
  pt <- effects_plot(lm(y ~ time, data = d), "time")
  expect_s3_class(pt$data$time, "POSIXct")
  expect_no_error(ggplot2::ggplot_build(pt))
  by_day <- interaction_plot(lm(y ~ x * day, data = d), "x", "day")
  expect_identical(levels(by_day$data$.mod),
                   c("2024-01-06", "2024-01-30", "2024-02-23"))

  mw <- lm(y ~ wait, data = d)
  pw <- effects_plot(mw, "wait")
  expect_equal(range(pw$data$wait), range(as.numeric(d$wait)))
  expect_identical(pw$labels$x, "wait (hours)")
  expect_no_warning(ggplot2::ggplot_build(pw))
  expect_s3_class(model_report(m), "patchwork")
  expect_identical(model_report(m)[[2]]$labels$title, "Effect of day")
})

test_that("a moderator with three values or fewer is shown at each of them", {
  d <- transform(crop_yield, dose = rep(0:1, length.out = nrow(crop_yield)),
                 step = rep(1:3, length.out = nrow(crop_yield)))
  shown <- function(moderator) {
    fit <- lm(reformulate(c("rainfall", moderator), "yield"), d)
    levels(factor(interaction_plot(fit, "rainfall", moderator)$data[[moderator]]))
  }
  expect_identical(shown("dose"), c("0", "1"))
  expect_identical(shown("step"), c("1", "2", "3"))
  expect_length(shown("fertiliser"), 3L)
})

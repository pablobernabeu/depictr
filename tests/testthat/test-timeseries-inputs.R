# Frequencies, times and groups that the time-series functions must read as given.

# This file is among the slowest of the suite. CRAN's check of the whole
# package must stay under ten minutes, so the file skips on CRAN and runs in
# CI, where NOT_CRAN is set, on Linux, Windows and macOS.
skip_on_cran()

test_that("a fractional frequency is decomposed at its whole part", {
  y <- 100 + 10 * sin(2 * pi * (0:259) * 7 / 365.25)
  weekly <- ts(y, start = 2015, frequency = 365.25 / 7)
  whole <- ts(y, start = 2015, frequency = 52)
  for (m in c("stl", "classical")) {
    expect_message(p <- decompose_plot(weekly, method = m), "using 52 seasons")
    q <- decompose_plot(whole, method = m)
    for (i in 2:4) expect_equal(p[[i]]$data$y, q[[i]]$data$y)
    # The axis keeps the times of the series.
    expect_equal(p[[1]]$data$t, as.numeric(time(weekly)))
  }
  fc <- suppressMessages(ts_forecast(weekly, 26))
  expect_equal(fc$fit, ts_forecast(whole, 26)$fit)
  expect_equal(fc$time, 2015 + (260:285) * 7 / 365.25)
  truth <- 100 + 10 * sin(2 * pi * (260:285) * 7 / 365.25)
  expect_lt(max(abs(fc$fit - truth)), 1.2)
})

test_that("a frequency a hair off a whole number is that number", {
  near <- AirPassengers
  attr(near, "tsp") <- c(1949, 1949 + 143 / 12.0000001, 12.0000001)
  expect_no_message(p <- decompose_plot(near))
  expect_equal(p[[3]]$data$y, decompose_plot(AirPassengers)[[3]]$data$y)
})

test_that("timeseries_plot() refuses a `time` of another length", {
  expect_error(timeseries_plot(1:12, time = 1:6), "one entry per value of `x`")
  expect_error(timeseries_plot(1:6, time = 1:12), "one entry per value of `x`")
  expect_no_error(timeseries_plot(1:6, time = 6:1))
})

test_that("rows with a missing group or time are dropped with a message", {
  d <- data.frame(t = rep(1:5, 2), v = c(1:5, 101:105),
                  g = rep(c("a", NA), each = 5))
  expect_message(p <- timeseries_plot(d, t, v, g), "5 .*missing group")
  expect_equal(p$data$value, 1:5)
  d$g <- NA
  expect_error(timeseries_plot(d, t, v, g), "missing for every observation")
  u <- data.frame(t = c(1:6, NA), v = c(1, 1, 1, 1, 1, 1, 100))
  expect_message(p <- timeseries_plot(u, t, v, rolling = 3), "missing time")
  expect_equal(ggplot2::layer_data(p, 2)$y, c(NA, 1, 1, 1, 1, NA))
})

test_that("missing values at the ends do not narrow the bounds of acf_plot()", {
  set.seed(2)
  v <- as.numeric(arima.sim(list(ar = 0.5), 50))
  for (type in c("correlation", "partial")) {
    a <- acf_plot(v, type = type)
    b <- acf_plot(c(NA, v, rep(NA, 150)), type = type)
    expect_equal(b$data, a$data)
    expect_equal(ggplot2::layer_data(b, 2)$yintercept,
                 ggplot2::layer_data(a, 2)$yintercept)
  }
})

test_that("a Date history takes a date-time forecast, and the reverse", {
  days <- as.Date(sprintf("2020-%02d-01", 1:12))
  ahead <- as.Date(c("2021-01-01", "2021-02-01"))
  h <- data.frame(t = days, v = 1:12)
  f <- data.frame(time = as.POSIXct("2021-01-01", tz = "Europe/Madrid") +
                    c(0, 31 * 86400), fit = 13:14)
  p <- timeseries_plot(h, t, v, forecast = f)
  expect_equal(p$layers[[length(p$layers)]]$data$time[2:3], ahead)
  h$t <- as.POSIXct(format(days), tz = "Europe/Madrid")
  f$time <- ahead
  p <- timeseries_plot(h, t, v, forecast = f)
  expect_equal(format(p$layers[[length(p$layers)]]$data$time[2:3]),
               format(ahead))
})

test_that("season labels may repeat", {
  initials <- substr(month.abb, 1, 1)
  for (style in c("subseries", "season")) {
    p <- seasonal_plot(AirPassengers, style = style, season_labels = initials)
    expect_no_error(ggplot2::ggplot_build(p))
  }
  strips <- seasonal_plot(AirPassengers, season_labels = initials)$facet
  labels <- strips$params$labeller(data.frame(season = as.character(1:12)))
  expect_equal(unlist(labels), initials, ignore_attr = TRUE)
})

test_that("season labels given as numbers or as a factor may repeat too", {
  strips <- function(labels) {
    p <- seasonal_plot(ts(1:20, frequency = length(labels)),
                       season_labels = labels)
    shown <- p$facet$params$labeller(
      data.frame(season = as.character(seq_along(labels))))
    unlist(shown, use.names = FALSE)
  }
  expect_identical(strips(c(1, 1, 2, 2, 3)), c("1", "1", "2", "2", "3"))
  expect_identical(strips(factor(c("a", "b", "a", "b"))), c("a", "b", "a", "b"))
})

test_that("a missing group held as a level is dropped with the usual message", {
  d <- data.frame(t = rep(1:3, 2), v = c(1:3, 101:103),
                  g = addNA(rep(c("a", NA), each = 3)))
  expect_message(p <- timeseries_plot(d, t, v, g),
                 "3 observation\\(s\\) with a missing group were dropped")
  expect_equal(ggplot2::layer_data(p)$y, 1:3)
  expect_message(
    p <- confusion_matrix_plot(addNA(c("a", "b", NA)), c("a", "b", "a")),
    "1 observation\\(s\\) with a missing actual or predicted class")
  expect_equal(sum(p$data$Freq), 2)
})

test_that("forecast times from strptime() fall on the axis of the history", {
  h <- data.frame(t = as.Date("2020-01-01") + 0:9, v = 1:10)
  ahead <- data.frame(fit = 11:12)
  ahead$time <- strptime(c("2020-01-11", "2020-01-12"), "%Y-%m-%d")
  built <- ggplot2::ggplot_build(timeseries_plot(h, t, v, forecast = ahead))$data
  expect_equal(max(unlist(lapply(built, `[[`, "x"))), as.numeric(as.Date("2020-01-12")))
})

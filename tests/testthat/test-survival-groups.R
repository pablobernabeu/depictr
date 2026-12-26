# How survival_plot() pairs its input vectors, names its groups and tests them.

test_that("`status` and `group` must be as long as `time`", {
  expect_error(survival_plot(1:10, c(1, 0)), "one entry per value of `time`")
  expect_error(survival_plot(1:10, rep(1, 10), c("a", "b")),
               "one entry per value of `time`")
})

test_that("a named palette is matched to the groups by name", {
  g <- rep(c("treated", "control"), 3)
  pal <- c(control = "grey50", treated = "red")
  colours <- function(p) {
    p$scales$get_scales("colour")$palette(2)[c("control", "treated")]
  }
  expect_equal(colours(survival_plot(1:6, rep(1, 6), g, palette = pal)), pal)
  # Names that are not the groups leave the palette in order.
  p <- survival_plot(1:6, rep(1, 6), g, palette = c(x = "grey50", y = "red"))
  expect_equal(unname(colours(p)), c("red", "grey50"))
})

test_that("a group labelled by an empty string is drawn and counted", {
  t <- c(1, 2, 3, 4, 2, 3, 4, 5)
  s <- c(1, 0, 1, 1, 1, 1, 0, 1)
  blank <- survival_plot(t, s, rep(c("", "b"), each = 4), risk_table = TRUE,
                         logrank = TRUE)
  named <- survival_plot(t, s, rep(c("a", "b"), each = 4), risk_table = TRUE,
                         logrank = TRUE)
  expect_equal(blank[[2]]$data$n_risk, named[[2]]$data$n_risk)
  expect_equal(blank[[1]]$data$surv, named[[1]]$data$surv)
  expect_equal(blank[[1]]$labels$subtitle, named[[1]]$labels$subtitle)
})

test_that("the log-rank test counts only groups that expect an event", {
  skip_if_not_installed("survival")
  d <- data.frame(t = c(1:10, 3:12, .1, .2, .3),
                  s = c(rep(1, 10), rep(1:0, 5), 0, 0, 0),
                  g = rep(c("a", "b", "c"), c(10, 10, 3)))
  # Group c is censored before the first event, so it changes nothing.
  without <- survival_plot(d$t[1:20], d$s[1:20], d$g[1:20], logrank = TRUE)
  with_c <- survival_plot(d$t, d$s, d$g, logrank = TRUE)
  expect_equal(with_c$labels$subtitle, without$labels$subtitle)
  sf <- survival::survfit(survival::Surv(t, s) ~ g, d)
  expect_equal(survival_plot(sf, logrank = TRUE)$labels$subtitle,
               without$labels$subtitle)
  # With one group left to compare, there is no test.
  two <- d[d$g != "b", ]
  expect_message(p <- survival_plot(two$t, two$s, two$g, logrank = TRUE),
                 "No log-rank test")
  expect_null(p$labels$subtitle)
})

test_that("survfit objects with several curves or states are refused", {
  skip_if_not_installed("survival")
  set.seed(2)
  d <- data.frame(t = rexp(90, .1), s = rbinom(90, 1, .7),
                  g = rep(c("a", "b", "c"), 30))
  cox <- survival::coxph(survival::Surv(t, s) ~ g, d)
  three <- survival::survfit(cox, newdata = data.frame(g = c("a", "b", "c")))
  expect_error(survival_plot(three), "3 predicted curves")
  one <- survival::survfit(cox, newdata = data.frame(g = "a"))
  expect_equal(tail(survival_plot(one)$data$surv, 1), tail(one$surv, 1))
  e <- factor(rep(0:2, 30), 0:2, c("censored", "relapse", "death"))
  states <- survival::survfit(survival::Surv(d$t, e) ~ 1)
  expect_error(survival_plot(states), "multi-state")
})

test_that("a survfit object with fractional weights is drawn, without a test", {
  skip_if_not_installed("survival")
  set.seed(2)
  d <- data.frame(t = rexp(60, .1), s = rbinom(60, 1, .6), g = c("a", "b"),
                  w = runif(60, 0.3, 2))
  sf <- survival::survfit(survival::Surv(t, s) ~ g, d, weights = w)
  expect_message(p <- survival_plot(sf, logrank = TRUE, risk_table = TRUE),
                 "weighted")
  expect_null(p[[1]]$labels$subtitle)
  expect_equal(range(p[[1]]$data$surv), c(min(sf$surv), 1))
})

test_that("large medians and chi-squared values are not in scientific form", {
  p <- survival_plot(c(900, 1045, 1300), c(1, 1, 1), median_line = TRUE)
  expect_equal(p$layers[[length(p$layers)]]$data$label, "median 1045")
  expect_equal(format_three_digits(c(3.14159, 12.345, 100, 12000, 999.6)),
               c("3.14", "12.3", "100", "12000", "1000"))
})

test_that("the curves of a weighted Cox model get no log-rank test", {
  skip_if_not_installed("survival")
  set.seed(2)
  d <- data.frame(t = rexp(90, 0.1), s = rbinom(90, 1, 0.7),
                  g = rep(c("a", "b", "c"), 30))
  # Earlier versions of survival know strata() by its bare name alone.
  strata <- survival::strata
  curves <- function(w) {
    d$w <- w
    survival::survfit(survival::coxph(
      survival::Surv(t, s) ~ strata(g), data = d, weights = w))
  }
  expect_message(p <- survival_plot(curves(rep(4, 90)), logrank = TRUE), "weighted")
  expect_null(p$labels$subtitle)
  expect_no_message(p <- survival_plot(curves(rep(1, 90)), logrank = TRUE))
  expect_false(is.null(p$labels$subtitle))
})

test_that("a median of two digits is not padded", {
  p <- survival_plot(1:4, rep(1, 4), median_line = TRUE)
  expect_identical(p$layers[[length(p$layers)]]$data$label, "median 2.5")
})

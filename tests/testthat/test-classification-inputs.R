# How the classification plots pair outcomes with scores and read a glm's
# response and prior weights.

auc <- function(...) unname(attr(roc_curve_plot(...), "auc"))

test_that("an outcome and a score of different lengths are refused", {
  y <- rep(0:1, 50)
  s <- seq(0, 1, length.out = 100)
  for (f in list(roc_curve_plot, pr_curve_plot, calibration_plot, gain_plot,
                 lift_plot, threshold_plot)) {
    expect_error(f(y, s[1:50]), "same length")
    expect_error(f(y[1:50], s), "same length")
  }
  expect_error(confusion_matrix_plot(y, y[1:50]), "same length")
  # The scores of a model that dropped rows do not line up with the data.
  d <- data.frame(y = y, x = s)
  d$x[c(3, 40)] <- NA
  fit <- glm(y ~ x, data = d, family = binomial)
  expect_error(roc_curve_plot(d$y, fitted(fit)), "same length")
})

test_that("a named `score` list is matched to the models by name", {
  y1 <- rep(0:1, 50)
  y2 <- rev(y1)
  set.seed(1)
  s1 <- y1 + rnorm(100)
  s2 <- y2 + rnorm(100, sd = 3)
  x <- list(A = y1, B = y2)
  right <- c(auc(y1, s1), auc(y2, s2))
  expect_equal(auc(x, list(A = s1, B = s2)), right)
  expect_equal(auc(x, list(B = s2, A = s1)), right)
  expect_equal(auc(x, list(s1, s2)), right)
  expect_error(roc_curve_plot(x, list(A = s1, C = s2)), "no element named B")
  expect_error(roc_curve_plot(x, list(s1)), "1 element")
  expect_error(roc_curve_plot(x, s1), "must be a list")
  # A model in the list needs no score of its own.
  fit <- glm(y1 ~ s1, family = binomial)
  expect_equal(auc(list(M = fit, V = y2), list(V = s2)),
               c(auc(fit), right[2]))
})

test_that("a cbind(successes, failures) response gives its cases' curves", {
  set.seed(1)
  x <- rnorm(100)
  y <- rbinom(100, 1, plogis(x))
  vec <- glm(y ~ x, family = binomial)
  mat <- glm(cbind(y, 1 - y) ~ x, family = binomial)
  expect_equal(auc(mat), auc(vec))
  expect_equal(attr(pr_curve_plot(mat), "average_precision"),
               attr(pr_curve_plot(vec), "average_precision"))
  expect_equal(confusion_matrix_plot(mat)$data$Freq,
               confusion_matrix_plot(vec)$data$Freq)
  grouped <- glm(cbind(c(3, 2, 4), c(1, 2, 3)) ~ c(1, 2, 3), family = binomial)
  expect_error(suppressMessages(roc_curve_plot(grouped)), "must be binary")
})

test_that("whole prior weights count as cases", {
  d <- data.frame(y = c(0, 1, 0, 1), x = c(0, 0, 1, 1), n = c(40, 10, 10, 40))
  long <- d[rep(1:4, d$n), ]
  short <- glm(y ~ x, family = binomial, data = d, weights = n)
  full <- glm(y ~ x, family = binomial, data = long)
  expect_message(p <- roc_curve_plot(short), "prior weight")
  expect_equal(attr(p, "auc"), 0.8)
  expect_equal(attr(p, "auc"), auc(full))
  cm <- suppressMessages(confusion_matrix_plot(short))
  expect_equal(cm$data$Freq, c(40, 10, 10, 40))
  expect_equal(suppressMessages(attr(pr_curve_plot(short),
                                     "average_precision")),
               attr(pr_curve_plot(full), "average_precision"))
  # Weights that are not counts of cases are left out, and the message says so.
  odd <- suppressWarnings(glm(y ~ x, family = binomial, data = long,
                              weights = rep(c(0.5, 1.5), 50)))
  expect_message(p <- roc_curve_plot(odd), "not whole numbers")
  expect_equal(attr(p, "auc"), 0.8)
  expect_no_message(roc_curve_plot(full))
})

test_that("confusion_matrix_plot() reports the pairs it drops", {
  expect_message(
    p <- confusion_matrix_plot(c(1, 0, 1, NA, 1), c(1, 0, NA, 1, 0)),
    "2 observation"
  )
  expect_equal(sum(p$data$Freq), 3)
})

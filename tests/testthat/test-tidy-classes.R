# Model classes and column types that tidy_estimates() and the plots built on it
# meet beyond lm() and glm() with several numeric terms.

test_that("a model with a single coefficient keeps its term", {
  fit <- glm(vs ~ 1, data = mtcars, family = binomial)
  expect_identical(tidy_estimates(fit)$term, "(Intercept)")
  one <- glm(vs ~ 0 + mpg, data = mtcars, family = binomial)
  expect_identical(tidy_estimates(one)$term, "mpg")
  expect_identical(as.character(coefficient_plot(one)$data$label), "mpg")
})

test_that("aliased terms are reported for a glm as for an lm", {
  d <- transform(mtcars, twice = 2 * mpg)
  expect_message(tidy_estimates(lm(hp ~ mpg + twice, data = d)),
                 "1 aliased term.*dropped: twice")
  expect_message(tidy_estimates(glm(vs ~ mpg + twice, data = d,
                                    family = binomial)),
                 "1 aliased term.*dropped: twice")
})

test_that("classes built on lm and glm give their own intervals or are refused", {
  aov_fit <- aov(mpg ~ factor(cyl) + wt, data = mtcars)
  expect_equal(tidy_estimates(aov_fit),
               tidy_estimates(lm(mpg ~ factor(cyl) + wt, data = mtcars)))
  two <- lm(cbind(mpg, hp) ~ wt, data = mtcars)
  expect_error(tidy_estimates(two), "class <mlm/lm>")

  skip_if_not_installed("MASS")
  robust <- MASS::rlm(mpg ~ wt + hp, data = mtcars)
  td <- tidy_estimates(robust)
  se <- summary(robust)$coefficients[, 2]
  expect_equal(td$conf.high, unname(coef(robust) + qnorm(0.975) * se))
  skip_if_not_installed("mgcv")
  smooth <- mgcv::gam(mpg ~ s(wt) + hp, data = mtcars)
  expect_identical(tidy_estimates(smooth)$term, c("(Intercept)", "hp"))
  expect_equal(tidy_estimates(smooth)$std.error,
               unname(summary(smooth)$p.table[, 2]))
})

test_that("each outcome of a multinomial model keeps its own terms", {
  skip_if_not_installed("nnet")
  skip_if_not_installed("broom")
  fit <- nnet::multinom(Species ~ Sepal.Width, data = iris, trace = FALSE)
  td <- tidy_estimates(fit)
  expect_identical(td$term, c("versicolor: (Intercept)",
                              "versicolor: Sepal.Width",
                              "virginica: (Intercept)",
                              "virginica: Sepal.Width"))
})

# The table broom::tidy() returns for a class whose package the tests do not
# load, with the columns and the rows broom gives it.
tidy_as <- function(class, ..., .env = parent.frame()) {
  td <- data.frame(..., std.error = 0.1, stringsAsFactors = FALSE)
  local_mocked_bindings(tidy = function(x, ...) td, .package = "broom",
                        .env = .env)
  structure(list(), class = class)
}

test_that("the thresholds of an ordinal model are no coefficients", {
  skip_if_not_installed("broom")
  skip_if_not_installed("MASS")
  fit <- MASS::polr(education ~ stress + age, data = wellbeing_survey,
                    Hess = TRUE)
  expect_message(td <- tidy_estimates(fit),
                 paste("2 threshold(s) of an ordinal model were dropped:",
                       paste(names(fit$zeta), collapse = ", ")), fixed = TRUE)
  expect_identical(td$term, c("stress", "age"))
  expect_equal(td$estimate, unname(coef(fit)))
  expect_setequal(
    suppressMessages(coefficient_plot(fit, intercept = TRUE))$data$label,
    c("stress", "age"))
  # A model of thresholds alone adds no row to those of another.
  null <- MASS::polr(education ~ 1, data = wellbeing_survey, Hess = TRUE)
  p <- suppressMessages(compare_models(null = null, full = fit))
  expect_setequal(as.character(p$data$label), c("stress", "age"))
  # broom marks the thresholds of clm(), nominal effects among them, as
  # intercepts and the coefficients of its scale model as 'scale'.
  for (class in c("clm", "clmm")) {
    ordinal <- tidy_as(class, term = c("lo|mid.(Intercept)", "lo|mid.g", "x", "z"),
                       estimate = c(-1, 0.2, 0.5, 0.3),
                       coef.type = c("intercept", "intercept", "location", "scale"))
    expect_message(td <- tidy_estimates(ordinal), "2 threshold\\(s\\).*lo\\|mid\\.g")
    expect_equal(td$estimate, c(0.5, 0.3))
  }
})

test_that("a scale coefficient of clm() is told apart from the location one", {
  skip_if_not_installed("broom")
  # broom gives both rows of x the limits of the first.
  ordinal <- tidy_as("clm", term = c("lo|mid", "x", "x", "z"),
                     estimate = c(-1, 0.5, 0.3, 0.2),
                     conf.low = c(NA, 0.35, 0.35, NA),
                     conf.high = c(NA, 0.75, 0.75, NA),
                     coef.type = c("intercept", "location", "scale", "scale"))
  td <- suppressMessages(tidy_estimates(ordinal))
  expect_identical(td$term, c("x", "scale: x", "scale: z"))
  half <- qnorm(0.975) * 0.1
  expect_equal(td$conf.low, c(0.35, 0.3 - half, 0.2 - half))
  expect_equal(td$conf.high, c(0.75, 0.3 + half, 0.2 + half))
  expect_setequal(suppressMessages(coefficient_plot(ordinal))$data$label,
                  c("x", "scale: x", "scale: z"))
})

test_that("only the mean model of a beta regression gives coefficients", {
  skip_if_not_installed("broom")
  beta <- tidy_as("betareg",
                  term = c("(Intercept)", "rainfall", "(Intercept)", "rainfall"),
                  estimate = c(1, 0.4, 2, 0.1),
                  component = rep(c("mean", "precision"), each = 2))
  # The message names the component, since the mean model has the same terms.
  expect_message(td <- tidy_estimates(beta),
                 paste("2 parameter(s) of a beta regression outside the model of",
                       "the mean were dropped: precision: (Intercept),",
                       "precision: rainfall."), fixed = TRUE)
  expect_identical(td$term, c("(Intercept)", "rainfall"))
  expect_equal(td$estimate, c(1, 0.4))
  # The terms keep the names they have in other models.
  fit <- lm(yield ~ rainfall, data = crop_yield)
  p <- suppressMessages(compare_models(beta = beta, lm = fit))
  expect_identical(unique(as.character(p$data$label)), "rainfall")
  expect_no_warning(p <- suppressMessages(
    coefficient_plot(beta, labels = c(rainfall = "Rain"))))
  expect_identical(as.character(p$data$label), "Rain")
})

test_that("only the later components of a model are named before their terms", {
  skip_if_not_installed("broom")
  zero_inflated <- tidy_as("two_part",
                           term = c("(Intercept)", "x", "(Intercept)", "x"),
                           estimate = 1:4,
                           component = rep(c("cond", "zi"), each = 2))
  expect_no_message(td <- tidy_estimates(zero_inflated))
  expect_identical(td$term, c("(Intercept)", "x", "zi: (Intercept)", "zi: x"))
  expect_setequal(coefficient_plot(zero_inflated)$data$label, c("x", "zi: x"))
})

test_that("an lm whose confint() leaves coefficients out gets their t limits", {
  fit <- lm(mpg ~ wt + hp, data = mtcars)
  expected <- tidy_estimates(fit, conf_level = 0.9)
  # confint() of a segmented fit gives a row per breakpoint and no other.
  for (own in list(
    matrix(c(3, 2, 4), 1, dimnames = list("psi1.wt", c("Est.", "low", "up"))),
    matrix(1:2, 1, dimnames = list("wt", c("5 %", "95 %"))),
    list(wt = 1:2)
  )) {
    local_mocked_bindings(confint = function(object, ...) own,
                          .package = "stats")
    expect_equal(tidy_estimates(fit, conf_level = 0.9), expected)
  }
  # confint() of a fit with two segmented terms warns that it gives the first
  # alone, which is not true of the table returned here.
  local_mocked_bindings(confint = function(object, ...) {
    warning("The first is taken")
    matrix(c(3, 2, 4), 1)
  }, .package = "stats")
  expect_no_warning(td <- tidy_estimates(fit, conf_level = 0.9))
  expect_equal(td, expected)
  local_mocked_bindings(confint = function(object, ...) stop("no intervals"),
                        .package = "stats")
  expect_equal(tidy_estimates(fit, conf_level = 0.9), expected)
})

test_that("numbers stored as a factor are read by their labels", {
  est <- data.frame(term = c("a", "b"), estimate = factor(c("10", "2.5")),
                    std.error = factor(c("0.3", "0.1")))
  expect_equal(tidy_estimates(est)$estimate, c(10, 2.5))
  expect_equal(tidy_estimates(est)$std.error, c(0.3, 0.1))
  power <- data.frame(n = factor(c("20", "40", "100")), power = c(0.2, 0.5, 0.9))
  expect_equal(power_curve_plot(power)$data$n, c(20, 40, 100))
  power$n <- factor(c("20", "40", "all"))
  expect_error(power_curve_plot(power), "`n` must hold numbers, and it holds 'all'")
  re <- data.frame(level = c("a", "b"), estimate = factor(c("0.5", "-2")))
  expect_setequal(random_effects_plot(re)$data$estimate, c(0.5, -2))
})

test_that("power limits beyond 0 and 1 stay in the figure", {
  power <- data.frame(n = c(10, 20, 30), power = c(0.03, 0.5, 0.99),
                      lower = c(-0.02, 0.4, 0.95), upper = c(0.08, 0.6, 1.03))
  p <- power_curve_plot(power)
  expect_equal(p$data$lower, c(0, 0.4, 0.95))
  expect_equal(p$data$upper, c(0.08, 0.6, 1))
  power$upper[2] <- NA
  expect_identical(is.na(power_curve_plot(power)$data$upper),
                   c(FALSE, TRUE, FALSE))
})

test_that("random effects of several grouping factors have panels of their own", {
  re <- data.frame(group = rep(c("school", "town"), each = 3),
                   level = rep(1:3, 2), estimate = c(1, 2, 3, -1, -2, -3))
  p <- random_effects_plot(re)
  expect_setequal(p$data$facet, c("school", "town"))
  re$term <- "slope"
  expect_setequal(random_effects_plot(re)$data$facet,
                  c("school: slope", "town: slope"))
  expect_error(random_effects_plot(re[c("level", "estimate")]),
               "level '1' appears more than once")
})

test_that("frequentist_bayesian_plot() describes only the intervals it draws", {
  freq <- lm(yield ~ rainfall + fertiliser, data = crop_yield)
  bare <- data.frame(term = names(coef(freq)), estimate = coef(freq))
  p <- frequentist_bayesian_plot(freq, bare)
  expect_identical(p$labels$caption, "Frequentist: 95% confidence interval.")
  bare$std.error <- 0.1
  expect_match(frequentist_bayesian_plot(freq, bare)$labels$caption,
               "Bayesian: 95% interval.", fixed = TRUE)
})

test_that("frequentist_bayesian_plot(exponentiate = TRUE) names the ratio", {
  fit <- glm(vs ~ mpg, data = mtcars, family = binomial)
  bayes <- data.frame(term = c("b_Intercept", "b_mpg"), estimate = c(-8, 0.4),
                      std.error = c(3, 0.15))
  p <- frequentist_bayesian_plot(fit, bayes, exponentiate = TRUE, facet = FALSE)
  expect_identical(p$labels$x, "Odds ratio")
  line <- Filter(function(l) inherits(l$geom, "GeomVline"), p$layers)[[1]]
  expect_identical(line$data$xintercept, 1)
  own <- frequentist_bayesian_plot(fit, bayes, exponentiate = TRUE,
                                   facet = FALSE, vertical_line_at_x = 2,
                                   x_lab = "OR")
  expect_identical(own$labels$x, "OR")
})

test_that("the outcome of a multinomial model is no part of an interaction", {
  skip_if_not_installed("nnet")
  skip_if_not_installed("broom")
  fit <- nnet::multinom(education ~ stress * age, data = wellbeing_survey,
                        trace = FALSE)
  labels <- as.character(coefficient_plot(fit)$data$label)
  expect_setequal(labels, c(
    "postgraduate: stress", "postgraduate: age", "postgraduate: stress \u00d7 age",
    "undergraduate: stress", "undergraduate: age", "undergraduate: stress \u00d7 age"))
  expect_setequal(as.character(compare_models(a = fit, b = fit)$data$label), labels)
  expect_true("postgraduate: Intercept" %in%
                coefficient_plot(fit, intercept = TRUE)$data$label)
  # A colon with a space on either side still joins two names.
  expect_identical(format_terms(c("a:b", "a : b"), interaction = "asterisk"),
                   c("a * b", "a  *  b"))
})

test_that("the gam part of a gamm() fit gives its parametric terms", {
  skip_if_not_installed("mgcv")
  fit <- mgcv::gamm(yield ~ s(rainfall) + fertiliser, data = crop_yield)$gam
  expect_identical(tidy_estimates(fit)$term, c("(Intercept)", "fertiliser"))
  expect_equal(tidy_estimates(fit)$estimate, unname(summary(fit)$p.table[, 1]))
})

test_that("vif_plot() shows no backticks inside an interaction", {
  d <- transform(crop_yield, `soil pH` = soil_ph, check.names = FALSE)
  p <- vif_plot(lm(yield ~ `soil pH` * rainfall, d))
  expect_setequal(as.character(p$data$term),
                  c("soil pH", "rainfall", "soil pH:rainfall"))
})

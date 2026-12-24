# Coefficient names that hold backticks, colons or a clash of labels.

test_that("a predictor whose name needs backticks is scaled and labelled", {
  d <- crop_yield
  names(d)[names(d) == "rainfall"] <- "rain fall"
  plain <- lm(yield ~ rainfall + treatment, data = crop_yield)
  quoted <- lm(yield ~ `rain fall` + treatment, data = d)
  p <- expect_no_warning(coefficient_plot(quoted, standardise = TRUE))
  expect_equal(p$data$estimate,
               coefficient_plot(plain, standardise = TRUE)$data$estimate)
  expect_true("rain fall" %in% p$data$label)
  expect_identical(p$labels$x,
                   "Estimate per SD of predictor (contrasts unscaled)")

  d$`crop type` <- factor(rep(c("oat", "rye"), length.out = nrow(d)))
  fit <- lm(yield ~ `rain fall` * `crop type`, data = d)
  labels <- as.character(coefficient_plot(fit)$data$label)
  expect_setequal(labels, c("rain fall", "crop type: rye",
                            "rain fall \u00d7 crop type: rye"))
  expect_true("rain fall" %in% vif_plot(quoted)$data$term)
  expect_identical(format_terms(c("`a b`", "`a b`:c", "I(`a b`^2)")),
                   c("a b", "a b \u00d7 c", "I(`a b`^2)"))
})

test_that("the axis does not say per SD where nothing was scaled", {
  est <- data.frame(term = c("a", "b"), estimate = 1:2, std.error = 0.1)
  p <- suppressWarnings(coefficient_plot(est, standardise = TRUE))
  expect_identical(p$labels$x, "Estimate")
  expect_warning(coefficient_plot(est, standardise = TRUE), "data frame")
})

test_that("a level or a call that holds a colon stays whole", {
  d <- data.frame(y = c(1.2, 2.1, 3.4, 2.2, 1.9, 3.8, 1.1, 2.6),
                  x = c(1, 4, 2, 6, 3, 8, 5, 7),
                  time = rep(c("08:00", "14:30"), each = 4))
  labels <- as.character(coefficient_plot(lm(y ~ x * time, data = d))$data$label)
  expect_setequal(labels,
                  c("x", "time: 14:30", "x \u00d7 time: 14:30"))
  s <- lm(yield ~ splines::ns(rainfall, 2) + fertiliser, data = crop_yield)
  shown <- as.character(coefficient_plot(s)$data$label)
  expect_setequal(shown, c("splines::ns(rainfall, 2): 1",
                           "splines::ns(rainfall, 2): 2", "fertiliser"))
  expect_identical(
    format_terms(c("splines::ns(x, 2)", "f(a:b):c", "a:b:c", "g(0,20]:x", NA)),
    c("splines::ns(x, 2)", "f(a:b) \u00d7 c", "a \u00d7 b \u00d7 c",
      "g(0,20] \u00d7 x", NA)
  )
})

test_that("two terms that would share a row are refused", {
  clash <- data.frame(term = c("size", "b_size"), estimate = c(1, 5),
                      std.error = 0.1)
  other <- data.frame(term = "size", estimate = 2, std.error = 0.1)
  expect_error(compare_models(A = clash, B = other),
               "size and b_size in 'A' share the label 'size'")
  expect_error(coefficient_plot(clash), "share the label 'size'")
  both <- data.frame(term = c("b_Intercept", "Intercept", "x"),
                     estimate = 1:3, std.error = 0.1)
  expect_error(compare_models(A = both, B = other, intercept = TRUE),
               "b_Intercept and Intercept in 'A'")
  twice <- data.frame(term = c("x", "x"), estimate = 1:2, std.error = 0.1)
  expect_error(compare_models(A = twice, B = other), "x appears more than once in 'A'")
  # One term in two sources is what the figure is for.
  expect_no_error(compare_models(A = other, B = data.frame(
    term = "b_size", estimate = 1, std.error = 0.1)))
  # A clash that `labels` resolves is accepted.
  expect_no_error(compare_models(A = clash, B = other,
                                 labels = c(b_size = "size, prior")))
})

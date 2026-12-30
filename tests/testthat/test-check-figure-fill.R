# The audit measures the fill a layer draws, not one it merely carries.

# This file is among the slowest of the suite. CRAN's check of the whole
# package must stay under ten minutes, so the file skips on CRAN and runs in
# CI, where NOT_CRAN is set, on Linux, Windows and macOS.
skip_on_cran()

colour_rows <- function(p) {
  out <- check_figure(p)
  out$verdict[match("colour_separability", out$check)]
}

test_that("a fill that no layer draws is not audited", {
  base <- ggplot2::ggplot(
    crop_yield,
    ggplot2::aes(.data$rainfall, .data$yield, fill = .data$treatment)
  ) + theme_depictr()
  mean_range <- function(shape) {
    ggplot2::stat_summary(ggplot2::aes(x = .data$treatment), shape = shape,
                          fun = mean, fun.min = min, fun.max = max)
  }
  expect_identical(colour_rows(base + ggplot2::geom_point()), "not applicable")
  expect_identical(colour_rows(base + ggplot2::geom_line()), "not applicable")
  expect_identical(colour_rows(base + mean_range(19)), "not applicable")
  expect_identical(
    colour_rows(base + ggplot2::geom_smooth(method = "lm", formula = y ~ x,
                                            se = FALSE)),
    "not applicable"
  )
  # The same mapping where it is drawn.
  expect_identical(colour_rows(base + ggplot2::geom_point(shape = 21)), "pass")
  expect_identical(
    colour_rows(base + ggplot2::geom_point(shape = "circle filled")), "pass"
  )
  expect_identical(colour_rows(base + mean_range(21)), "pass")
  expect_identical(
    colour_rows(base + ggplot2::geom_smooth(method = "lm", formula = y ~ x)),
    "pass"
  )
})

test_that("a shape or line type that a layer does not draw is not redundant", {
  base <- ggplot2::ggplot(
    crop_yield,
    ggplot2::aes(.data$rainfall, .data$yield, colour = .data$treatment)
  ) + theme_depictr()
  measured <- function(p) {
    out <- check_figure(p)
    out$measured[out$check == "redundant_encoding"]
  }
  shape <- ggplot2::aes(shape = .data$treatment)
  linetype <- ggplot2::aes(linetype = .data$treatment)
  expect_identical(measured(base + shape + ggplot2::geom_line()), 0)
  expect_identical(measured(base + linetype + ggplot2::geom_point()), 0)
  expect_identical(measured(base + shape + ggplot2::geom_point()), 1)
  expect_identical(measured(base + linetype + ggplot2::geom_line()), 1)
  expect_identical(
    measured(base + shape + linetype + ggplot2::geom_line() + ggplot2::geom_point()), 2
  )
})

test_that("points drawn as a single character can be audited", {
  p <- ggplot2::ggplot(crop_yield, ggplot2::aes(rainfall, yield, colour = treatment))
  for (shape in c("+", ".", "a")) {
    expect_s3_class(check_figure(p + ggplot2::geom_point(shape = shape)), "data.frame")
  }
  p <- p + ggplot2::geom_point(ggplot2::aes(shape = treatment)) +
    ggplot2::scale_shape_manual(values = c("a", "b"))
  expect_s3_class(check_figure(p), "data.frame")
})

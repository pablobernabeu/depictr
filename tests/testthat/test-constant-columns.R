# Which columns count as constant, and what a constant column does to a plot.

test_that("a column is constant relative to the size of its values", {
  expect_true(is_constant(rep(7, 5)))
  expect_true(is_constant(rep(0, 5)))
  expect_true(is_constant(c(0.1 + 0.2, 0.3, 0.3, 0.3)))
  u <- c(0.1, 0.7, 1.3, 2.9, 5.3)
  expect_true(is_constant((u * 3) / 3 - u))
  expect_true(is_constant(c(1, NA)))
  expect_false(is_constant(1:5 * 1e-9))
  expect_false(is_constant(1e6 + 0:4 * 1e-3))
  expect_false(is_constant(c(1, 2, -Inf)))
})

test_that("a variable in small units is kept", {
  d <- crop_yield[c("rainfall", "fertiliser", "yield")]
  d$conc <- crop_yield$soil_ph
  small <- transform(d, conc = conc * 1e-9)
  expect_no_message(p <- correlation_heatmap(small))
  expect_equal(p$data$corr, correlation_heatmap(d)$data$corr)
  expect_equal(cluster_plot(small, k = 2, seed = 1)$labels$x,
               cluster_plot(d, k = 2, seed = 1)$labels$x)
})

test_that("an infinite value gives n/a correlations and a clear refusal", {
  d <- data.frame(a = c(1, 2, 3, 5), b = log(c(0, 2, 3, 4)), c = c(3, 1, 4, 1))
  expect_no_error(p <- correlation_heatmap(d))
  expect_true(anyNA(p$data$corr))
  expect_error(cluster_plot(d, k = 2), "infinite value.*: b\\.")
})

test_that("a constant column does not stretch the heights of a dendrogram", {
  d <- data.frame(a = c(1, 2, 4, 8, 16), b = c(3, 1, 4, 1, 5))
  height <- function(d, ...) {
    max(ggplot2::layer_data(dendrogram_plot(d, ...))$yend)
  }
  right <- max(hclust(dist(scale(d)))$height)
  expect_equal(height(d), right)
  expect_message(with_k <- height(cbind(d, k = 7)), "zero-variance column")
  expect_equal(with_k, right)
  expect_error(suppressMessages(dendrogram_plot(data.frame(k = rep(1, 5)))),
               "non-zero variance")
})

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
  # A rank method places the infinite value last. The figures are pinned in the
  # Python twin's tests too.
  top <- data.frame(a = c(1:5, Inf), b = c(2, 1, 4, 3, 6, 100),
                    c = c(1, 3, 2, 5, 4, NA))
  r <- function(method) correlation_heatmap(top, method = method)$data$corr
  expect_equal(r("spearman")[c(1, 2, 3)], c(1, 31 / 35, 0.8))
  expect_equal(r("kendall")[c(1, 2, 3)], c(1, 11 / 15, 0.6))
  # c has no value beside the infinite one, so their correlation is defined.
  expect_equal(r("pearson")[c(1, 2, 3)], c(NaN, NaN, 0.8))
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

test_that("a column of rounding errors is constant, and one in a tiny unit is not", {
  d <- crop_yield[c("rainfall", "fertiliser", "yield")]
  plain <- cluster_plot(d, k = 2, seed = 1)$labels$x
  d$diff <- (d$rainfall + d$fertiliser + d$yield) -
    (d$yield + d$fertiliser + d$rainfall)
  expect_gt(max(abs(d$diff)), 0)
  expect_message(p <- cluster_plot(d, k = 2, seed = 1),
                 "dropping zero-variance column\\(s\\): diff")
  expect_identical(p$labels$x, plain)
  # Magnetic fields in tesla, and concentrations in moles per litre.
  expect_false(is_constant(c(1.31, -0.87, 2.04, 0.12) * 1e-13))
  expect_false(is_constant(c(120, 95, 101) * 1e-15))
  expect_false(is_constant(c(0.25, 0.5)))
  expect_true(is_constant(c(0, 0)))
})

test_that("pca_plot() and scree_plot() drop a column that does not vary", {
  set.seed(1)
  m <- matrix(rexp(90), 30)
  d <- as.data.frame(m / rowSums(m))
  share <- scree_plot(d)$data$variance
  d$total <- rowSums(d)
  expect_message(p <- scree_plot(d), "scree_plot\\(\\): dropping .*total")
  expect_equal(p$data$variance, share)
  d$total <- 1
  expect_message(p <- pca_plot(d), "pca_plot\\(\\): dropping .*total")
  expect_s3_class(p, "ggplot")
  # Without scaling, such a column adds nothing and stays.
  expect_no_message(pca_plot(d, scale = FALSE))
  expect_error(suppressMessages(pca_plot(d[3:4])), "two numeric columns that vary")
})

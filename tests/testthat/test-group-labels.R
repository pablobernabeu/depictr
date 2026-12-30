# Group levels, column names and raw values that a plot must carry unchanged.

# This file is among the slowest of the suite. CRAN's check of the whole
# package must stay under ten minutes, so the file skips on CRAN and runs in
# CI, where NOT_CRAN is set, on Linux, Windows and macOS.
skip_on_cran()

built <- function(p, i = 1L) ggplot2::ggplot_build(p)$data[[i]]

# read.csv() reads a blank text cell as an empty string.
blank <- data.frame(arm = rep(c("", "b"), each = 3), v = c(1, 2, 3, 7, 8, 9))

test_that("explore_bivariate() draws the columns named in the call", {
  df <- data.frame(dose = 1:20, resp = 2 * (1:20), x = 101:120, y = 520:501)
  for (d in list(df, df[c("dose", "resp", "y")], df[c("dose", "resp")])) {
    expect_equal(built(explore_bivariate(d, dose, resp))[c("x", "y")],
                 data.frame(x = d$dose, y = d$resp), ignore_attr = TRUE)
    expect_equal(built(explore_bivariate(d, "dose", "resp"))$y, d$resp)
  }
})

test_that("raw points are drawn at their own values", {
  set.seed(1)
  d <- data.frame(g = rep(c("a", "b"), each = 50),
                  score = sample(1:5, 100, TRUE))
  expect_equal(as.numeric(built(group_comparison_plot(d, score, g))$y), d$score)
  p <- estimation_plot(d, score, g, n_boot = 50)
  expect_equal(as.numeric(built(p[[1]])$y), d$score)
})

test_that("a level that is an empty string is a group like any other", {
  named <- transform(blank, arm = ifelse(arm == "", "a", arm))
  set.seed(1)
  p <- expect_no_warning(estimation_plot(blank, v, arm, n_boot = 100))
  diffs <- attr(p, "differences")
  expect_equal(diffs$diff, 6)
  expect_equal(diffs$hedges_g, 4.8)
  p <- expect_no_warning(estimation_plot(blank, v, arm, reference = "b",
                                         n_boot = 100))
  expect_equal(unique(built(p[[2]], 2)$colour), depictr_palette(2)[2])
  expect_equal(built(raincloud_plot(blank, v, arm), 3)[c("middle", "x")],
               built(raincloud_plot(named, v, arm), 3)[c("middle", "x")])
  expect_equal(built(ridgeline_plot(blank, v, arm))$ymax,
               built(ridgeline_plot(named, v, arm))$ymax)
  expect_equal(names(summary_table(blank, group = "arm")),
               c("variable", "statistic", "Overall", "", "b"))
  expect_no_error(silhouette_plot(blank, clusters = blank$arm, cols = "v"))
  wide <- data.frame(arm = c("", "", "b", "b"), t = c(1, 2, 1, 2), v = 1:4)
  p <- dumbbell_plot(wide, arm, v, t)
  expect_setequal(as.character(p$data$category), c("", "b"))
})

test_that("dumbbell_plot() names the categories it leaves out", {
  u <- data.frame(site = c("A", "A", "B", "B", "C"),
                  t = c("pre", "post", "pre", "post", "pre"), v = 1:5)
  expect_message(p <- dumbbell_plot(u, site, v, t), "only one group: C\\.")
  expect_setequal(as.character(p$data$category), c("A", "B"))
  expect_no_message(dumbbell_plot(u[1:4, ], site, v, t))
})

test_that("summary_table() keeps the names of its variables and levels", {
  tab <- summary_table(data.frame(age = c(20, 30, 40), N = c(10, 12, 20)))
  expect_equal(tab$variable, c("N", "age", "N"))
  d <- data.frame(v = 1:4, g = c("Overall", "b", "b", "variable"))
  tab <- summary_table(d, vars = "v", group = "g")
  expect_equal(anyDuplicated(names(tab)), 0L)
  expect_equal(tab$Overall[1], "4")
  expect_equal(tab$Overall_[1], "1")
  expect_equal(tab$variable, c("N", "v"))
})

test_that("raincloud_plot() draws the box of outlier_plot()", {
  parts <- c("ymin", "lower", "middle", "upper", "ymax")
  for (v in list(c(1:7, 12), 1:4, c(0, 10, 10, 10), crop_yield$yield)) {
    d <- data.frame(g = "a", v = v)
    expect_equal(unlist(built(raincloud_plot(d, v, g), 3)[parts]),
                 unlist(built(outlier_plot(d, v, g))[parts]),
                 ignore_attr = TRUE)
  }
})

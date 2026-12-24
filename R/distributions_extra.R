# Raincloud and group-comparison plots ---------------------------------------

#' Raincloud plot
#'
#' A raincloud plot combines three views of a distribution: a half-violin
#' density (the cloud), a narrow boxplot and the raw jittered points (the rain).
#' It shows the shape, the summary and the individual observations together,
#' which a boxplot alone does not. The plot is built with base R and ggplot2
#' alone, with no extra package dependency.
#'
#' Groups with fewer than two observations cannot have a density estimated, so
#' their half-violin is omitted (the points and box are still drawn) and a
#' warning is issued.
#'
#' @param data A data frame.
#' @param y The numeric variable (string or unquoted name).
#' @param group Optional grouping variable on the x-axis. A numeric code counts
#'   as a group, but a numeric column with more than 20 distinct values is
#'   refused as continuous. Rows with a missing group are dropped with a
#'   message, and levels without rows are left out of the plot and its palette.
#' @param width Maximum width of the half-violin.
#' @param point_alpha Transparency of the rain points.
#' @param palette Colours for the groups. Defaults to [depictr_palette()].
#' @param title,x_lab,y_lab Title and axis labels.
#'
#' @return A [ggplot2::ggplot] object.
#' @export
#' @examples
#' raincloud_plot(lexical_decision, RT, group = condition)
#' raincloud_plot(crop_yield, yield, group = treatment)
raincloud_plot <- function(data, y, group = NULL, width = 0.4,
                           point_alpha = 0.4, palette = NULL, title = NULL,
                           x_lab = NULL, y_lab = NULL) {
  y <- resolve_var(data, rlang::enquo(y), "y")
  group <- resolve_var(data, rlang::enquo(group), "group")
  if (!is.numeric(data[[y]])) stop("`y` must be numeric.", call. = FALSE)
  y_lab <- y_lab %||% y

  prep <- prepare_group(data[!is.na(data[[y]]), , drop = FALSE], group,
                        palette)
  d <- prep$data
  palette <- prep$palette
  d$.g <- if (is.null(group)) factor("all") else d[[group]]
  groups <- levels(d$.g)
  # Positions are looked up by match(), not by name, so that a group whose label
  # is an empty string is found.
  pos <- seq_along(groups)

  # Each element carries its density row (NULL if too sparse to estimate) and,
  # for a sparse group, its name -- read back below rather than accumulated
  # with `<<-`, so the loop body cannot leak or mutate a parent-frame variable.
  res <- lapply(groups, function(g) {
    v <- d[[y]][d$.g == g]
    # stats::density() needs at least two points to pick a bandwidth, so a
    # group with fewer is shown as points + box only (no half-violin).
    if (length(v) < 2) return(list(row = NULL, sparse = g))
    de <- stats::density(v)
    w <- de$y / max(de$y) * width
    at <- match(g, groups)
    list(row = data.frame(g = factor(g, levels = groups),
                          x = c(at + w, rep(at, length(w))),
                          yy = c(de$x, rev(de$x)),
                          stringsAsFactors = FALSE),
        sparse = NULL)
  })
  dens <- do.call(rbind, lapply(res, `[[`, "row"))
  sparse <- unlist(lapply(res, `[[`, "sparse"))
  if (length(sparse)) {
    warning("No half-violin drawn for group(s) with n < 2: ",
            paste(sparse, collapse = ", "),
            "; showing points and box only.", call. = FALSE)
  }
  box <- do.call(rbind, lapply(groups, function(g) {
    bs <- box_stats(d[[y]][d$.g == g])
    data.frame(g = factor(g, levels = groups), x = match(g, groups),
               ymin = bs[1], lower = bs[2],
               middle = bs[3], upper = bs[4], ymax = bs[5],
               stringsAsFactors = FALSE)
  }))
  d$.x <- as.integer(d$.g) - 0.22 +
    stats::runif(nrow(d), -0.06, 0.06)

  p <- ggplot2::ggplot()
  if (!is.null(dens) && nrow(dens)) {
    p <- p + ggplot2::geom_polygon(
      data = dens,
      ggplot2::aes(x = .data$x, y = .data$yy, fill = .data$g, group = .data$g),
      alpha = 0.5, colour = NA
    )
  }
  p <- p +
    ggplot2::geom_point(
      data = d,
      ggplot2::aes(x = .data$.x, y = .data[[y]], colour = .data$.g),
      alpha = point_alpha, size = 0.9
    ) +
    ggplot2::geom_boxplot(
      data = box,
      ggplot2::aes(x = .data$x, ymin = .data$ymin, lower = .data$lower,
                   middle = .data$middle, upper = .data$upper,
                   ymax = .data$ymax, colour = .data$g, group = .data$g),
      stat = "identity", width = 0.09, fill = "white"
    ) +
    ggplot2::scale_x_continuous(breaks = pos, labels = groups) +
    ggplot2::labs(x = x_lab %||% (group %||% NULL), y = y_lab, title = title) +
    theme_depictr(grid = "y") +
    ggplot2::theme(legend.position = "none")

  if (is.null(palette)) {
    p <- p + scale_fill_depictr() + scale_colour_depictr()
  } else {
    p <- p + ggplot2::scale_colour_manual(values = palette)
    # Only the half-violins are filled, so when every group is too sparse for
    # one, a fill scale named by level would find no level to colour and warn.
    if (!is.null(dens) && nrow(dens)) {
      p <- p + ggplot2::scale_fill_manual(values = palette)
    }
  }

  if (is.null(group)) {
    p <- p + ggplot2::theme(axis.text.x = ggplot2::element_blank(),
                            axis.ticks.x = ggplot2::element_blank())
  }
  p
}

#' The five numbers of a boxplot, by the rule of [ggplot2::geom_boxplot()]
#'
#' The box runs between the quartiles of [stats::quantile()] and each whisker
#' reaches the furthest value within 1.5 interquartile ranges of the box, so
#' that every boxplot of the package draws the same box for the same data.
#' @param v A numeric vector without missing values.
#' @noRd
box_stats <- function(v) {
  q <- stats::quantile(v, c(0.25, 0.5, 0.75), names = FALSE)
  reach <- 1.5 * (q[3] - q[1])
  ends <- range(q, v[v >= q[1] - reach & v <= q[3] + reach])
  c(ends[1], q, ends[2])
}

#' Compare group means with confidence intervals
#'
#' An estimation-style plot of a numeric outcome across the levels of a grouping
#' variable: each group's mean with a confidence interval, drawn over the raw
#' (jittered) data. Because it shows both the estimate and its uncertainty, it
#' shows whether the groups differ more faithfully than a bar chart does.
#'
#' A group with a single observation has no degrees of freedom for a t-based
#' interval, so only its mean is drawn (no interval) and a warning is issued.
#'
#' @param data A data frame.
#' @param y The numeric outcome (string or unquoted name).
#' @param group The grouping variable (string or unquoted name). A numeric code
#'   counts as a group, but a numeric column with more than 20 distinct values
#'   is refused as continuous. Rows with a missing group are dropped with a
#'   message, and levels without rows are left out of the plot and its palette.
#' @param conf_level Confidence level for the intervals (t-based), a single
#'   number strictly between 0 and 1.
#' @param show_points Whether to draw the raw data behind the means.
#' @param point_alpha Transparency of the raw points.
#' @param differences If `TRUE`, append a lower panel showing the pairwise mean
#'   differences against a reference group, each with a bootstrap confidence
#'   interval, which turns the plot into a full estimation plot through
#'   [estimation_plot()]. The return value is then a 'patchwork' object.
#'   Defaults to `FALSE`, the plain group-means plot.
#' @param reference Reference group for the difference panel when
#'   `differences = TRUE`. Defaults to the first level of `group`. Ignored
#'   otherwise.
#' @param n_boot Number of bootstrap resamples for the difference intervals when
#'   `differences = TRUE`. Ignored otherwise.
#' @param palette Colours for the groups. Defaults to [depictr_palette()].
#' @param title,x_lab,y_lab Title and axis labels. `x_lab` is not drawn when
#'   `differences = TRUE`, since the estimation plot names its groups on the
#'   axis alone.
#'
#' @return A [ggplot2::ggplot] object, or a 'patchwork' object when
#'   `differences = TRUE`.
#' @export
#' @examples
#' group_comparison_plot(lexical_decision, RT, condition)
#' group_comparison_plot(crop_yield, yield, treatment)
#' # Append the pairwise mean-difference panel (an estimation plot):
#' set.seed(1)
#' group_comparison_plot(crop_yield, yield, treatment, differences = TRUE)
group_comparison_plot <- function(data, y, group, conf_level = 0.95,
                                  show_points = TRUE, point_alpha = 0.25,
                                  differences = FALSE, reference = NULL,
                                  n_boot = 5000, palette = NULL, title = NULL,
                                  x_lab = NULL, y_lab = NULL) {
  y <- resolve_var(data, rlang::enquo(y), "y")
  group <- resolve_var(data, rlang::enquo(group), "group")
  check_conf_level(conf_level)
  if (!is.numeric(data[[y]])) stop("`y` must be numeric.", call. = FALSE)

  prep <- prepare_group(data[!is.na(data[[y]]), , drop = FALSE], group,
                        palette)
  if (isTRUE(differences)) {
    # estimation_plot() draws both panels from the groups formed here, so a
    # missing or continuous group meets the same rule with the differences.
    return(estimation_plot(
      prep$data, y = !!y, group = !!group, reference = reference,
      conf_level = conf_level, n_boot = n_boot, show_points = show_points,
      point_alpha = point_alpha, palette = prep$palette, title = title,
      y_lab = y_lab
    ))
  }
  x_lab <- x_lab %||% group
  y_lab <- y_lab %||% y
  d <- prep$data
  groups <- prep$levels

  # Each element carries its summary row and, for a sparse group, its name --
  # read back below rather than accumulated with `<<-`.
  res <- lapply(groups, function(g) {
    v <- d[[y]][d[[group]] == g]
    nv <- length(v)
    m <- mean(v)
    if (nv < 2) {
      # A single observation has no degrees of freedom for a t interval
      # (qt(df = 0) is NaN), so draw the mean only and flag the group.
      return(list(row = data.frame(group = g, mean = m, lower = m, upper = m,
                                   stringsAsFactors = FALSE),
                 sparse = g))
    }
    se <- stats::sd(v) / sqrt(nv)
    tc <- stats::qt(1 - (1 - conf_level) / 2, df = nv - 1)
    list(row = data.frame(group = g, mean = m, lower = m - tc * se,
                          upper = m + tc * se, stringsAsFactors = FALSE),
        sparse = NULL)
  })
  summ <- do.call(rbind, lapply(res, `[[`, "row"))
  sparse <- unlist(lapply(res, `[[`, "sparse"))
  if (length(sparse)) {
    warning("No confidence interval drawn for group(s) with n < 2: ",
            paste(sparse, collapse = ", "), "; showing the mean only.",
            call. = FALSE)
  }
  summ$group <- factor(summ$group, levels = groups)

  p <- ggplot2::ggplot(summ, ggplot2::aes(x = .data$group, colour = .data$group))
  if (show_points) {
    p <- p + ggplot2::geom_jitter(
      data = d,
      ggplot2::aes(x = .data[[group]], y = .data[[y]], colour = .data[[group]]),
      width = 0.12, height = 0, alpha = point_alpha, size = 0.9, inherit.aes = FALSE
    )
  }
  p <- p +
    ggplot2::geom_pointrange(
      ggplot2::aes(y = .data$mean, ymin = .data$lower, ymax = .data$upper),
      linewidth = 0.8, size = 0.6
    ) +
    ggplot2::labs(x = x_lab, y = y_lab, title = title) +
    theme_depictr(grid = "y") +
    ggplot2::theme(legend.position = "none") +
    ggplot2::scale_colour_manual(values = prep$palette)
  p
}

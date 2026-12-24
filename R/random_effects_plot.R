# Random-effects caterpillar plot --------------------------------------------

#' Caterpillar plot of random effects
#'
#' Displays the conditional modes (BLUPs) of a mixed model's random effects as a
#' sorted point-and-interval plot, known as a caterpillar plot. It is the usual
#' way to inspect by-group departures from the average and to identify unusual
#' groups.
#' When the plot holds more than 30 distinct level names across all its panels,
#' the names and their tick marks are left off the y-axis, since they would
#' overlap. Add `ggplot2::theme(axis.text.y = ggplot2::element_text())` to
#' bring the names back.
#'
#' @param x Either a mixed model fitted with 'lme4' (`merMod`), or a data frame
#'   with one row per group level and columns such as `level` or `group` for
#'   the level, `estimate` for the estimate and either `conf.low` and
#'   `conf.high` or `std.error` for the interval. An
#'   optional `term` column facets the plot, and so does a `group` column beside
#'   `level` that names several grouping factors. A model may have several grouping
#'   factors and several terms per factor, correlated or not. The forms
#'   `(1 + x | g)`, `(1 + x || g)` and `(1 | g) + (0 + x | g)` are all drawn.
#'   The intervals are the conditional modes plus or minus the normal quantile
#'   times the conditional standard deviations that
#'   `lme4::ranef(condVar = TRUE)` reports. A model with one term in all is
#'   drawn in a single panel labelled 'Random effect', and otherwise each term
#'   has a panel labelled 'factor: term'.
#' @param conf_level Confidence level when intervals are derived from standard
#'   errors, a single number strictly between 0 and 1.
#' @param sort Whether to order the levels by their estimate.
#' @param point_colour Colour for the points and intervals.
#' @param title,x_lab Plot title and value-axis label.
#'
#' @return A [ggplot2::ggplot] object.
#' @export
#' @examples
#' # From a data frame of by-group estimates:
#' re <- data.frame(
#'   level = paste0("G", 1:10),
#'   estimate = sort(rnorm(10)),
#'   std.error = runif(10, 0.2, 0.5)
#' )
#' random_effects_plot(re)
#'
#' \donttest{
#' if (requireNamespace("lme4", quietly = TRUE)) {
#'   m <- lme4::lmer(RT ~ condition + (1 | participant), data = lexical_decision)
#'   random_effects_plot(m)
#' }
#' }
random_effects_plot <- function(x, conf_level = 0.95, sort = TRUE,
                                point_colour = depictr_brand(),
                                title = NULL, x_lab = "Random effect") {
  check_conf_level(conf_level)
  re <- if (is.data.frame(x)) ranef_from_df(x, conf_level) else
    ranef_from_model(x, conf_level)

  facets <- length(unique(re$facet)) > 1
  if (sort) {
    ord <- order(re$facet, re$estimate)
    re <- re[ord, , drop = FALSE]
  }
  n_labels <- length(unique(re$level))
  if (facets) {
    # A level factor shared across facets would freeze every panel in the first
    # panel's order, so each facet gets its own y keys: level pasted to facet
    # (the reorder_within pattern), with the plain labels restored on the axis.
    # A carriage return separates the parts because, unlike an underscore or
    # colon, it does not plausibly occur in a level or term name.
    key <- paste(re$level, re$facet, sep = "\r")
    re$level <- factor(key, levels = unique(key))
  } else {
    re$level <- factor(re$level, levels = unique(re$level))
  }

  p <- ggplot2::ggplot(re, ggplot2::aes(x = .data$estimate, y = .data$level)) +
    ggplot2::geom_vline(xintercept = 0, linetype = 2,
                        colour = depictr_reference()) +
    ggplot2::geom_errorbar(
      ggplot2::aes(xmin = .data$conf.low, xmax = .data$conf.high),
      orientation = "y", width = 0, linewidth = 0.6, colour = point_colour,
      na.rm = TRUE
    ) +
    ggplot2::geom_point(size = 1.6, colour = point_colour) +
    ggplot2::labs(x = x_lab, y = NULL, title = title) +
    theme_depictr(grid = "x")

  if (facets) {
    p <- p +
      ggplot2::facet_wrap(~ facet, scales = "free_y") +
      ggplot2::scale_y_discrete(labels = function(x) sub("\r.*$", "", x))
  }
  if (n_labels > 30) {
    p <- p + ggplot2::theme(axis.text.y = ggplot2::element_blank(),
                            axis.ticks.y = ggplot2::element_blank())
  }
  p
}

# ---- internal helpers ------------------------------------------------------

#' @noRd
ranef_from_df <- function(x, conf_level) {
  level_col <- intersect(c("level", "group", "grp", "id", "term_level"), names(x))
  est_col   <- intersect(c("estimate", "Estimate", "value", "mean"), names(x))
  if (!length(level_col) || !length(est_col)) {
    stop("A data frame needs a level column and an estimate column.",
         call. = FALSE)
  }
  out <- data.frame(
    level = as.character(x[[level_col[1]]]),
    estimate = as_number(x[[est_col[1]]]),
    stringsAsFactors = FALSE
  )
  low <- intersect(c("conf.low", "lower", "CI_2.5"), names(x))
  up  <- intersect(c("conf.high", "upper", "CI_97.5"), names(x))
  se  <- intersect(c("std.error", "se", "SE"), names(x))
  z <- stats::qnorm(1 - (1 - conf_level) / 2)
  if (length(low) && length(up)) {
    out$conf.low <- as_number(x[[low[1]]])
    out$conf.high <- as_number(x[[up[1]]])
  } else if (length(se)) {
    s <- as_number(x[[se[1]]])
    out$conf.low <- out$estimate - z * s
    out$conf.high <- out$estimate + z * s
  } else {
    out$conf.low <- NA_real_
    out$conf.high <- NA_real_
  }
  out$facet <- if ("term" %in% names(x)) as.character(x[["term"]]) else "Random effect"
  # Beside a level column, any of these names the grouping factor. Several
  # factors get panels of their own, titled as for a fitted model.
  factor_col <- setdiff(
    intersect(c("grpvar", if (level_col[1] == "level") c("group", "grp")),
              names(x)),
    level_col[1]
  )
  if (length(factor_col)) {
    g <- as.character(x[[factor_col[1]]])
    if (length(unique(g)) > 1) {
      out$facet <- if ("term" %in% names(x)) paste0(g, ": ", out$facet) else g
    }
  }
  again <- duplicated(out[c("facet", "level")])
  if (any(again)) {
    stop("The level '", out$level[again][1], "' appears more than once in the ",
         "panel '", out$facet[again][1], "'. Add a `term` column, or a `group` ",
         "column beside `level`, that tells its rows apart.", call. = FALSE)
  }
  out
}

#' @noRd
ranef_from_model <- function(model, conf_level) {
  ensure_installed("lme4", "to extract random effects from a mixed model")
  # The postVar attribute is a 3-d array only when all of a factor's terms form
  # one correlated block. For (1 + x || g) or split terms, it is a list of
  # arrays. lme4's data-frame method reads either form and returns each
  # conditional standard deviation (condsd) as the square root of the
  # postVar diagonal.
  re <- as.data.frame(lme4::ranef(model, condVar = TRUE))
  z <- stats::qnorm(1 - (1 - conf_level) / 2)
  facet <- paste0(as.character(re$grpvar), ": ", as.character(re$term))
  data.frame(
    level = as.character(re$grp),
    estimate = re$condval,
    conf.low = re$condval - z * re$condsd,
    conf.high = re$condval + z * re$condsd,
    facet = if (length(unique(facet)) > 1) facet else "Random effect",
    stringsAsFactors = FALSE
  )
}

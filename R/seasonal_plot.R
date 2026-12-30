# Seasonal-subseries (cycle) plot --------------------------------------------

#' Seasonal-subseries (cycle) plot
#'
#' Draws a seasonal-subseries plot, also called a cycle plot: the series is
#' split into one small panel per season, such as one panel per calendar month
#' for monthly data, and within each panel, the value is drawn across successive
#' cycles, such as years. A horizontal reference line in every panel marks that
#' season's mean. The plot shows the seasonal pattern (the differences between
#' panels) and the within-season trend over time (the slope inside each panel)
#' at the same time, which a single overlaid line cannot show.
#'
#' Two layouts are offered. With `style = "subseries"` (the default), the panels
#' are faceted side by side, each tracing one season across cycles: the classic
#' Cleveland cycle plot, matching `feasts::gg_subseries()`. With
#' `style = "season"`, every cycle is drawn as its own line over the seasons on
#' a shared axis (the seasonal-plot layout of `forecast::ggseasonplot()`), which
#' helps to spot an unusual year. The lines run from a mid blue for the
#' first cycle to a dark blue for the last, so they read in time order. Past
#' about six cycles, neighbouring cycles take colours too close to tell apart,
#' and the colours then show the order of the cycles more than which is which.
#' When individual cycles must be told apart, use `style = "subseries"`, where
#' each cycle keeps its own place on the axis of every panel, or plot fewer
#' cycles.
#'
#' @param x A `ts` object, or a numeric vector (then `frequency` is required),
#'   holding one series. A multivariate `ts` or a matrix with several columns
#'   is refused.
#' @param frequency Number of observations per period, such as 12 for monthly
#'   data. Taken from `x` when it is a `ts`. A frequency that is not a whole
#'   number, such as the 365.25 / 7 of weekly data, is rounded down to whole
#'   seasons, as [stats::stl()] rounds it, and a message says so. The seasons
#'   are then counted from the first observation.
#' @param style `"subseries"` for the faceted cycle plot (one panel per season)
#'   or `"season"` for one line per cycle across the seasons.
#' @param season_labels Optional character vector of length `frequency` giving
#'   the season labels of the panels or the axis, such as `month.abb`. Numbers
#'   and a factor are read as text, and labels may repeat. When `NULL` (the
#'   default), labels are inferred: month abbreviations for frequency 12,
#'   quarter labels for frequency 4 and the season index otherwise.
#' @param means Whether to draw the per-season mean reference line
#'   (`style = "subseries"` only).
#' @param point Whether to add points as well as the connecting line.
#' @param palette Colours used for the cycle lines when `style = "season"`.
#'   Defaults to a blue ramp from `#4a8fc0` through the brand blue to
#'   `#08315a`, whose palest colour has a contrast of 3.51:1 against white. The
#'   sequential ramp of [depictr_palette()] starts paler, at `#e6eff5`, which
#'   suits a fill but leaves a line close to invisible.
#' @param title,x_lab,y_lab Title and axis labels.
#'
#' @return A [ggplot2::ggplot] object.
#' @seealso [decompose_plot()], [timeseries_plot()]
#' @export
#' @examples
#' # Monthly air passengers: rising within-month trend, summer peak
#' seasonal_plot(AirPassengers)
#' seasonal_plot(AirPassengers, style = "season")
seasonal_plot <- function(x, frequency = NULL,
                          style = c("subseries", "season"),
                          season_labels = NULL, means = TRUE, point = TRUE,
                          palette = NULL, title = NULL, x_lab = NULL,
                          y_lab = NULL) {
  style <- match.arg(style)
  df <- ts_seasonal_frame(x, frequency, season_labels)
  freq <- attr(df, "frequency")
  y_lab <- y_lab %||% "Value"

  if (style == "subseries") {
    x_lab <- x_lab %||% "Cycle"
    p <- ggplot2::ggplot(
      df, ggplot2::aes(x = .data$cycle, y = .data$value)
    ) +
      ggplot2::geom_line(colour = depictr_brand(), linewidth = 0.6,
                         na.rm = TRUE)
    if (point) {
      p <- p + ggplot2::geom_point(colour = depictr_brand(), size = 1,
                                   na.rm = TRUE)
    }
    if (means) {
      season_means <- stats::aggregate(value ~ season, data = df,
                                       FUN = mean, na.rm = TRUE)
      p <- p + ggplot2::geom_hline(
        data = season_means,
        ggplot2::aes(yintercept = .data$value),
        colour = depictr_accent(), linewidth = 0.7
      )
    }
    p <- p +
      ggplot2::facet_wrap(
        ~ season, nrow = 1, strip.position = "bottom",
        labeller = ggplot2::as_labeller(
          stats::setNames(attr(df, "season_labels"), levels(df$season))
        )
      ) +
      ggplot2::scale_x_continuous(breaks = scales_pretty_int) +
      ggplot2::labs(x = x_lab, y = y_lab, title = title) +
      theme_depictr(grid = "y") +
      ggplot2::theme(
        panel.spacing.x = ggplot2::unit(2, "pt"),
        strip.placement = "outside"
      )
    return(p)
  }

  # style == "season": one line per cycle across the seasons
  x_lab <- x_lab %||% "Season"
  cycles <- levels(df$cycle_f)
  pal <- palette %||% cycle_palette(length(cycles))
  p <- ggplot2::ggplot(
    df, ggplot2::aes(x = .data$season_idx, y = .data$value,
                     colour = .data$cycle_f, group = .data$cycle_f)
  ) +
    ggplot2::geom_line(linewidth = 0.6, na.rm = TRUE)
  if (point) p <- p + ggplot2::geom_point(size = 1, na.rm = TRUE)
  p +
    ggplot2::scale_x_continuous(
      breaks = seq_len(freq), labels = attr(df, "season_labels")
    ) +
    # The cycles use a sequential (light-to-dark) ramp, so reverse the legend:
    # the darkest/most-recent cycle then sits at the top of the key, matching
    # how the later cycles usually sit highest in the plot.
    ggplot2::scale_colour_manual(
      values = pal, name = NULL,
      guide = ggplot2::guide_legend(reverse = TRUE)
    ) +
    ggplot2::labs(x = x_lab, y = y_lab, title = title) +
    theme_depictr(grid = "y")
}

# ---- internal helpers ------------------------------------------------------

#' Build a tidy season and cycle data frame from a ts-like input
#'
#' Returns one row per observation with columns `value`, `season` (factor with
#' `frequency` ordered levels), `season_idx` (1..frequency), `cycle` (numeric
#' cycle number, 1-based) and `cycle_f` (cycle as an ordered factor). Attributes
#' `frequency` and `season_labels` are attached.
#' @noRd
ts_seasonal_frame <- function(x, frequency = NULL, season_labels = NULL) {
  # cycle() of a multivariate ts covers one column, and its seasons would be
  # recycled over the others.
  x <- as_one_series(x)
  if (!stats::is.ts(x)) {
    if (is.null(frequency)) {
      stop("Supply `frequency` when `x` is not a ts object.", call. = FALSE)
    }
    x <- stats::ts(as.numeric(x), frequency = frequency)
  }
  if (round(stats::frequency(x), 4) < 2) {
    stop("A seasonal plot needs a seasonal series (frequency >= 2).",
         call. = FALSE)
  }
  x <- whole_frequency(x)
  freq <- stats::frequency(x)

  value <- as.numeric(x)
  n <- length(value)
  # cycle() gives the season position (1..freq) for each observation
  season_idx <- as.integer(stats::cycle(x))
  # 1-based cycle number: increments each time we wrap past the season period
  cycle_num <- cumsum(c(1L, as.integer(diff(season_idx) < 0)))

  # as_labeller() looks labels up in a character vector alone, so numbers and a
  # factor are read by their text.
  labs <- as.character(season_labels %||% default_season_labels(freq))
  if (length(labs) != freq) {
    stop("`season_labels` must have length equal to the frequency (", freq,
         ").", call. = FALSE)
  }

  # Labels that repeat, such as the initials of the months, cannot be the levels
  # of a factor, so the season numbers are, and the plot puts the labels on them.
  lev <- if (anyDuplicated(labs)) seq_len(freq) else labs

  df <- data.frame(
    value = value,
    season_idx = season_idx,
    season = factor(lev[season_idx], levels = lev),
    cycle = cycle_num,
    cycle_f = factor(cycle_num, levels = sort(unique(cycle_num)), ordered = TRUE),
    stringsAsFactors = FALSE
  )
  attr(df, "frequency") <- freq
  attr(df, "season_labels") <- labs
  df
}

#' A series at a whole frequency
#'
#' ts() takes a frequency within ts.eps of a whole number for that number, but a
#' ts whose tsp was set directly can still carry one such as 12.0000001. cycle()
#' would then count past the twelfth season, so the series is rebuilt at the
#' whole number, from the same start. The Python twin reads a period the same
#' way.
#'
#' cycle() numbers the seasons of a frequency such as 365.25 / 7 from 1 to 53, so
#' no set of labels can name them, and the periodic branch of stl() averages the
#' seasonal component over these numbers, which leaves a staircase in its place.
#' stl() takes the whole part of the frequency for its loess fits and counts its
#' seasons from the first observation, and so does the series returned here.
#' @param x A `ts` holding one series.
#' @return `x` itself when its frequency is whole, and otherwise a `ts` of the
#'   same values, which starts at 1 when the frequency was rounded down.
#' @noRd
whole_frequency <- function(x) {
  freq <- stats::frequency(x)
  nearest <- round(freq)
  if (freq == nearest) return(x)
  if (abs(freq - nearest) < getOption("ts.eps", 1e-5)) {
    return(stats::ts(as.numeric(x), start = stats::tsp(x)[1L],
                     frequency = nearest))
  }
  whole <- floor(freq)
  message("Frequency ", format(freq, digits = 7), " is not a whole number; ",
          "using ", whole, " seasons per cycle, as stl() does.")
  stats::ts(as.numeric(x), frequency = whole)
}

#' Default season labels for a given frequency
#' @noRd
default_season_labels <- function(freq) {
  # Only frequencies whose calendar position the `ts` start carries can be
  # named: stats::cycle() knows which month or quarter season 1 is. A plain
  # ts(x, frequency = 7) has no weekday information, so naming its seasons
  # Mon..Sun would be a guess; the season index is left for `season_labels`.
  if (freq == 12) return(month.abb)
  if (freq == 4) return(paste0("Q", 1:4))
  as.character(seq_len(freq))
}

#' Colours for the cycle lines of `style = "season"`, earliest first
#'
#' The sequential ramp of depictr_palette() without its palest anchor,
#' `#e6eff5`, which is 1.16:1 against white. That suits a fill, but a line drawn
#' in it is close to invisible. The ramp starts at the next anchor, `#4a8fc0`,
#' at 3.51:1, and each colour after it is darker. Every cycle line therefore
#' clears the 3:1 that WCAG 2.2 asks of a graphical object (success criterion
#' 1.4.11), however many cycles there are. The Python twin builds its ramp from
#' the same anchors.
#' @noRd
cycle_palette <- function(n) {
  grDevices::colorRampPalette(c("#4a8fc0", "#005b96", "#08315a"))(n)
}

#' Pretty integer breaks for a subseries x axis
#' @noRd
scales_pretty_int <- function(limits) {
  br <- pretty(limits)
  br[br == round(br) & br >= 1]
}

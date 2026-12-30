# Correlation heatmap --------------------------------------------------------

#' Plot a correlation matrix as a heatmap
#'
#' Computes the pairwise correlations between the numeric columns of a data
#' frame and displays them as a colour-coded heatmap, optionally annotated with
#' the correlation values.
#'
#' @param data A data frame.
#' @param cols Optional character vector of columns to include, each numeric or
#'   logical. Any other column, such as a factor or a date, is an error that
#'   names it. If `NULL`, all numeric columns are used.
#' @param method Correlation method: `"pearson"`, `"spearman"` or `"kendall"`.
#' @param use Missing-value handling passed to [stats::cor()].
#' @param show_values Whether to annotate each cell with its correlation, drawn
#'   in black or white, whichever has the higher contrast against the cell.
#' @param digits Number of decimal places for the annotations.
#' @param palette Length-3 vector of colours for the lowest, mid (zero) and
#'   highest correlations. Defaults to the endpoints and midpoint of the
#'   colourblind-aware [depictr_palette()] diverging ramp (negative
#'   correlations red, zero neutral, positive correlations brand blue).
#' @param reorder Whether to reorder the variables by hierarchical clustering of
#'   the correlation matrix (using \eqn{1 - r} as the distance), so that blocks
#'   of mutually correlated variables sit together and structure is easier to
#'   see. Defaults to `FALSE` (the order of `cols`). Skipped with a message if
#'   any correlation is undefined (`NA`).
#' @param title Plot title.
#'
#' @details Columns with zero variance, or constant up to rounding error, cannot
#' be correlated and are dropped with a message, so the warning
#' `"the standard deviation is zero"` from [stats::cor()] does not appear. If,
#' after dropping them, any cells still come out `NA`, such as those of two
#' variables that never co-occur under `"pairwise.complete.obs"`, those cells
#' are drawn in grey and labelled `n/a`, not left blank. So is any Pearson
#' correlation computed from a record with an infinite value. The rank methods,
#' `"spearman"` and `"kendall"`, place such a value above or below every other.
#'
#' @return A [ggplot2::ggplot] object.
#' @export
#' @examples
#' correlation_heatmap(wellbeing_survey)
#' correlation_heatmap(crop_yield, method = "spearman", show_values = FALSE)
#' # Cluster correlated variables together:
#' correlation_heatmap(wellbeing_survey, reorder = TRUE)
correlation_heatmap <- function(data, cols = NULL, method = "pearson",
                                    use = "pairwise.complete.obs",
                                    show_values = TRUE, digits = 2,
                                    palette = depictr_palette(
                                      5, "diverging")[c(1, 3, 5)],
                                    reorder = FALSE,
                                    title = NULL) {
  if (!is.data.frame(data)) stop("`data` must be a data frame.", call. = FALSE)
  if (is.null(cols)) {
    cols <- names(data)[vapply(data, is.numeric, logical(1))]
  } else {
    check_columns(data, cols)
    # cor() takes numbers and logicals only. A factor would fail in var() with
    # "Calling var(x) on a factor x is defunct", and a date in cor() itself.
    correlatable <- vapply(data[cols], function(v) {
      is.numeric(v) || is.logical(v)
    }, logical(1))
    if (!all(correlatable)) {
      stop("correlation_heatmap() needs numeric columns; these are not: ",
           paste(cols[!correlatable], collapse = ", "), ".", call. = FALSE)
    }
  }
  if (length(palette) != 3) {
    stop("`palette` must have exactly three colours.", call. = FALSE)
  }

  # Drop constant columns: cor() cannot define a correlation for them
  # and would otherwise emit a raw "standard deviation is zero" warning and
  # leave a band of unannotated NA cells.
  is_const <- constant_columns(data, cols)
  if (any(is_const)) {
    message("correlation_heatmap(): dropping zero-variance column(s): ",
            paste(cols[is_const], collapse = ", "), ".")
    cols <- cols[!is_const]
  }

  if (length(cols) < 2) {
    stop("Need at least two numeric columns to compute correlations.",
         call. = FALSE)
  }

  cm <- stats::cor(data[cols], use = use, method = method)

  # Optionally reorder variables so correlated blocks are adjacent. 1 - r is a
  # valid distance (small for strongly positively correlated pairs); clustering
  # needs a complete matrix, so skip if any correlation is undefined.
  if (isTRUE(reorder) && ncol(cm) > 2) {
    if (anyNA(cm)) {
      message("correlation_heatmap(): cannot reorder with undefined (NA) ",
              "correlations; keeping the original column order.")
    } else {
      ord <- stats::hclust(stats::as.dist(1 - cm))$order
      cm <- cm[ord, ord, drop = FALSE]
    }
  }
  vars <- colnames(cm)
  long <- data.frame(
    var1 = factor(rep(vars, times = length(vars)), levels = vars),
    var2 = factor(rep(vars, each = length(vars)), levels = rev(vars)),
    corr = as.vector(cm),
    stringsAsFactors = FALSE
  )

  # The colour of a cell whose correlation is undefined, which its label is
  # chosen against too.
  na_fill <- "grey85"
  p <- ggplot2::ggplot(
    long, ggplot2::aes(x = .data$var1, y = .data$var2, fill = .data$corr)
  ) +
    ggplot2::geom_tile(colour = "white", linewidth = 0.4) +
    ggplot2::scale_fill_gradient2(
      low = palette[1], mid = palette[2], high = palette[3],
      midpoint = 0, limits = c(-1, 1), name = "Correlation",
      na.value = na_fill
    ) +
    ggplot2::coord_fixed() +
    ggplot2::labs(x = NULL, y = NULL, title = title) +
    theme_depictr(grid = "none") +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 45, hjust = 1),
      panel.grid.major = ggplot2::element_blank()
    )

  if (show_values) {
    # Label undefined (NA) correlations distinctly rather than leaving blanks.
    long$label <- ifelse(
      is.na(long$corr), "n/a",
      formatC(long$corr, format = "f", digits = digits)
    )
    # Each label is black or white, whichever contrasts more with its cell as
    # scale_fill_gradient2() draws it. The scale places the correlation about
    # the midpoint 0 with scales::rescale_mid() and reads the colour off
    # scales::pal_div_gradient(), or paints the cell grey where the
    # correlation is undefined.
    tile_fill <- scales::pal_div_gradient(palette[1], palette[2], palette[3])(
      scales::rescale_mid(long$corr, to = c(0, 1), from = c(-1, 1), mid = 0)
    )
    tile_fill[is.na(tile_fill)] <- na_fill
    label_colour <- .legible_text_colour(tile_fill)
    p <- p + ggplot2::geom_text(
      data = long,
      ggplot2::aes(label = .data$label),
      size = 3,
      colour = label_colour
    )
  }
  p
}

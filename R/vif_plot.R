# Multicollinearity (VIF) plot -----------------------------------------------

#' Variance inflation factor plot
#'
#' Computes a variance inflation factor for each term in a model and shows them
#' as a bar chart, with a reference line at the usual rule of thumb
#' (`threshold`). High bars flag predictors whose coefficients are unstable
#' because they are collinear with the others. Values are computed with base R,
#' without the 'car' package.
#'
#' For single-degree-of-freedom terms, this is the ordinary VIF,
#' \eqn{1/(1-R^2)}. For terms that span several design-matrix columns
#' (multi-level factors, or spline or polynomial bases), the function reports
#' the generalised VIF of Fox and Monette (1992): with \eqn{R} the correlation
#' matrix of the coefficient
#' estimates other than the intercept, \eqn{R_{11}} the block for the term and
#' \eqn{R_{22}} the block for the remaining coefficients,
#' \deqn{\mathrm{GVIF} = \frac{\det(R_{11})\,\det(R_{22})}{\det(R)}.}
#' When every term has a single degree of freedom, the bars are the ordinary
#' VIFs, on a plain 'Variance inflation factor' axis with the reference line at
#' `threshold`. If any term spans several columns, the bars switch to the
#' comparable \eqn{\mathrm{GVIF}^{1/(2\,\mathrm{df})}} (which for a single-df
#' term equals \eqn{\sqrt{\mathrm{VIF}}}), and the reference line moves to
#' \eqn{\sqrt{\mathrm{threshold}}} accordingly. The x-axis is kept tight to the
#' data: when every bar is well below the threshold, the caption reports the
#' line, which is then not drawn.
#'
#' The correlations come from the fit's unscaled coefficient covariance, so a
#' `glm` or a weighted `lm` is measured with the weights of its fit, and the
#' values agree with those of `car::vif()`. For an unweighted `lm` with an
#' intercept, they are the values the formula gives with \eqn{R} the
#' correlation matrix of the predictor columns, as Fox and Monette state it. A
#' model with aliased coefficients has no VIF and is refused, with the terms
#' they belong to named. A model without an intercept warns, as `car::vif()`
#' does, because its VIFs then come from columns that are not centred.
#'
#' @param model A fitted `lm` or `glm` model with at least two predictors.
#' @param threshold Reference value for the ordinary VIF, drawn as a line. For
#'   models with multi-column terms, it is shown on the
#'   \eqn{\mathrm{GVIF}^{1/(2\,\mathrm{df})}} scale as
#'   \eqn{\sqrt{\mathrm{threshold}}}.
#' @param palette Length-2 colours encoding terms below and above the threshold.
#'   Defaults to the colourblind-safe [depictr_palette()] pair (blue and
#'   orange).
#' @param title Plot title.
#'
#' @return A [ggplot2::ggplot] object.
#' @references
#' \insertRef{fox1992}{depictr}
#' @export
#' @examples
#' # Two deliberately collinear predictors: soil moisture is largely driven by
#' # rainfall, so both carry an inflated VIF (around 6, above the line at 5)
#' # while fertiliser stays near 1.
#' set.seed(1)
#' d <- crop_yield
#' d$soil_moisture <- 0.05 * d$rainfall + rnorm(nrow(d), sd = 2)
#' vif_plot(lm(yield ~ rainfall + soil_moisture + fertiliser, data = d))
#'
#' # A factor with more than two levels gets a single generalised VIF per term,
#' # and the axis switches to GVIF^(1/(2 df))
#' fit2 <- lm(life_satisfaction ~ stress + sleep_hours + region,
#'            data = wellbeing_survey)
#' vif_plot(fit2)
vif_plot <- function(model, threshold = 5,
                     palette = depictr_palette(2), title = NULL) {
  if (!inherits(model, "lm")) {
    stop("`model` must be an 'lm' or 'glm' object.", call. = FALSE)
  }

  res <- gvif_terms(model)
  multi <- any(res$df > 1)

  # Single-degree-of-freedom terms are shown as the ordinary VIF on a plain
  # "Variance inflation factor" axis, with the reference line at the actual
  # `threshold` -- so a bar at 1 against a line at 5 reads honestly. Multi-df
  # terms have no scalar VIF, so the comparable GVIF^(1/(2*df)) is plotted and
  # the line sits at the square root of the VIF threshold (Fox & Monette).
  if (multi) {
    value <- res$gvif_adj
    line_main <- sqrt(threshold)
    x_lab <- expression(GVIF^{1 / (2 * df)})
  } else {
    value <- res$gvif
    line_main <- threshold
    x_lab <- "Variance inflation factor"
  }

  df <- data.frame(term = res$term, vif = value, stringsAsFactors = FALSE)
  df <- df[order(df$vif), , drop = FALSE]
  df$term <- factor(df$term, levels = df$term)
  df$flag <- factor(ifelse(df$vif >= line_main, "above", "below"),
                    levels = c("below", "above"))

  # Key only the levels the model actually produced. Keying both regardless
  # gives a well-behaved model a second swatch for a category nothing was
  # assigned to, which draws as a blank patch beside its label.
  all_labels <- c(below = paste0("VIF < ", format(threshold)),
                  above = paste0("VIF >= ", format(threshold)))
  present <- levels(df$flag)[levels(df$flag) %in% as.character(df$flag)]

  # Scale the axis to the data so the bars stay prominent. Draw the single
  # threshold line when it falls within that range; when every value is
  # comfortably below it, note it in the caption rather than stranding a line in
  # a wide empty band (which is both wasteful and hard to read).
  upper <- max(df$vif) * 1.5
  lab_main <- paste0("VIF = ", format(threshold))

  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$vif, y = .data$term,
                                        fill = .data$flag)) +
    ggplot2::geom_col(width = 0.7)
  caption <- NULL
  if (line_main <= upper) {
    p <- p +
      ggplot2::geom_vline(xintercept = line_main, linetype = 1,
                          colour = "grey40") +
      ggplot2::annotate("text", x = line_main, y = Inf, vjust = 1.3,
                        hjust = -0.08, label = lab_main, colour = "grey40",
                        size = 3, fontface = "italic")
  } else {
    caption <- paste0("Threshold ", lab_main,
                      " is off the axis (every value is well below it).")
  }

  p +
    ggplot2::scale_fill_manual(
      name = NULL,
      values = c(below = palette[1], above = palette[2]),
      breaks = present,
      labels = unname(all_labels[present]),
      drop = FALSE
    ) +
    ggplot2::scale_x_continuous(limits = c(0, upper),
                                expand = ggplot2::expansion(mult = c(0, 0.02))) +
    ggplot2::labs(x = x_lab, y = NULL, title = title, caption = caption) +
    theme_depictr(grid = "x") +
    ggplot2::theme(legend.position = "top", legend.justification = "right")
}

# ---- internal helpers ------------------------------------------------------

#' Generalised variance inflation factors, one per model term
#'
#' Groups the coefficients belonging to each model term and returns the
#' Fox-Monette generalised VIF together with the adjusted value
#' `GVIF^(1/(2*df))` that puts every term on a common scale. Single-df terms
#' reduce to the ordinary VIF. The Python twin's `_gvif_terms()` is a port.
#' @return A data frame with columns `term`, `df`, `gvif` and `gvif_adj`.
#' @noRd
gvif_terms <- function(model) {
  assign <- attr(stats::model.matrix(model), "assign")
  term_labels <- attr(stats::terms(model), "term.labels")

  # lm() and glm() leave an aliased coefficient NA. It has no variance of its
  # own, so its term has no VIF, and car::vif() refuses such a model too.
  aliased <- is.na(stats::coef(model))
  if (is.matrix(aliased)) aliased <- rowSums(aliased) > 0
  if (any(aliased)) {
    vif_aliased_error(c("(Intercept)", term_labels)[unique(assign[aliased]) + 1])
  }

  # Drop the intercept (assign == 0); it is not a predictor.
  keep <- assign != 0
  assign <- assign[keep]
  if (length(assign) < 2) {
    stop("VIF needs at least two predictor columns.", call. = FALSE)
  }
  # Without an intercept, the coefficients' covariance is built from
  # uncentred columns, which makes predictors far from zero look collinear
  # with each other. car::vif() gives a warning for the same reason.
  if (all(keep)) {
    warning("`model` has no intercept, so the VIFs come from uncentred ",
            "columns and can be inflated by the predictors' means.",
            call. = FALSE)
  }

  # The GVIF compares the confidence region of a term's coefficients with the
  # one they would have if their columns were uncorrelated with the rest. R is
  # therefore the correlation matrix of the coefficient estimates, as in
  # car::vif(). For an unweighted lm with an intercept, this gives the same
  # values as the correlations of the predictor columns. Only the estimates'
  # covariance, however, reflects the weights of a weighted lm or of a glm's
  # fit. The unscaled covariance, (X'WX)^-1, is read from the fit's QR
  # decomposition, as summary.lm() and summary.glm() read it. vcov() scales it
  # by the dispersion, which cancels in the correlations, and warns when a
  # model fits its data exactly. Without aliasing, the QR is unpivoted, in
  # coef() order.
  qr_fit <- qr(model)
  rank <- seq_len(qr_fit$rank)
  V <- chol2inv(qr_fit$qr[rank, rank, drop = FALSE])
  R <- stats::cov2cor(V[keep, keep, drop = FALSE])
  detR <- det(R)
  terms_present <- sort(unique(assign))

  rows <- lapply(terms_present, function(t) {
    cols <- which(assign == t)
    others <- which(assign != t)
    dfi <- length(cols)
    # GVIF = det(R[term]) * det(R[others]) / det(R). For a single column
    # det(R[term]) = 1, so this is the usual 1/(1-R^2_j).
    gvif <- det(R[cols, cols, drop = FALSE]) *
      det(R[others, others, drop = FALSE]) / detR
    data.frame(
      term = paste(strip_backticks(split_interaction(term_labels[t])),
                   collapse = ":"),
      df = dfi,
      gvif = gvif,
      gvif_adj = gvif^(1 / (2 * dfi)),
      stringsAsFactors = FALSE
    )
  })
  res <- do.call(rbind, rows)

  # A GVIF is at least 1 whenever the coefficients' covariance has full rank.
  # A value that is not finite or not positive means rounding has left it
  # singular, which is aliasing by another route.
  bad <- !is.finite(res$gvif) | res$gvif <= 0
  if (any(bad)) vif_aliased_error(res$term[bad])
  res
}

#' Refuse a VIF for aliased coefficients, naming the terms they belong to
#'
#' The Python twin raises the same sentence.
#' @noRd
vif_aliased_error <- function(terms) {
  stop("VIF is undefined when coefficients are aliased: ",
       paste(terms, collapse = ", "),
       ". Drop the redundant term(s) and refit.", call. = FALSE)
}

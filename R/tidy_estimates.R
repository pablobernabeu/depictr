# Standardise model output into one tidy table ------------------------------

#' Extract a tidy table of estimates
#'
#' `tidy_estimates()` turns the output of a model (or an existing data frame of
#' results) into a single standardised table with the columns `term`,
#' `estimate`, `std.error`, `conf.low` and `conf.high`. [coefficient_plot()] and
#' [compare_models()] build on it, and it is useful on its own.
#'
#' Methods are provided for `lm`, `glm` and `merMod` (mixed models fitted with
#' 'lme4') objects, and for data frames. For any other model class, the function
#' falls back to [broom::tidy()] when the 'broom' package is installed.
#'
#' The fallback leaves out, with a message, the rows that are no coefficients.
#' These are the thresholds of an ordinal model fitted with `MASS::polr()`,
#' `ordinal::clm()` or `ordinal::clmm()`, with any nominal effects, which shift
#' single thresholds, and every parameter of a `betareg::betareg()` fit outside
#' the model of the mean, such as the precision `(phi)`. The scale coefficients
#' of a `clm()` fit stay and are named as such, as in `scale: stress`. In a model
#' with several outcomes, each term follows the name of its outcome, as in
#' `virginica: Sepal.Width`. Where [broom::tidy()] returns several components for
#' a model of another class, the terms of the first keep their names, and those
#' of a later one follow its name, as in `zi: (Intercept)`.
#'
#' Confidence intervals are Wald intervals, estimate +/- multiplier * standard
#' error, with the multiplier the model's own tests use. An `lm` object gets
#' the t interval of [stats::confint()]. For a class built on `lm` whose
#' [stats::confint()] method does not cover every coefficient, such as that of
#' 'segmented', which gives the breakpoints alone, the same t interval is
#' computed from the standard errors. A `glm` whose dispersion is estimated
#' (Gaussian, Gamma, inverse Gaussian and quasi families) gets t on the
#' residual degrees of freedom, since [stats::summary.glm()] then tests with
#' t. One whose dispersion is fixed (binomial, Poisson and `MASS::glm.nb()`)
#' gets z. The choice is read from the column the summary reports, `t value` or
#' `z value`. At 12 residual degrees of freedom, the t interval is about
#' 11% wider than the z interval, and at 100 about 1% wider. A `merMod` fit
#' gets z, since 'lme4' gives no degrees of freedom. Supply
#' a data frame with your own intervals (for example profiled or posterior
#' intervals) to override this.
#'
#' A data frame is read by column name, taking for each quantity the first of
#' these names that it holds. The term comes from `term`, `parameter`,
#' `Parameter`, `predictor`, `variable`, `fixed_effect` or `rowname`, otherwise
#' from the row names. The estimate comes from `estimate`, `Estimate`,
#' `frequentist_estimate`, `coef`, `mean` or `value`, and a data frame without
#' one is refused. The standard error comes from `std.error`, `Std. Error`,
#' `std_error`, `SE` or `se`. The limits come from `conf.low`, `CI_2.5`,
#' `2.5 %`, `lower`, `ci_low`, `Q2.5`, `lwr` or `l-95% CI` and from
#' `conf.high`, `CI_97.5`, `97.5 %`, `upper`, `ci_high`, `Q97.5`, `upr` or
#' `u-95% CI`. A row that holds both limits keeps them as they stand. A row
#' that lacks either limit but has a standard error gets both from it, as a z
#' interval at `conf_level`. Other columns are dropped.
#'
#' @param x A fitted model or a data frame of results (see Details for the
#'   columns read).
#' @param conf_level Confidence (or credible) level for the interval, a single
#'   number strictly between 0 and 1.
#' @param exponentiate Whether to exponentiate the estimates and interval
#'   limits, which turns log-odds into odds ratios and log rates into rate
#'   ratios. The `std.error` column stays on the link scale, as in
#'   [broom::tidy()]. A data frame is read as estimates on the link scale.
#'   Defaults to `FALSE`.
#' @param ... Passed to methods, and to [broom::tidy()] in the fallback. The
#'   `merMod` method also accepts `effects`, which supports only `"fixed"`.
#'
#' @return A data frame with one row per term and the columns `term`,
#'   `estimate`, `std.error`, `conf.low` and `conf.high`.
#' @export
#' @examples
#' fit <- lm(yield ~ rainfall + fertiliser + treatment, data = crop_yield)
#' tidy_estimates(fit)
#'
#' # Odds ratios from a logistic regression:
#' gfit <- glm(accuracy ~ word_frequency + condition,
#'             data = lexical_decision, family = binomial)
#' tidy_estimates(gfit, exponentiate = TRUE)
#'
#' # A data frame of pre-computed estimates is standardised, not re-fitted:
#' df <- data.frame(
#'   parameter = c("a", "b"),
#'   Estimate = c(0.2, -0.4),
#'   "2.5 %" = c(0.1, -0.6),
#'   "97.5 %" = c(0.3, -0.2),
#'   check.names = FALSE
#' )
#' tidy_estimates(df)
tidy_estimates <- function(x, conf_level = 0.95, exponentiate = FALSE, ...) {
  check_conf_level(conf_level)
  UseMethod("tidy_estimates")
}

#' @export
tidy_estimates.data.frame <- function(x, conf_level = 0.95,
                                      exponentiate = FALSE, ...) {
  check_exponentiate(exponentiate)
  pick <- function(cands) {
    hit <- intersect(cands, names(x))
    if (length(hit)) hit[1] else NA_character_
  }
  term_col  <- pick(c("term", "parameter", "Parameter", "predictor",
                      "variable", "fixed_effect", "rowname"))
  est_col   <- pick(c("estimate", "Estimate", "frequentist_estimate",
                      "coef", "mean", "value"))
  se_col    <- pick(c("std.error", "Std. Error", "std_error", "SE", "se"))
  low_col   <- pick(interval_low_columns)
  high_col  <- pick(interval_high_columns)

  if (is.na(est_col)) {
    stop("Could not find an estimate column in the data frame. Expected one ",
         "of 'estimate', 'Estimate', 'coef', 'mean' or 'value'.", call. = FALSE)
  }
  term <- if (!is.na(term_col)) as.character(x[[term_col]]) else rownames(x)
  if (is.null(term)) term <- as.character(seq_len(nrow(x)))

  out <- data.frame(
    term      = term,
    estimate  = as_number(x[[est_col]]),
    std.error = if (!is.na(se_col)) as_number(x[[se_col]]) else NA_real_,
    conf.low  = if (!is.na(low_col)) as_number(x[[low_col]]) else NA_real_,
    conf.high = if (!is.na(high_col)) as_number(x[[high_col]]) else NA_real_,
    stringsAsFactors = FALSE
  )
  out <- fill_ci(out, conf_level)
  exponentiate_estimates(out, exponentiate)
}

#' @export
tidy_estimates.lm <- function(x, conf_level = 0.95, exponentiate = FALSE, ...) {
  check_exponentiate(exponentiate)
  # summary() of an aov is its analysis-of-variance table. The object is an lm
  # all the same, whose summary holds the coefficients.
  if (inherits(x, "aov")) class(x) <- "lm"
  co <- coefficient_table(x)
  # A robust fit such as MASS::rlm() has no residual degrees of freedom, for
  # which confint() gives NA limits.
  df <- stats::df.residual(x)
  ci <- if (length(df) == 1 && is.finite(df)) {
    lm_ci(x, co, df, conf_level)
  } else {
    wald_ci(co[, 1], co[, 2], conf_level)
  }
  exponentiate_estimates(build_estimates(rownames(co), co[, 1], co[, 2], ci),
                         exponentiate)
}

#' @export
tidy_estimates.glm <- function(x, conf_level = 0.95, exponentiate = FALSE, ...) {
  check_exponentiate(exponentiate)
  co <- coefficient_table(x)
  est <- co[, 1]
  se  <- co[, 2]
  mult <- glm_multiplier(x, conf_level, co)
  ci  <- cbind(est - mult * se, est + mult * se)
  exponentiate_estimates(build_estimates(rownames(co), est, se, ci),
                         exponentiate)
}

#' @export
tidy_estimates.merMod <- function(x, conf_level = 0.95, exponentiate = FALSE,
                                  effects = "fixed", ...) {
  check_exponentiate(exponentiate)
  effects <- match.arg(effects, "fixed")
  ensure_installed("lme4", "to tidy mixed-model ('merMod') objects")
  est <- lme4::fixef(x)
  se  <- sqrt(diag(as.matrix(stats::vcov(x))))
  se  <- se[names(est)]
  ci  <- wald_ci(est, se, conf_level)
  exponentiate_estimates(build_estimates(names(est), est, se, ci), exponentiate)
}

#' @export
tidy_estimates.default <- function(x, conf_level = 0.95, exponentiate = FALSE,
                                   ...) {
  check_exponentiate(exponentiate)
  # The gam part of an mgcv::gamm() fit has the class 'gam' alone.
  if (inherits(x, "gam")) {
    return(tidy_estimates.glm(x, conf_level = conf_level,
                              exponentiate = exponentiate, ...))
  }
  if (requireNamespace("broom", quietly = TRUE)) {
    # broom tidies on the link scale here, and the data-frame method
    # exponentiates, so every class follows the same rule.
    td <- as.data.frame(broom::tidy(x, conf.int = TRUE,
                                    conf.level = conf_level, ...))
    td <- name_model_parts(drop_auxiliary_rows(td, x), x)
    return(tidy_estimates.data.frame(td, conf_level = conf_level,
                                     exponentiate = exponentiate))
  }
  stop("Don't know how to tidy an object of class <",
       paste(class(x), collapse = "/"),
       ">. Install the 'broom' package, or pass a data frame of estimates.",
       call. = FALSE)
}

# ---- internal helpers ------------------------------------------------------

#' Drop the rows of a broom table that are no coefficients
#'
#' The thresholds of an ordinal model and the precision of a beta regression do
#' not say how the outcome as a whole moves with a predictor, and the Python
#' twin leaves out the same rows. broom marks the thresholds differently from
#' class to class. In a polr() fit, their `coef.type` is 'scale'. In a clm() or
#' clmm() fit, it is 'intercept', which also covers the nominal effects, and
#' 'scale' marks the coefficients of the scale model, which stay. The first
#' `component` of a betareg() fit is the model of the mean.
#' @param td The data frame broom::tidy() returned for `x`.
#' @param x The fitted model.
#' @noRd
drop_auxiliary_rows <- function(td, x) {
  auxiliary <- rep(FALSE, nrow(td))
  term <- td[["term"]]
  type <- td[["coef.type"]]
  component <- td[["component"]]
  if (inherits(x, c("polr", "clm", "clmm")) && !is.null(type)) {
    auxiliary <- type %in% if (inherits(x, "polr")) "scale" else "intercept"
    what <- "threshold(s) of an ordinal model"
  } else if (inherits(x, "betareg") && !is.null(component)) {
    auxiliary <- !component %in% component[1]
    what <- "parameter(s) of a beta regression outside the model of the mean"
    # A predictor can be in both models, so the message names the component.
    term <- paste0(component, ": ", term)
  }
  if (any(auxiliary)) {
    message(sum(auxiliary), " ", what, " were dropped: ",
            paste(term[auxiliary], collapse = ", "), ".")
  }
  td[!auxiliary, , drop = FALSE]
}

#' Tell apart the terms that a model repeats across outcomes or components
#'
#' broom names the outcome or the component in a column of its own. No outcome
#' comes before the others, so each term takes the name of its outcome. The
#' first component is the main model, whose terms keep their names, so that they
#' share a row with those of other models in compare_models() and answer to the
#' same `labels`. The scale model of a clm() fit is such a later component, which
#' broom marks in `coef.type` instead.
#' @param td A data frame from broom::tidy().
#' @param x The fitted model.
#' @noRd
name_model_parts <- function(td, x) {
  if (!"term" %in% names(td)) return(td)
  component <- td[["component"]]
  outcome <- intersect(c("y.level", "response"), names(td))
  outcome <- Filter(function(p) length(unique(td[[p]])) > 1, outcome)
  if (length(outcome)) {
    td$term <- paste0(td[[outcome[1]]], ": ", td$term)
  } else if (inherits(x, c("clm", "clmm"))) {
    scale <- td[["coef.type"]] %in% "scale"
    # broom adds the limits by term name, so a predictor of both models has the
    # location coefficient's limits beside its scale coefficient. Without them,
    # that row gets its own from its standard error, as the other scale rows do.
    limits <- intersect(c("conf.low", "conf.high"), names(td))
    td[scale & td$term %in% td$term[!scale], limits] <- NA_real_
    td$term[scale] <- paste0("scale: ", td$term[scale])
  } else if (!is.null(component)) {
    later <- !component %in% component[1]
    td$term[later] <- paste0(component[later], ": ", td$term[later])
  }
  td
}

#' The t intervals of an lm, one row per row of its coefficient table
#'
#' A class built on lm can have a confint() method for something else, such as
#' the breakpoints of a 'segmented' fit. The limits then come from the
#' coefficient table, by the formula of confint() for a plain lm. The warnings
#' of such a method are about limits that are not shown, so they are silenced,
#' and a method that fails counts as one that covers no coefficient.
#' @param x The fitted model.
#' @param co Its coefficient table.
#' @param df Its residual degrees of freedom.
#' @noRd
lm_ci <- function(x, co, df, conf_level) {
  ci <- tryCatch(suppressWarnings(stats::confint(x, level = conf_level)),
                 error = function(e) NULL)
  if (is.matrix(ci) && ncol(ci) == 2 && all(rownames(co) %in% rownames(ci))) {
    return(ci[rownames(co), , drop = FALSE])
  }
  half <- stats::qt(1 - (1 - conf_level) / 2, df) * co[, 2]
  cbind(co[, 1] - half, co[, 1] + half)
}

#' The coefficient table of an lm or glm, one row per estimated coefficient
#'
#' Drops the aliased coefficients of a rank-deficient fit with a message, as
#' summary() leaves them out. Classes that inherit from lm or glm may summarise
#' something else, so a summary without such a table is refused. The parametric
#' terms of an 'mgcv' fit are read from its own table.
#' @noRd
coefficient_table <- function(x) {
  if (inherits(x, "gam")) return(summary(x)$p.table)
  co <- tryCatch(stats::coef(summary(x)), error = function(e) NULL)
  estimated <- stats::coef(x)
  if (!is.matrix(co) || ncol(co) < 2 || is.matrix(estimated) ||
      nrow(co) != sum(!is.na(estimated))) {
    stop("Cannot read one table of coefficients from an object of class <",
         paste(class(x), collapse = "/"),
         ">. Pass a data frame of estimates instead.", call. = FALSE)
  }
  aliased <- setdiff(names(estimated), rownames(co))
  if (length(aliased)) {
    message(length(aliased), " aliased term(s) in a rank-deficient fit were ",
            "dropped: ", paste(aliased, collapse = ", "), ".")
  }
  co
}

#' Which terms are intercepts, under any of the names a source gives them
#'
#' A model with several outcomes has one for each, such as
#' `postgraduate: (Intercept)`.
#' @noRd
is_intercept_term <- function(term) {
  term %in% c("(Intercept)", "Intercept", "b_Intercept") |
    grepl(": (Intercept)", term, fixed = TRUE)
}

#' A column of a results table as numbers
#'
#' as.numeric() would give the level codes of a factor.
#' @noRd
as_number <- function(v) {
  as.numeric(if (is.factor(v)) as.character(v) else v)
}

# The columns the data-frame method reads as the lower and upper interval
# limits, in order of preference.
interval_low_columns <- c("conf.low", "CI_2.5", "2.5 %", "lower", "ci_low",
                          "Q2.5", "lwr", "l-95% CI")
interval_high_columns <- c("conf.high", "CI_97.5", "97.5 %", "upper",
                           "ci_high", "Q97.5", "upr", "u-95% CI")

#' Does a table of estimates hold interval limits of its own?
#'
#' Such limits are drawn as they stand, at whatever level they were computed.
#' Without them, the data-frame method fills the limits in from the standard
#' errors at `conf_level` as z-based Wald intervals (see `fill_ci()`), whatever
#' model produced the table.
#' @noRd
holds_intervals <- function(x) {
  is.data.frame(x) && any(interval_low_columns %in% names(x)) &&
    any(interval_high_columns %in% names(x))
}

#' @noRd
wald_ci <- function(est, se, conf_level) {
  z <- stats::qnorm(1 - (1 - conf_level) / 2)
  cbind(est - z * se, est + z * se)
}

#' The interval multiplier a glm's own tests imply
#'
#' summary.glm() tests with t on the residual degrees of freedom when the
#' dispersion is estimated and with z when it is fixed. The choice is read
#' from the summary's third column, "t value" or "z value", and not from a
#' list of families. MASS::glm.nb() has a negative binomial family whose
#' summary fixes the dispersion at 1 and so reports z, which a family list
#' would miss. Shared by tidy_estimates.glm() and model_predict_grid(), so a
#' coefficient's interval and a prediction band follow one rule.
#' @param co The coefficient table of `summary(x)`, when the caller has it.
#' @noRd
glm_multiplier <- function(x, conf_level, co = stats::coef(summary(x))) {
  p <- 1 - (1 - conf_level) / 2
  df <- stats::df.residual(x)
  if (identical(colnames(co)[3], "t value") && length(df) == 1 &&
      is.finite(df) && df > 0) {
    stats::qt(p, df)
  } else {
    stats::qnorm(p)
  }
}

#' Refuse an `exponentiate` that is not a single TRUE or FALSE
#' @noRd
check_exponentiate <- function(exponentiate) {
  if (!is.logical(exponentiate) || length(exponentiate) != 1 ||
      is.na(exponentiate)) {
    stop("`exponentiate` must be TRUE or FALSE.", call. = FALSE)
  }
  invisible(exponentiate)
}

#' Exponentiate the estimates and interval limits of a tidy table
#'
#' The standard error stays on the link scale, as broom::tidy() leaves it,
#' since the exponentiated interval is not estimate +/- multiplier * SE.
#' @noRd
exponentiate_estimates <- function(est, exponentiate = TRUE) {
  if (!exponentiate) return(est)
  for (col in intersect(c("estimate", "conf.low", "conf.high"), names(est))) {
    est[[col]] <- exp(est[[col]])
  }
  est
}

#' @noRd
build_estimates <- function(term, est, se, ci) {
  out <- data.frame(
    term      = as.character(term),
    estimate  = as.numeric(est),
    std.error = as.numeric(se),
    conf.low  = as.numeric(ci[, 1]),
    conf.high = as.numeric(ci[, 2]),
    stringsAsFactors = FALSE
  )
  rownames(out) <- NULL
  out
}

#' Fill in missing confidence limits from the standard error, as z intervals
#' @noRd
fill_ci <- function(out, conf_level) {
  need <- is.na(out$conf.low) | is.na(out$conf.high)
  have_se <- !is.na(out$std.error)
  do_fill <- need & have_se
  if (any(do_fill)) {
    ci <- wald_ci(out$estimate[do_fill], out$std.error[do_fill], conf_level)
    out$conf.low[do_fill]  <- ci[, 1]
    out$conf.high[do_fill] <- ci[, 2]
  }
  out
}

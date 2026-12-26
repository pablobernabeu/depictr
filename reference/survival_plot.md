# Kaplan-Meier survival plot

Draws Kaplan-Meier survival curves, optionally by group, with stepwise
confidence limits and censoring marks. The Kaplan-Meier estimate and its
Greenwood standard error are computed with base R, so no modelling
package is required. A `survfit` object from the 'survival' package is
also accepted.

## Usage

``` r
survival_plot(
  time,
  status = NULL,
  group = NULL,
  conf_level = 0.95,
  censor_marks = TRUE,
  risk_table = FALSE,
  median_line = FALSE,
  logrank = FALSE,
  risk_breaks = NULL,
  palette = NULL,
  legend_inside = FALSE,
  title = NULL,
  x_lab = "Time",
  y_lab = "Survival probability",
  conf_type = c("log-log", "log", "plain")
)
```

## Arguments

- time:

  A numeric vector of follow-up times, a data frame with `time`,
  `status` and optional `group` columns, or a `survfit` object. Every
  time must be finite. A missing or infinite time is an error, since
  dropping it would change the number at risk without notice.

- status:

  Event indicator: a vector, or a column name when `time` is a data
  frame (by default its `status` or `event` column). Either the 0/1
  convention (`0` = censored, `1` = event) or the
  [`survival::Surv()`](https://rdrr.io/pkg/survival/man/Surv.html) 1/2
  convention (`1` = censored, `2` = event) is accepted, read over all
  groups together. Logical values are also allowed. Other codings raise
  an error, among them a code that is not a whole number and a factor or
  character indicator, whose values do not say which one is the event.
  Observations whose status is missing are dropped with a message, since
  they record neither an event nor a censoring.

- group:

  Optional grouping variable: a vector, or a column name when `time` is
  a data frame (by default its `group`, `strata` or `arm` column, if
  any). Observations whose group is missing are dropped with a message,
  since they belong to no arm.

- conf_level:

  Confidence level for the limits, a single number strictly between 0
  and 1 (`NA` to omit them). For a `survfit` object, the limits are
  recomputed at this level, even for one made with `conf.type = "none"`,
  since it keeps its standard errors. An object that stores no standard
  errors, or whose lower limits follow `conf.lower = "peto"` or
  `"modified"`, keeps the limits it holds, with a warning when they are
  not the ones asked for.

- censor_marks:

  Whether to mark censoring times with a `+`.

- risk_table:

  Whether to add a number-at-risk table beneath the curves (composed
  with 'patchwork'). Defaults to `FALSE`.

- median_line:

  Whether to draw dashed guides to each group's median survival time and
  label it. Defaults to `FALSE`.

- logrank:

  Whether to add a log-rank test of the group difference as a subtitle
  (two or more groups only). Defaults to `FALSE`.

- risk_breaks:

  Optional numeric vector of times at which to report the number at
  risk. Defaults to the curve's x-axis breaks.

- palette:

  Colours for the groups, matched by name when the vector is named after
  them and otherwise in order. Defaults to
  [`depictr_palette()`](https://pablobernabeu.github.io/depictr/reference/depictr_palette.md).

- legend_inside:

  When `TRUE` and there are several groups, the group legend is drawn
  inside the panel, over a translucent background, in the bottom-left
  corner, which a decreasing survival curve always leaves empty.
  Otherwise, it is drawn in a right-hand margin. Defaults to `FALSE`.

- title, x_lab, y_lab:

  Title and axis labels.

- conf_type:

  The scale on which the confidence limits are built: `"log-log"` (the
  default), `"log"` or `"plain"`, as set out under Details.

## Value

A [ggplot2::ggplot](https://ggplot2.tidyverse.org/reference/ggplot.html)
object or, when `risk_table = TRUE`, a 'patchwork' object stacking the
curves above the risk table.

## Details

The confidence limits are pointwise. By default, they are built on the
log-log scale, as \\S^{\exp(\pm z \sigma / \log S)}\\, where \\\sigma\\
is the Greenwood standard error of \\\log S\\. These limits stay between
0 and 1, and in small samples they cover better than the untransformed
limits \\S \pm z S \sigma\\ (Borgan & Liestøl, 1990).
`conf_type = "plain"` draws the untransformed limits, clipped to that
range, and `conf_type = "log"` draws \\S \exp(\pm z \sigma)\\, capped at
1, as
[`survival::survfit()`](https://rdrr.io/pkg/survival/man/survfit.html)
does by default. The limits are 1 while the estimate is 1, and where a
curve falls to 0, they keep the values of the step before. The limits of
a `survfit` object are recomputed from its standard errors at
`conf_level` and `conf_type`, so they equal those that `survfit()` gives
with the same `conf.int` and `conf.type` (`conf_level` names the objects
that keep their own).

For publication-ready figures, the plot offers the three annotations of
a Kaplan-Meier display in the style of the 'survminer' package, each
behind its own argument and off by default:

- `risk_table = TRUE` adds a number-at-risk table, a small panel
  composed beneath the curves with 'patchwork' that gives the number of
  subjects still at risk in each group at the x-axis breaks.

- `median_line = TRUE` draws median-survival guides, dashed reference
  lines from the 0.5 survival level down to each group's median survival
  time, with the median value labelled. The median is the time at which
  the curve falls below 0.5. Where the curve stays at 0.5 until a later
  drop, or until its last time, the median is the midpoint of that
  stretch, as in
  [`survival::quantile.survfit()`](https://rdrr.io/pkg/survival/man/quantile.survfit.html).
  A group whose curve never reaches 0.5 has no estimable median and is
  skipped.

- `logrank = TRUE` adds a log-rank test for two or more groups, with the
  chi-squared statistic and its p-value as a subtitle. For vector or
  data-frame input,
  [`survival::survdiff()`](https://rdrr.io/pkg/survival/man/survdiff.html)
  computes it when the 'survival' package is installed. For a `survfit`
  object, which keeps only its risk and event tables, or without
  'survival', an equivalent base-R log-rank test is computed from the
  per-group risk and event tables.

## References

Kaplan EL, Meier P (1958). “Nonparametric estimation from incomplete
observations.” *Journal of the American Statistical Association*,
**53**(282), 457–481.
[doi:10.1080/01621459.1958.10501452](https://doi.org/10.1080/01621459.1958.10501452)
.

Greenwood M (1926). *A report on the natural duration of cancer*, volume
33 of *Reports on Public Health and Medical Subjects*. His Majesty's
Stationery Office, London.

Borgan Ø, Liestøl K (1990). “A note on confidence intervals and bands
for the survival function based on transformations.” *Scandinavian
Journal of Statistics*, **17**(1), 35–41.

Mantel N (1966). “Evaluation of survival data and two new rank order
statistics arising in its consideration.” *Cancer Chemotherapy Reports*,
**50**(3), 163–170.

## Examples

``` r
set.seed(1)
n <- 200
grp <- sample(c("control", "treated"), n, replace = TRUE)
time <- rexp(n, rate = ifelse(grp == "treated", 0.05, 0.1))
cens <- runif(n, 0, 30)
obs  <- pmin(time, cens)
event <- as.integer(time <= cens)
survival_plot(obs, event, group = grp, title = "Survival by treatment")


# survminer-style figure: risk table, median guides and a log-rank test
data(clinical_trial)
survival_plot(clinical_trial$time, clinical_trial$event,
              group = clinical_trial$arm, risk_table = TRUE,
              median_line = TRUE, logrank = TRUE,
              x_lab = "Months", title = "Overall survival")
```

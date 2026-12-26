# Classification metrics versus decision threshold

Sweeps the decision threshold across the full range of scores and plots
the chosen classification metrics, any of sensitivity (recall),
specificity, precision and F1, as colour-coded curves. It complements
the ROC and precision-recall curves when choosing an operating point: it
shows directly how each metric changes as the cut-off moves and, by
default, marks the Youden's J and maximum-F1 thresholds.

## Usage

``` r
threshold_plot(
  x,
  score = NULL,
  metrics = c("sensitivity", "specificity", "precision", "f1"),
  mark = c("youden", "f1"),
  title = NULL
)
```

## Arguments

- x:

  A binomial `glm`, or the vector of observed outcomes (0 and 1, logical
  or a two-level factor with the positive class second). When the prior
  weights of a `glm` are whole numbers, each row counts as that many
  cases.

- score:

  When `x` is an outcome vector, the matching scores or predicted
  probabilities.

- metrics:

  Which metrics to draw: any subset of `"sensitivity"`, `"specificity"`,
  `"precision"` and `"f1"`. `"recall"` is accepted as an alias for
  `"sensitivity"`.

- mark:

  Which optimal operating points to mark with a vertical line: any
  subset of `"youden"` (max sensitivity + specificity - 1), drawn
  dashed, and `"f1"` (max F1), drawn dotted. Use `character(0)` or
  `NULL` to mark none.

- title:

  Plot title.

## Value

A [ggplot2::ggplot](https://ggplot2.tidyverse.org/reference/ggplot.html)
object. The Youden and max-F1 thresholds are stored in
`attr(plot, "thresholds")`.

## Details

At threshold \\t\\, a case is predicted positive when its score is \\\ge
t\\. The metrics are evaluated at every distinct score, the points at
which the confusion matrix can change, so the curves are exact step
functions and not a coarse grid. Between two adjacent scores, each
metric keeps its value at the upper one, so each step changes at a score
and runs flat below it.

## Examples

``` r
gfit <- glm(accuracy ~ word_frequency + RT + condition,
            data = lexical_decision, family = binomial)
threshold_plot(gfit)


# The trade-off between sensitivity and specificity only, without markers.
threshold_plot(gfit, metrics = c("sensitivity", "specificity"),
               mark = NULL)
```

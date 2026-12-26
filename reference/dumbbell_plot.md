# Dumbbell plot

Compares a numeric value between exactly two groups across a set of
categories: for each category, the two group values are drawn as points
joined by a segment, so the size and direction of the gap can be read at
a glance. It is a clearer alternative to paired or grouped bars for
comparisons of before and after, two conditions or two periods.

## Usage

``` r
dumbbell_plot(
  data,
  category,
  value,
  group,
  sort = c("gap", "value", "none"),
  point_size = 3,
  palette = NULL,
  legend_inside = FALSE,
  title = NULL,
  x_lab = NULL,
  y_lab = NULL
)
```

## Arguments

- data:

  A data frame.

- category:

  The categorical axis (string or unquoted name), with one row of the
  plot per level.

- value:

  The numeric value to compare (string or unquoted name).

- group:

  The two-level grouping variable whose levels are the two ends of each
  dumbbell (string or unquoted name).

- sort:

  How to order the categories up the axis: `"gap"` (by the signed
  difference between the two groups, the default), `"value"` (by the
  second group's value) or `"none"` (the data's own order: the order of
  the levels when `category` is a factor, and otherwise the order in
  which the categories first appear).

- point_size:

  Size of the end points.

- palette:

  Length-2 colours for the two groups. Defaults to
  [`depictr_palette()`](https://pablobernabeu.github.io/depictr/reference/depictr_palette.md).

- legend_inside:

  When `TRUE`, draw the two-group legend inside the panel, in the
  top-right corner, over a translucent background, instead of in a
  right-hand margin. Check that it covers no dumbbell: the default gap
  sort puts the category with the largest signed difference (the second
  level of `group` minus the first) at the top. Defaults to `FALSE`.

- title, x_lab, y_lab:

  Plot title and axis labels.

## Value

A [ggplot2::ggplot](https://ggplot2.tidyverse.org/reference/ggplot.html)
object.

## Details

When a category has several rows per group, the values are averaged.
Rows with a missing category, value or group are dropped. A category
with a value in only one of the groups has no gap to show, so it is left
out, with a message.

## Examples

``` r
wb <- wellbeing_survey
wb$age_group <- ifelse(wb$age < median(wb$age), "younger", "older")
dumbbell_plot(wb, region, life_satisfaction, age_group)
```

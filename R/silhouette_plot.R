# Silhouette plot and cluster-quality diagnostics ----------------------------

#' Silhouette plot
#'
#' Draws a silhouette plot for a clustering: one horizontal bar per observation,
#' grouped and sorted within cluster, with the average silhouette width shown
#' per cluster and overall. The silhouette width \eqn{s(i)} compares how close
#' an observation is to its own cluster against the nearest other cluster, and
#' lies in \eqn{[-1, 1]}. Higher is better, and a negative width suggests that
#' the point may belong to another cluster. It is a standard internal measure of
#' cluster quality.
#'
#' The widths are computed with [cluster::silhouette()] when the 'cluster'
#' package is installed, and otherwise with an equivalent base-R implementation,
#' so the function works with no extra dependency.
#'
#' @param data A data frame, a numeric matrix or a [stats::dist] object.
#' @param clusters A vector of cluster assignments, one per observation (per row
#'   of `data`, or matching the objects in a `dist`). Required.
#' @param cols When `data` is a data frame, the numeric columns to use (by
#'   default, all numeric columns).
#' @param scale Whether to scale variables to unit variance before computing the
#'   distances (ignored when `data` is a `dist`).
#' @param distance Distance measure passed to [stats::dist()] (ignored when
#'   `data` is already a `dist`).
#' @param palette Colours for the clusters. Defaults to [depictr_palette()].
#' @param title Plot title.
#'
#' @return A [ggplot2::ggplot] object. The per-observation silhouette table is
#'   attached as the attribute `"silhouette"` and the average width as
#'   `"avg_width"`. The table's `cluster` and `neighbor` columns carry the
#'   assignments passed in `clusters`, as does each band label.
#' @references
#' \insertRef{rousseeuw1987}{depictr}
#' @export
#' @examples
#' cl <- kmeans(scale(crop_yield[c("rainfall", "fertiliser", "soil_ph",
#'                                 "yield")]), 3)$cluster
#' silhouette_plot(crop_yield, cl,
#'                 cols = c("rainfall", "fertiliser", "soil_ph", "yield"))
silhouette_plot <- function(data, clusters, cols = NULL, scale = TRUE,
                            distance = "euclidean", palette = NULL,
                            title = NULL) {
  if (missing(clusters) || is.null(clusters)) {
    stop("`clusters` must be supplied (one assignment per observation).",
         call. = FALSE)
  }
  prep <- sil_prepare(data, clusters, cols, scale, distance)
  sil <- silhouette_widths(prep$clusters, prep$dist)

  if (nrow(sil) == 0L) {
    stop("Silhouette widths need at least two clusters.", call. = FALSE)
  }

  # Order: by cluster, then by descending width within cluster, and assign a
  # plotting index so bars stack neatly within each cluster block.
  sil <- sil[order(sil$cluster, -sil$sil_width), , drop = FALSE]
  sil$cluster <- factor(prep$levels[sil$cluster], levels = prep$levels)
  sil$neighbor <- factor(prep$levels[sil$neighbor], levels = prep$levels)
  sil$index <- seq_len(nrow(sil))

  avg_by_cluster <- tapply(sil$sil_width, sil$cluster, mean)
  avg_width <- mean(sil$sil_width)
  pal <- palette %||% depictr_palette(nlevels(sil$cluster))

  # Cluster annotation: place the label at the middle of each cluster block,
  # left-anchored just to the right of zero (post-flip, this reads horizontally
  # inside the band) so it is always fully on-panel rather than clipped off the
  # left edge. A semi-transparent white box keeps it legible over the bars.
  y_pos <- max(0.04, 0.04 * max(sil$sil_width, na.rm = TRUE))
  ann <- do.call(rbind, lapply(levels(sil$cluster), function(g) {
    rows <- sil[sil$cluster == g, , drop = FALSE]
    data.frame(
      cluster = g,
      index = mean(rows$index),
      label = sprintf("%s  (n=%d, avg=%.2f)", g, nrow(rows),
                      avg_by_cluster[[match(g, levels(sil$cluster))]]),
      stringsAsFactors = FALSE
    )
  }))
  overall_ann <- data.frame(
    index = max(sil$index), sil_width = avg_width,
    label = sprintf("overall avg = %.2f", avg_width),
    stringsAsFactors = FALSE
  )

  p <- ggplot2::ggplot(
    sil,
    ggplot2::aes(x = .data$index, y = .data$sil_width, fill = .data$cluster)
  ) +
    ggplot2::geom_col(width = 1) +
    ggplot2::geom_hline(yintercept = avg_width, linetype = 2,
                        colour = "grey30") +
    rlang::exec(
      ggplot2::geom_label,
      data = ann,
      ggplot2::aes(x = .data$index, y = y_pos, label = .data$label),
      inherit.aes = FALSE, hjust = 0, size = 3, colour = "grey15",
      fill = grDevices::adjustcolor("white", alpha.f = 0.75),
      label.padding = ggplot2::unit(0.12, "lines"), !!!label_border_none()
    ) +
    rlang::exec(
      ggplot2::geom_label,
      data = overall_ann,
      ggplot2::aes(x = .data$index, y = .data$sil_width, label = .data$label),
      inherit.aes = FALSE, hjust = 0.5, vjust = -0.2, size = 3,
      colour = "grey30",
      fill = grDevices::adjustcolor("white", alpha.f = 0.75),
      label.padding = ggplot2::unit(0.12, "lines"), !!!label_border_none()
    ) +
    # The per-band labels already name each cluster (with its n and mean width),
    # so a separate colour legend would be redundant.
    ggplot2::scale_fill_manual(values = pal, guide = "none") +
    ggplot2::coord_flip(clip = "off") +
    ggplot2::labs(
      x = NULL, y = "Silhouette width",
      title = title %||% "Silhouette plot"
    ) +
    theme_depictr(grid = "x") +
    ggplot2::theme(axis.text.y = ggplot2::element_blank(),
                   axis.ticks.y = ggplot2::element_blank())

  attr(p, "silhouette") <- sil[c("cluster", "neighbor", "sil_width")]
  attr(p, "avg_width") <- avg_width
  p
}

#' Suggest a number of clusters
#'
#' Computes a cluster-quality diagnostic across a range of `k` and draws the
#' diagnostic curve, with the suggested `k` highlighted. Three criteria are
#' available: the average silhouette width (maximised), the elbow of the total
#' within-cluster sum of squares (the candidate farthest from the straight line
#' joining the first and last points of the curve) and the gap statistic (the
#' smallest `k` whose gap is within one standard error of the next, by the
#' heuristic of Tibshirani et al., 2001).
#'
#' Only the gap statistic can conclude that the data hold no clusters, by
#' suggesting `k = 1`, and only when the search starts at 1, as it does by
#' default. Both ends of the curve lie on the line the elbow is measured from,
#' so among three or more candidates the elbow is never the last, and it is the
#' first only when the curve is a straight line. A range therefore has to
#' extend one step beyond any `k` the elbow should be able to choose.
#'
#' The k-means fits take random starts, and the gap statistic draws `B` uniform
#' reference data sets, all from the session's random-number stream, so call
#' `set.seed()` first for a reproducible suggestion.
#'
#' @param data A data frame or numeric matrix.
#' @param k_range Integer vector of candidate cluster counts to evaluate. The
#'   default, `NULL`, searches `1:8` for `"gap"` and `"wss"` and `2:8` for
#'   `"silhouette"`. Candidates the chosen criterion cannot evaluate are skipped
#'   with a message naming them: `k = 1` under `"silhouette"` (a lone cluster
#'   has no neighbouring cluster to compare against, so the width is undefined)
#'   and any `k` at or above the number of observations under every criterion.
#' @param method Diagnostic: `"silhouette"`, `"wss"` (within sum of squares
#'   elbow) or `"gap"`.
#' @param cols When `data` is a data frame, the numeric columns to use.
#' @param scale Whether to scale variables to unit variance first. Columns with
#'   zero variance, or constant up to rounding error, cannot be scaled and are
#'   dropped with a message, as in [correlation_heatmap()].
#' @param nstart Number of random starts for [stats::kmeans()].
#' @param B Number of reference bootstrap samples for the gap statistic.
#' @param title Plot title.
#'
#' @return A [ggplot2::ggplot] object showing the diagnostic value against `k`,
#'   with the suggested `k` marked and named in the subtitle. The underlying
#'   computation is attached as attributes: `attr(p, "k_table")` (a data frame
#'   with one row per `k`), `attr(p, "suggested")` (the chosen `k`) and
#'   `attr(p, "method")`.
#' @references
#' \insertRef{rousseeuw1987}{depictr}
#'
#' \insertRef{tibshirani2001}{depictr}
#' @export
#' @examples
#' p <- k_diagnostic(crop_yield, k_range = 2:6,
#'                   cols = c("rainfall", "fertiliser", "soil_ph", "yield"))
#' attr(p, "suggested")
k_diagnostic <- function(data, k_range = NULL,
                         method = c("silhouette", "wss", "gap"),
                         cols = NULL, scale = TRUE, nstart = 10, B = 50,
                         title = NULL) {
  kd <- k_diagnostic_data(data, k_range = k_range, method = method,
                          cols = cols, scale = scale, nstart = nstart, B = B)
  tab <- kd$table
  # The y-variable is the second column of the table (the criterion that varies
  # with k); the first column is always `k`.
  y_var <- setdiff(names(tab), "k")[1]
  y_lab <- switch(kd$method,
                  silhouette = "Average silhouette width",
                  wss = "Within-cluster sum of squares",
                  gap = "Gap statistic")
  best <- tab[tab$k == kd$suggested, , drop = FALSE]

  p <- ggplot2::ggplot(tab, ggplot2::aes(x = .data$k, y = .data[[y_var]])) +
    ggplot2::geom_vline(xintercept = kd$suggested, linetype = 2,
                        colour = depictr_reference()) +
    ggplot2::geom_line(colour = depictr_brand(), linewidth = 0.7) +
    ggplot2::geom_point(colour = depictr_brand(), size = 2)

  if (kd$method == "gap" && "se" %in% names(tab)) {
    p <- p + ggplot2::geom_errorbar(
      ggplot2::aes(ymin = .data[[y_var]] - .data$se,
                   ymax = .data[[y_var]] + .data$se),
      width = 0.15, colour = depictr_brand()
    )
  }

  p <- p +
    ggplot2::geom_point(data = best, ggplot2::aes(x = .data$k,
                                                  y = .data[[y_var]]),
                        colour = depictr_accent(), size = 4) +
    ggplot2::scale_x_continuous(breaks = tab$k) +
    ggplot2::labs(
      x = "Number of clusters (k)", y = y_lab,
      title = title %||% "Cluster-number diagnostic",
      subtitle = sprintf("k = %d suggested by %s diagnostic",
                         kd$suggested, kd$method)
    ) +
    theme_depictr(grid = "y")

  attr(p, "k_table") <- kd$table
  attr(p, "suggested") <- kd$suggested
  attr(p, "method") <- kd$method
  p
}

#' Cluster-number diagnostic computation
#'
#' The numeric engine behind [k_diagnostic()]: evaluates the chosen criterion
#' across `k_range` and returns the tidy table, suggested `k` and method as a
#' list, without building a plot. Used internally by [k_diagnostic()] and
#' [cluster_plot()].
#'
#' @inheritParams k_diagnostic
#' @return A list with elements `table` (a data frame with one row per `k`),
#'   `suggested` (the chosen `k`) and `method`.
#' @noRd
k_diagnostic_data <- function(data, k_range = NULL,
                              method = c("silhouette", "wss", "gap"),
                              cols = NULL, scale = TRUE, nstart = 10, B = 50) {
  method <- match.arg(method)
  X <- numeric_matrix(data, cols, scale)
  # The silhouette width compares each point with its nearest *other* cluster,
  # so it is undefined at k = 1; wss and gap both define a k = 1 baseline. A k
  # at or above the number of observations leaves no clustering to evaluate.
  # Say which candidates went, rather than quietly narrowing the search.
  k_min <- if (method == "silhouette") 2L else 1L
  # The default search starts where the criterion is defined. A gap search
  # that starts at 2 cannot return k = 1, and so finds clusters in noise.
  if (is.null(k_range)) k_range <- k_min:8L
  requested <- sort(unique(as.integer(k_range)))
  k_range <- requested[requested >= k_min & requested < nrow(X)]
  dropped <- setdiff(requested, k_range)
  if (length(dropped)) {
    message("k_diagnostic(): skipping k = ", paste(dropped, collapse = ", "),
            " (not evaluable for the ", method, " criterion).")
  }
  if (length(k_range) < 2) {
    stop("`k_range` must contain at least two feasible values of k.",
         call. = FALSE)
  }

  if (method == "wss") {
    wss <- vapply(k_range, function(k) {
      if (k == 1) sum(scale(X, scale = FALSE)^2)
      else sum(stats::kmeans(X, centers = k, nstart = nstart)$withinss)
    }, numeric(1))
    tab <- data.frame(k = k_range, wss = wss)
    suggested <- elbow_k(k_range, wss)
    return(list(table = tab, suggested = suggested, method = method))
  }

  if (method == "silhouette") {
    kk <- k_range
    d <- stats::dist(X)
    avg <- vapply(kk, function(k) {
      cl <- stats::kmeans(X, centers = k, nstart = nstart)$cluster
      attr(silhouette_widths(cl, d), "avg_width")
    }, numeric(1))
    tab <- data.frame(k = kk, avg_silhouette = avg)
    suggested <- kk[which.max(avg)]
    return(list(table = tab, suggested = suggested, method = method))
  }

  # Gap statistic (Tibshirani, Walther & Hastie, 2001)
  gap_out <- gap_statistic(X, k_range, nstart = nstart, B = B)
  list(table = gap_out$table, suggested = gap_out$suggested, method = method)
}

# ---- internal helpers ------------------------------------------------------

#' Coerce flexible input to a scaled numeric matrix
#' @noRd
numeric_matrix <- function(data, cols, scale) {
  if (inherits(data, "dist")) {
    stop("This diagnostic needs the raw data, not a `dist` object.",
         call. = FALSE)
  }
  if (is.data.frame(data)) {
    if (is.null(cols)) {
      cols <- names(data)[vapply(data, is.numeric, logical(1))]
    } else {
      check_columns(data, cols)
    }
    if (length(cols) < 1) stop("Need at least one numeric column.", call. = FALSE)
    mat <- as.matrix(data[stats::complete.cases(data[cols]), cols, drop = FALSE])
  } else if (is.matrix(data) && is.numeric(data)) {
    mat <- data[stats::complete.cases(data), , drop = FALSE]
  } else {
    stop("`data` must be a data frame or a numeric matrix.", call. = FALSE)
  }
  if (scale) {
    mat <- drop_constant_matrix_columns(mat, "k_diagnostic")
    if (!ncol(mat)) {
      stop("Need at least one numeric column with non-zero variance.",
           call. = FALSE)
    }
    mat <- scale(mat)
  }
  mat
}

#' Build the (clusters, dist) pair needed for silhouette widths
#' @noRd
sil_prepare <- function(data, clusters, cols, scale, distance) {
  if (inherits(data, "dist")) {
    n <- attr(data, "Size")
    if (length(clusters) != n) {
      stop("`clusters` must have one entry per object in the `dist`.",
           call. = FALSE)
    }
    f <- droplevels(as.factor(clusters))
    return(list(clusters = as.integer(f), levels = levels(f), dist = data))
  }
  if (is.data.frame(data)) {
    if (is.null(cols)) {
      cols <- names(data)[vapply(data, is.numeric, logical(1))]
    } else {
      check_columns(data, cols)
    }
    # `clusters` is defined per row of `data`; validate against the full row
    # count *before* dropping incomplete rows, since subsetting a too-short
    # vector with a logical index pads it with NA instead of failing.
    if (length(clusters) != nrow(data)) {
      stop("`clusters` must have one entry per row of `data`.", call. = FALSE)
    }
    cc <- stats::complete.cases(data[cols])
    mat <- as.matrix(data[cc, cols, drop = FALSE])
    cl <- clusters[cc]
  } else if (is.matrix(data) && is.numeric(data)) {
    if (length(clusters) != nrow(data)) {
      stop("`clusters` must have one entry per row of `data`.", call. = FALSE)
    }
    cc <- stats::complete.cases(data)
    mat <- data[cc, , drop = FALSE]
    cl <- clusters[cc]
  } else {
    stop("`data` must be a data frame, numeric matrix or `dist` object.",
         call. = FALSE)
  }
  if (scale) {
    mat <- drop_constant_matrix_columns(mat, "silhouette_plot")
    if (!ncol(mat)) {
      stop("Need at least one numeric column with non-zero variance.",
           call. = FALSE)
    }
    mat <- scale(mat)
  }
  f <- droplevels(as.factor(cl))
  # The widths are computed on integer codes, but the bands and the attached
  # table must carry the caller's own labels, so keep the levels here.
  list(clusters = as.integer(f), levels = levels(f),
       dist = stats::dist(mat, method = distance))
}

#' Silhouette widths, via cluster::silhouette or a base-R fallback
#'
#' Returns a data frame with columns `cluster`, `neighbor` and `sil_width`, one
#' row per observation, plus an `avg_width` attribute. With fewer than two
#' distinct clusters, the result has zero rows.
#' @noRd
silhouette_widths <- function(clusters, dist) {
  clusters <- as.integer(as.factor(clusters))
  if (length(unique(clusters)) < 2L) {
    out <- data.frame(cluster = integer(0), neighbor = integer(0),
                      sil_width = numeric(0))
    attr(out, "avg_width") <- NA_real_
    return(out)
  }

  if (requireNamespace("cluster", quietly = TRUE)) {
    sil <- cluster::silhouette(clusters, dist)
    m <- as.matrix(sil)  # columns: cluster, neighbor, sil_width
    out <- data.frame(cluster = m[, "cluster"],
                      neighbor = m[, "neighbor"],
                      sil_width = m[, "sil_width"])
    attr(out, "avg_width") <- mean(out$sil_width)
    return(out)
  }

  base_silhouette(clusters, dist)
}

#' Base-R silhouette computation (Rousseeuw, 1987)
#'
#' For each observation i, a(i) is the mean distance to the other members of its
#' own cluster, and b(i) is the minimum, over other clusters, of the mean distance
#' to that cluster's members. The silhouette is (b - a) / max(a, b), and is 0 for
#' singleton clusters.
#' @noRd
base_silhouette <- function(clusters, dist) {
  D <- as.matrix(dist)
  n <- length(clusters)
  cl_levels <- sort(unique(clusters))
  members <- lapply(cl_levels, function(g) which(clusters == g))
  names(members) <- as.character(cl_levels)

  sil_width <- numeric(n)
  neighbor <- integer(n)
  for (i in seq_len(n)) {
    own <- clusters[i]
    own_idx <- members[[as.character(own)]]
    own_others <- setdiff(own_idx, i)
    if (length(own_others) == 0L) {
      # Singleton cluster: silhouette defined as 0.
      sil_width[i] <- 0
      others <- setdiff(cl_levels, own)
      neighbor[i] <- if (length(others)) others[1] else own
      next
    }
    a_i <- mean(D[i, own_others])
    other_means <- vapply(setdiff(cl_levels, own), function(g) {
      mean(D[i, members[[as.character(g)]]])
    }, numeric(1))
    b_i <- min(other_means)
    neighbor[i] <- setdiff(cl_levels, own)[which.min(other_means)]
    denom <- max(a_i, b_i)
    sil_width[i] <- if (denom == 0) 0 else (b_i - a_i) / denom
  }

  out <- data.frame(cluster = clusters, neighbor = neighbor,
                    sil_width = sil_width)
  attr(out, "avg_width") <- mean(sil_width)
  out
}

#' Pick the elbow of a within-SS curve by maximum distance to the chord
#'
#' Connects the first and last (k, wss) points with a straight line and returns
#' the k whose point is farthest from that chord, on either side, a common,
#' parameter-free 'elbow' heuristic (the Kneedle idea). Both endpoints lie on
#' the chord, so with three or more candidates neither can be returned unless
#' every point lies on the chord, when the first is.
#' @noRd
elbow_k <- function(k, wss) {
  if (length(k) < 3) return(k[which.max(-diff(c(wss, wss[length(wss)])))])
  x <- as.numeric(k)
  y <- as.numeric(wss)
  x1 <- x[1]; y1 <- y[1]
  x2 <- x[length(x)]; y2 <- y[length(y)]
  # Perpendicular distance from each point to the chord (x1,y1)-(x2,y2).
  num <- abs((y2 - y1) * x - (x2 - x1) * y + x2 * y1 - y2 * x1)
  den <- sqrt((y2 - y1)^2 + (x2 - x1)^2)
  d <- num / den
  k[which.max(d)]
}

#' Gap statistic with a uniform reference distribution
#' @noRd
gap_statistic <- function(X, kk, nstart = 10, B = 50) {
  log_wk <- function(mat, k) {
    if (k == 1) {
      log(sum(scale(mat, scale = FALSE)^2))
    } else {
      log(sum(stats::kmeans(mat, centers = k, nstart = nstart)$withinss))
    }
  }
  obs <- vapply(kk, function(k) log_wk(X, k), numeric(1))

  mins <- apply(X, 2, min)
  maxs <- apply(X, 2, max)
  n <- nrow(X); p <- ncol(X)
  ref <- matrix(0, nrow = B, ncol = length(kk))
  for (b in seq_len(B)) {
    Xb <- matrix(stats::runif(n * p), nrow = n, ncol = p)
    Xb <- sweep(sweep(Xb, 2, maxs - mins, "*"), 2, mins, "+")
    ref[b, ] <- vapply(kk, function(k) log_wk(Xb, k), numeric(1))
  }
  ref_mean <- colMeans(ref)
  gap <- ref_mean - obs
  sdk <- apply(ref, 2, stats::sd)
  sk <- sdk * sqrt(1 + 1 / B)

  # Smallest k such that gap(k) >= gap(k+1) - s(k+1).
  suggested <- kk[length(kk)]
  for (i in seq_len(length(kk) - 1L)) {
    if (gap[i] >= gap[i + 1] - sk[i + 1]) {
      suggested <- kk[i]
      break
    }
  }
  tab <- data.frame(k = kk, logW = obs, E_logW = ref_mean, gap = gap, se = sk)
  list(table = tab, suggested = suggested)
}

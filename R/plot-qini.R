#' Plot the Qini curve
#'
#' Plots a Qini curve from [qini_curve()]: the gain from treating the units
#' with the highest estimated effects, as the share treated grows. A curve
#' well above the dashed line of a random ranking means the estimates rank
#' units well. With data grouped by model, each model gets its own line.
#'
#' @param object A Qini curve from [qini_curve()].
#' @param type What the y-axis shows: `"qini"` (default), the gain per unit on
#'   the whole list from treating the top group (the Qini curve), or
#'   `"average"`, the average effect among the units in the top group (the
#'   gain divided by the share). The average falls from the top units' effect
#'   to the overall effect as the share grows.
#' @param ntiles `NULL` (default) draws the line through every point of the
#'   curve (one per distinct estimate). A whole number draws it through the
#'   points at every `1 / ntiles` of the units only, e.g. `10` for every 10%.
#' @param points If `TRUE`, add dots with 95% error bars (1.96 standard
#'   errors) at every `1 / ntiles` of the units (every 10% when `ntiles` is
#'   `NULL`). Default `FALSE`.
#' @param band If `TRUE`, add a shaded 95% band (1.96 standard errors) around
#'   the line, through the same points as the line: every point, or the
#'   n-tile points with `ntiles`. Default `FALSE`. It can be drawn with or
#'   without `points`.
#' @param random If `TRUE` (default), add the dashed line a random ranking
#'   would give: for `"qini"`, a straight line to the curve's end; for
#'   `"average"`, a flat line at the overall effect.
#' @param k `NULL` (default), or a share between 0 and 1 to mark with a dotted
#'   line and a diamond on each curve, labeled in the legend (e.g., `0.3` for
#'   the top 30%, the top group of [uplift_at_k()]).
#' @param shares The range of shares to show, two increasing numbers from 0 to
#'   1 (default `c(0, 1)`, the whole curve). The curve starts at the highest
#'   estimates, so the top 10% is `c(0, 0.1)`. Unlike zooming with
#'   [ggplot2::coord_cartesian()], the y-axis fits the part shown. With
#'   `ntiles`, n-tiles are shares of all units, so 10 points within the top
#'   10% need `ntiles = 100`.
#' @param ... Not currently used.
#'
#' @details
#' The curve's points are estimates from a test set, so they are noisy,
#' especially near the start, where the top group holds only a few units. The
#' error bars (`points = TRUE`) show each point's 95% confidence interval from
#' its standard error (`.std_error` in [qini_curve()]).
#'
#' The band (`band = TRUE`) joins those intervals at every point of the line,
#' so it is as smooth as the line. It is pointwise: at each share, its
#' interval covers the true gain 95% of the time, but the whole true curve
#' can still stray outside the band somewhere. Points without a standard
#' error (near the start, where one group has a single unit) are left out of
#' the band.
#'
#' Each model's error bars and band show its own uncertainty, and much of it
#' comes from the test set, which every model scored on it shares. So
#' overlapping bands don't mean two models rank units equally well; use
#' [compare_metrics()] to compare them.
#'
#' With `type = "average"`, the first points are each an average over a
#' handful of units, so the line swings widely there and the rest of the
#' curve gets squeezed. We recommend starting it at the top 1%, with `shares =
#' c(0.01, 1)`, or drawing it through n-tiles (e.g., `ntiles = 10`).
#'
#' The plot is a ggplot object, so it can be changed with ggplot code. With
#' several models, the model is mapped to color (and, with `band = TRUE`, to
#' the band's fill) for the whole plot, so, for example, `+
#' ggplot2::aes(linetype = model, colour = NULL)` draws the models with line
#' types instead of colors, and `+ ggplot2::scale_colour_manual()` picks the
#' colors (add `aesthetics = c("colour", "fill")` to color the bands to
#' match).
#'
#' @return A ggplot object.
#'
#' @seealso [qini_curve()], [qini_coef()], [plot_net_gain()]
#' @family plots
#' @examples
#' set.seed(1)
#' n <- 2000
#' recency <- sample(1:12, n, replace = TRUE)
#' emailed <- rbinom(n, size = 1, prob = 0.5)
#' spend <- 20 - recency + emailed * (10 - 0.75 * recency) + rnorm(n, sd = 5)
#' emails <- data.frame(recency, emailed, spend)
#' train <- emails[1:1000, ]
#' test <- emails[1001:2000, ]
#'
#' wf <- workflows::workflow(spend ~ recency, parsnip::linear_reg())
#' fitted <- t_learner(wf) |>
#'   fit(data = train, treatment = emailed)
#' curve <- augment(fitted, new_data = test) |>
#'   qini_curve(truth = spend, estimate = .pred_cate, treatment = emailed)
#'
#' autoplot(curve)
#'
#' # Dots with error bars at every 10%, and a marker at the top 30%
#' autoplot(curve, points = TRUE, k = 0.3)
#'
#' # A shaded 95% band around the whole curve
#' autoplot(curve, band = TRUE)
#'
#' # The average effect in the top group, from the top 1% on
#' autoplot(curve, type = "average", shares = c(0.01, 1))
#' @export
autoplot.qini_df <- function(object, type = c("qini", "average"), ntiles = NULL,
                             points = FALSE, band = FALSE, random = TRUE,
                             k = NULL, shares = c(0, 1), ...) {
  check_dots_empty()
  type <- arg_match(type)
  if (!is.null(ntiles) && !(is_scalar_integerish(ntiles) && ntiles >= 1)) {
    cli::cli_abort("{.arg ntiles} must be {.code NULL} or a whole number, at least 1.")
  }
  check_flag(points, "points")
  check_flag(band, "band")
  check_flag(random, "random")
  if (!is.null(k) && !(is_scalar_double(k) && !is.na(k) && k > 0 && k <= 1)) {
    cli::cli_abort("{.arg k} must be {.code NULL} or a number above 0 and at most 1.")
  }
  if (!(is.numeric(shares) && length(shares) == 2 && !anyNA(shares) &&
        shares[1] >= 0 && shares[2] <= 1 && shares[1] < shares[2])) {
    cli::cli_abort(
      "{.arg shares} must be two increasing numbers from 0 to 1, such as {.code c(0, 0.1)}."
    )
  }

  model <- model_column(object)
  # The overall effect: the gain at 100%, each curve's last point
  curve <- by_model(model$data, model$name, function(points) {
    points$.overall <- points$.gain[nrow(points)]
    points
  })

  # What the y-axis shows. The average effect is undefined at the start,
  # where nobody is treated.
  as_plotted <- function(df) {
    if (type == "qini") {
      df$.y <- df$.gain
      df$.se <- df$.std_error
    } else {
      df <- df[df$.share > 0, ]
      df$.y <- df$.gain / df$.share
      df$.se <- df$.std_error / df$.share
    }
    df
  }
  # Points within the range of shares shown (n-tile points by their n-tile)
  in_range <- function(df) {
    at <- if (has_name(df, ".ntile_share")) df$.ntile_share else df$.share
    df[at >= shares[1] - 1e-9 & at <= shares[2] + 1e-9, ]
  }

  line_data <- if (is.null(ntiles)) curve else ntile_points(curve, ntiles, model$name)
  line_data <- in_range(as_plotted(line_data))
  plot <- ggplot2::ggplot(line_data,
                          plot_mapping(".share", ".y", model$name, fill = band))

  if (random) {
    random_data <- by_model(curve, model$name, function(points) {
      out <- points[c(1, 1), ]
      out$.share <- shares
      out$.y <- if (type == "qini") shares * out$.overall else out$.overall
      out
    })
    plot <- plot +
      ggplot2::geom_line(data = random_data,
                         mapping = plot_mapping(".share", ".y", model$name, colour = FALSE),
                         inherit.aes = FALSE, linetype = "dashed", colour = "grey50")
  }

  # The band goes under the line, through the same points
  if (band) {
    plot <- plot + band_layer(line_data)
  }
  plot <- plot + ggplot2::geom_line()

  if (points) {
    dot_data <- in_range(as_plotted(ntile_points(curve, ntiles %||% 10, model$name)))
    dot_data <- dot_data[dot_data$.share > 0, ]
    # Several models have dots at about the same shares, so shift each
    # model's dots sideways by a fixed step, centered on the true share
    step <- 0.012 * diff(shares)
    if (!is.null(model$name)) {
      models <- sort(unique(curve[[model$name]]))
      index <- match(dot_data[[model$name]], models)
      dot_data$.share <- dot_data$.share + (index - (length(models) + 1) / 2) * step
    }
    plot <- plot +
      ggplot2::geom_errorbar(
        data = dot_data,
        mapping = ggplot2::aes(ymin = .data$.y - 1.96 * .data$.se,
                               ymax = .data$.y + 1.96 * .data$.se),
        width = step
      ) +
      ggplot2::geom_point(data = dot_data)
  }

  if (!is.null(k)) {
    k_data <- by_model(curve, model$name, function(points) {
      points[which(points$.share >= k - 1e-9)[1], ]
    })
    k_data <- as_plotted(k_data)
    k_data$.marker <- paste0("Top ", format(100 * k), "%")
    plot <- plot +
      ggplot2::geom_vline(xintercept = k, linetype = "dotted") +
      # The diamonds belong in the shape legend only, not in each model's key
      ggplot2::geom_point(data = k_data, mapping = ggplot2::aes(shape = .data$.marker),
                          size = 4,
                          show.legend = c(shape = TRUE, colour = FALSE, fill = FALSE)) +
      ggplot2::scale_shape_manual(values = 18, name = NULL) +
      # A fixed order (models first), since ggplot2 otherwise orders legends
      # by an internal rule that can change between sessions. Colour and fill
      # need the same order, or a band's fill gets a second model legend
      ggplot2::guides(colour = ggplot2::guide_legend(order = 1),
                      fill = ggplot2::guide_legend(order = 1),
                      shape = ggplot2::guide_legend(order = 2))
  }

  plot +
    ggplot2::scale_x_continuous(labels = percent_labels) +
    ggplot2::labs(
      x = "Share treated, highest estimate first",
      y = if (type == "qini") "Gain per unit" else "Average effect in the top group"
    )
}

#' Plot the calibration table
#'
#' Plots a calibration table from [cate_cal_table()]: each bin's mean
#' estimated effect (x) against its observed effect (y), connected from the
#' lowest bin to the highest. Well-calibrated estimates fall along the dashed
#' 45-degree line. With data grouped by model, each model gets its own line.
#'
#' @param object A calibration table from [cate_cal_table()].
#' @param std_error If `TRUE` (default), add 95% error bars (1.96 standard
#'   errors) to the observed effects.
#' @param band If `TRUE`, add a shaded 95% band (1.96 standard errors) around
#'   the observed effects, joining the bins. Default `FALSE`. It can be drawn
#'   with or without the error bars.
#' @param diagonal If `TRUE` (default), add the dashed 45-degree line, where
#'   the observed effect equals the estimate (perfect calibration).
#' @param overall If `TRUE` (default), add a dotted flat line at the overall
#'   effect. Bins along it mean the estimates' differences between units
#'   aren't real.
#' @param ... Not currently used.
#'
#' @details
#' Both axes are effects in the outcome's units, so the plot gives them equal
#' scales and the same limits (with [ggplot2::coord_equal()]), wide enough
#' for the error bars or the band. The 45-degree line then sits at 45
#' degrees, and estimates that are too spread out, or not spread out enough,
#' show as a line flatter or steeper than it.
#'
#' Bins whose observed effect is `NA` (no treated or no control units) are
#' left out. Bins whose standard error is `NA` (a group with a single unit)
#' get no error bar and are left out of the band. The overall effect is the
#' bins' observed effects averaged by bin size, which is close to the overall
#' difference in means but not identical.
#'
#' The plot is a ggplot object, so it can be changed with ggplot code; see
#' [autoplot.qini_df()] for restyling several models. Adding another
#' coordinate system, such as `+ ggplot2::coord_cartesian()`, replaces the
#' equal scales.
#'
#' @return A ggplot object.
#'
#' @seealso [cate_cal_table()]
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
#' table <- augment(fitted, new_data = test) |>
#'   cate_cal_table(truth = spend, estimate = .pred_cate, treatment = emailed,
#'                  bins = 5)
#'
#' autoplot(table)
#'
#' # A shaded band instead of the error bars
#' autoplot(table, std_error = FALSE, band = TRUE)
#'
#' # Without the error bars and the reference lines
#' autoplot(table, std_error = FALSE, diagonal = FALSE, overall = FALSE)
#' @export
autoplot.cate_cal_df <- function(object, std_error = TRUE, band = FALSE,
                                 diagonal = TRUE, overall = TRUE, ...) {
  check_dots_empty()
  check_flag(std_error, "std_error")
  check_flag(band, "band")
  check_flag(diagonal, "diagonal")
  check_flag(overall, "overall")

  model <- model_column(object)
  table <- model$data[!is.na(model$data$.observed), ]
  if (nrow(table) == 0) {
    cli::cli_abort(c(
      "No bin has both treated and control units, so there is nothing to plot.",
      "i" = "Try fewer bins in {.fn cate_cal_table}."
    ))
  }
  # For the error bars and the band (band_layer() reads .y and .se)
  table$.y <- table$.observed
  table$.se <- table$.std_error
  with_se <- table[!is.na(table$.se), ]

  # Both axes are effects in the same units: equal scales and the same
  # limits, covering the estimates, the observed effects, and the error bars
  # or band
  limits <- range(c(table$.mean_estimate, table$.observed))
  if (std_error || band) {
    limits <- range(c(limits, with_se$.y - 1.96 * with_se$.se,
                      with_se$.y + 1.96 * with_se$.se))
  }

  plot <- ggplot2::ggplot(table, plot_mapping(".mean_estimate", ".observed", model$name,
                                              fill = band))

  if (diagonal) {
    plot <- plot +
      ggplot2::geom_abline(slope = 1, intercept = 0, linetype = "dashed", colour = "grey50")
  }
  if (overall) {
    overall_data <- by_model(table, model$name, function(bins) {
      out <- bins[1, ]
      out$.overall <- stats::weighted.mean(bins$.observed, bins$.n_treated + bins$.n_control)
      out
    })
    plot <- plot +
      ggplot2::geom_hline(data = overall_data,
                          mapping = ggplot2::aes(yintercept = .data$.overall),
                          linetype = "dotted", colour = "grey50")
  }

  # The band goes under the line
  if (band) {
    plot <- plot + band_layer(table)
  }
  plot <- plot + ggplot2::geom_line() + ggplot2::geom_point()
  if (std_error) {
    plot <- plot +
      ggplot2::geom_errorbar(
        data = with_se,
        mapping = ggplot2::aes(ymin = .data$.y - 1.96 * .data$.se,
                               ymax = .data$.y + 1.96 * .data$.se),
        width = 0.02 * diff(limits)
      )
  }
  plot +
    ggplot2::coord_equal(xlim = limits, ylim = limits) +
    ggplot2::labs(x = "Mean estimated effect in the bin", y = "Observed effect in the bin")
}

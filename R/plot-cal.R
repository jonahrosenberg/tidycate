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
#' @param diagonal If `TRUE` (default), add the dashed 45-degree line, where
#'   the observed effect equals the estimate (perfect calibration).
#' @param overall If `TRUE` (default), add a dotted flat line at the overall
#'   effect. Bins along it mean the estimates' differences between units
#'   aren't real.
#' @param ... Not currently used.
#'
#' @details
#' Bins whose observed effect is `NA` (no treated or no control units) are
#' left out. The overall effect is the bins' observed effects averaged by bin
#' size, which is close to the overall difference in means but not identical.
#'
#' The plot is a ggplot object, so it can be changed with ggplot code; see
#' [autoplot.qini_df()] for restyling several models.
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
#' # Without the error bars and the reference lines
#' autoplot(table, std_error = FALSE, diagonal = FALSE, overall = FALSE)
#' @export
autoplot.cate_cal_df <- function(object, std_error = TRUE, diagonal = TRUE,
                                 overall = TRUE, ...) {
  check_dots_empty()
  check_flag(std_error, "std_error")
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
  plot <- ggplot2::ggplot(table, plot_mapping(".mean_estimate", ".observed", model$name))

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

  plot <- plot + ggplot2::geom_line() + ggplot2::geom_point()
  if (std_error) {
    plot <- plot +
      ggplot2::geom_errorbar(
        mapping = ggplot2::aes(ymin = .data$.observed - 1.96 * .data$.std_error,
                               ymax = .data$.observed + 1.96 * .data$.std_error),
        width = 0.02 * diff(range(table$.mean_estimate))
      )
  }
  plot +
    ggplot2::labs(x = "Mean estimated effect in the bin", y = "Observed effect in the bin")
}

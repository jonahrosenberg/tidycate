#' Plot the net gain for a cost per treated unit
#'
#' Plots the Qini curve minus the cost of treating the top group: the net
#' gain per unit on the whole list, as the share treated grows (highest
#' estimates first). The dot marks each curve's peak, the share worth
#' treating at that cost. With data grouped by model, each model gets its own
#' line.
#'
#' @param curve A Qini curve from [qini_curve()].
#' @param cost The cost of treating one unit, in the outcome's units (e.g.,
#'   dollars per email for a spending outcome): a single number, at least 0.
#'
#' @details
#' At share s, the net gain is the Qini curve's gain minus `cost * s`: the
#' estimated gain per unit on the whole list from treating the top group,
#' minus what treating it costs, spread over the whole list. Targeting beats
#' treating everyone only when there is a cost (or a budget): with no cost,
#' treating everyone with a positive effect pays most.
#'
#' The curve is estimated from a test set, so the peak is noisy too; see
#' [autoplot.qini_df()] for the curve's error bars.
#'
#' The plot is a ggplot object, so it can be changed with ggplot code.
#'
#' @return A ggplot object.
#'
#' @seealso [qini_curve()], [autoplot.qini_df()]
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
#' # If each email costs $4, email the customers whose effect is above $4
#' plot_net_gain(curve, cost = 4)
#' @export
plot_net_gain <- function(curve, cost) {
  if (!inherits(curve, "qini_df")) {
    cli::cli_abort(c(
      "{.arg curve} must be a Qini curve, not {.obj_type_friendly {curve}}.",
      "i" = "Make one with {.fn qini_curve}."
    ))
  }
  if (missing(cost) || !is.numeric(cost) || length(cost) != 1 || is.na(cost) || cost < 0) {
    cli::cli_abort(
      "{.arg cost} must be a single number, at least 0: the cost of treating one unit."
    )
  }

  model <- model_column(curve)
  net <- model$data
  net$.net <- net$.gain - cost * net$.share
  best <- by_model(net, model$name, function(points) {
    points[which.max(points$.net), ]
  })

  ggplot2::ggplot(net, plot_mapping(".share", ".net", model$name)) +
    ggplot2::geom_hline(yintercept = 0, linetype = "dashed", colour = "grey50") +
    ggplot2::geom_line() +
    ggplot2::geom_point(data = best, size = 3) +
    ggplot2::scale_x_continuous(labels = percent_labels) +
    ggplot2::labs(
      x = "Share treated, highest estimate first",
      y = paste0("Net gain per unit (cost ", format(cost), " per treated unit)")
    )
}

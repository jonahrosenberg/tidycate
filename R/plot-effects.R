#' Plot the estimated effects
#'
#' Two plots of the estimated effects themselves, from
#' [augment()][augment.cate_fit()] (one row per unit). `plot_effect_hist()`
#' shows how spread out they are; `plot_effect_by()` shows how they change
#' with one feature: who gets the bigger effects? With data grouped by model,
#' each model gets its own color.
#'
#' @param data A data frame with one row per unit and a column of estimated
#'   effects, such as the output of [augment()][augment.cate_fit()]. Group it
#'   (e.g., by a model column) to compare several models.
#' @param estimate The estimated effect column, unquoted (default
#'   `.pred_cate`).
#' @param bins The number of histogram bins, a whole number (default `50`).
#' @param feature The feature column, unquoted: numeric, a factor, character,
#'   or logical.
#'
#' @details
#' These plots show what a learner estimates, not whether it's right: a
#' learner can find differences between units that aren't real. Check the
#' estimates against held-out data with [qini_coef()] and [cate_cal_table()].
#'
#' `plot_effect_by()` draws each unit as a faint point. For a numeric feature
#' with more than 20 distinct values, it adds a smooth line (a generalized
#' additive model from mgcv); with 20 or fewer, it adds the mean estimate at
#' each value, and the points are spread out a little sideways (with a fixed
#' seed, so the plot is the same every time) so they don't hide each other.
#' For a factor, character, or logical feature, it draws box plots.
#'
#' The plots are ggplot objects, so they can be changed with ggplot code.
#'
#' @return A ggplot object.
#'
#' @family plots
#' @examples
#' set.seed(1)
#' n <- 2000
#' recency <- sample(1:12, n, replace = TRUE)
#' history <- runif(n, 0, 500)
#' emailed <- rbinom(n, size = 1, prob = 0.5)
#' spend <- 20 + 0.1 * history - recency + emailed * (10 - 0.75 * recency) +
#'   rnorm(n, sd = 5)
#' emails <- data.frame(recency, history, emailed, spend)
#' train <- emails[1:1000, ]
#' test <- emails[1001:2000, ]
#'
#' wf <- workflows::workflow(spend ~ recency + history, parsnip::linear_reg())
#' fitted <- t_learner(wf) |>
#'   fit(data = train, treatment = emailed)
#' scored <- augment(fitted, new_data = test)
#'
#' plot_effect_hist(scored)
#'
#' # The effect falls with recency and doesn't depend on past spending
#' plot_effect_by(scored, recency)
#' plot_effect_by(scored, history)
#' @export
plot_effect_hist <- function(data, estimate = .pred_cate, bins = 50) {
  estimate_name <- select_one(data, {{ estimate }}, "estimate")
  check_estimate_column(data, estimate_name)
  check_bins(bins)

  model <- model_column(data)
  mapping <- if (is.null(model$name)) {
    ggplot2::aes(x = .data[[estimate_name]])
  } else {
    ggplot2::aes(x = .data[[estimate_name]], fill = .data[[model$name]])
  }
  ggplot2::ggplot(model$data, mapping) +
    ggplot2::geom_histogram(bins = bins, position = "identity", alpha = 0.5) +
    ggplot2::labs(x = "Estimated effect", y = "Units")
}

#' @rdname plot_effect_hist
#' @export
plot_effect_by <- function(data, feature, estimate = .pred_cate) {
  feature_name <- select_one(data, {{ feature }}, "feature")
  estimate_name <- select_one(data, {{ estimate }}, "estimate")
  check_estimate_column(data, estimate_name)

  model <- model_column(data)
  values <- model$data[[feature_name]]
  if (is.numeric(values)) {
    distinct <- sort(unique(values[!is.na(values)]))
    few_values <- length(distinct) <= 20
    position <- if (few_values) {
      # Spread points sideways by up to a fifth of the gap between values
      gap <- if (length(distinct) > 1) min(diff(distinct)) else 1
      ggplot2::position_jitter(width = 0.2 * gap, height = 0, seed = 1)
    } else {
      "identity"
    }
    plot <- ggplot2::ggplot(model$data, plot_mapping(feature_name, estimate_name, model$name)) +
      ggplot2::geom_point(alpha = 0.05, position = position)
    plot <- if (few_values) {
      plot + ggplot2::stat_summary(fun = mean, geom = "line", linewidth = 1)
    } else {
      plot + ggplot2::geom_smooth(method = mgcv::gam, formula = y ~ s(x, bs = "cs"),
                                  se = FALSE)
    }
  } else if (is.factor(values) || is.character(values) || is.logical(values)) {
    mapping <- if (is.null(model$name)) {
      ggplot2::aes(x = .data[[feature_name]], y = .data[[estimate_name]])
    } else {
      ggplot2::aes(x = .data[[feature_name]], y = .data[[estimate_name]],
                   fill = .data[[model$name]])
    }
    plot <- ggplot2::ggplot(model$data, mapping) + ggplot2::geom_boxplot()
  } else {
    cli::cli_abort(
      "{.arg feature} must be numeric, a factor, character, or logical, not {.obj_type_friendly {values}}."
    )
  }
  plot + ggplot2::labs(y = "Estimated effect")
}

check_estimate_column <- function(data, name, call = caller_env()) {
  if (!is.numeric(data[[name]])) {
    cli::cli_abort(
      "Estimate column {.field {name}} must be numeric, not {.obj_type_friendly {data[[name]]}}.",
      call = call
    )
  }
}

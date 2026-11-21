#' Qini coefficient
#'
#' The Qini coefficient measures how well estimated effects rank units: do the
#' units with the highest estimated effects really gain the most from
#' treatment? It is the area between the Qini curve ([qini_curve()]) and the
#' line a random ranking would give. It needs only the observed outcomes, not
#' the true effects, so it works on real data.
#'
#' @param data A data frame with the observed outcome, the estimated effect,
#'   and the treatment, such as the output of [augment()][augment.cate_fit()]
#'   on a test set. For a grouped data frame, there is one result per group.
#' @param truth The observed outcome column, unquoted: numeric, or a factor
#'   with two levels for a binary outcome. For `qini_coef_vec()`, a vector.
#' @param estimate The estimated effect column, unquoted, such as `.pred_cate`.
#'   For `qini_coef_vec()`, a numeric vector.
#' @param treatment The treatment column, unquoted (e.g., `treatment =
#'   emailed`), coded as in [fit()][fit.s_learner()]: numeric 0/1, logical, or a
#'   factor or character column with exactly two values. For
#'   `qini_coef_vec()`, a vector.
#' @param treated_level For a factor or character treatment, the value that
#'   means treated. Required for those treatments and not allowed for 0/1 or
#'   `TRUE`/`FALSE` treatments, where 1 or `TRUE` means treated.
#' @param event_level For a binary outcome, whether the `"first"` (default) or
#'   `"second"` level of `truth` is the event, following the yardstick
#'   convention. Effects are then differences in the share of units with the
#'   event. Ignored for numeric outcomes.
#' @param na_rm If `TRUE` (default), rows with a missing value in any of the
#'   three columns are dropped. If `FALSE`, missing values make the result `NA`.
#' @param case_weights Not supported yet; must be `NULL`.
#' @param ... Not currently used.
#'
#' @details
#' The Qini curve sorts units by their estimated effect, highest first. For
#' each share of units at the top of that list, its height is the gain per
#' unit on the whole list from treating only that top group: the difference
#' between the mean outcome of the treated and the control units in the top
#' group, times the share. The random line runs straight from the start of the
#' curve, `(0, 0)`, to its end, where everyone is treated and the height is the
#' overall difference in means. The Qini coefficient is the area between the
#' two, computed with the trapezoid rule, so it is in the outcome's units per
#' unit (e.g., dollars per customer).
#'
#' A positive value means the ranking beats a random one, and constant
#' estimates give 0. The best possible value depends on the data, so compare
#' learners on the same data and outcome only. Unlike some Python packages
#' (causalml, scikit-uplift), the coefficient isn't divided by the area of a
#' perfect ranking's curve, and the curve is the uplift curve of Gutierrez and
#' Gérardy (2017), which is not affected by the share of units treated, so
#' values won't match theirs.
#'
#' The observed outcomes only reveal effects when the treatment was assigned
#' at random: the Qini coefficient assumes a completely randomized experiment
#' in which every unit had the same chance of being treated (any chance,
#' e.g., 50%). Score units the learner wasn't fit on, such as a test set.
#'
#' The coefficient is noisy: with a few hundred units, its sampling error can
#' be larger than the differences between learners, and even a random ranking
#' can score well. Standard errors aren't available yet; to see how much the
#' coefficient varies, compute it on bootstrap samples of the test set (e.g.,
#' with [rsample::bootstraps()]).
#'
#' `qini_coef()` and [uplift_at_k()] are yardstick metrics, so they can be
#' combined with [yardstick::metric_set()], which passes `treatment` and
#' `treated_level` on to them. Other metrics in the same set, such as
#' [yardstick::rmse()], ignore the treatment.
#'
#' A group of grouped data that lacks treated or control units gets `NA`, with
#' a warning.
#'
#' @return For `qini_coef()`, a tibble with columns `.metric`, `.estimator`,
#'   and `.estimate`, and one row (one per group for grouped data). For
#'   `qini_coef_vec()`, a single number.
#'
#' @references
#' Gutierrez, P., & Gérardy, J.-Y. (2017). Causal inference and uplift
#' modelling: A review of the literature. *Proceedings of Machine Learning
#' Research*, 67, 1-13. <https://proceedings.mlr.press/v67/gutierrez17a.html>
#'
#' Radcliffe, N. J., & Surry, P. D. (2011). *Real-world uplift modelling with
#' significance-based uplift trees* (White paper TR-2011-1). Stochastic
#' Solutions.
#'
#' @family uplift metrics
#' @examples
#' # A randomized email campaign: the email raises spending more for customers
#' # who bought recently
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
#'
#' # Score the estimated effects on customers the learner wasn't fit on
#' scored <- augment(fitted, new_data = test)
#'
#' qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
#' uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
#'
#' # Both metrics at once
#' uplift_metrics <- yardstick::metric_set(qini_coef, uplift_at_k)
#' uplift_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
#'
#' # The curve, and whether the estimates match the observed effects
#' qini_curve(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
#' cate_cal_table(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
#'                bins = 5)
#' @export
qini_coef <- function(data, ...) {
  UseMethod("qini_coef")
}
qini_coef <- yardstick::new_numeric_metric(
  qini_coef,
  direction = "maximize",
  range = c(-Inf, Inf)
)

#' @rdname qini_coef
#' @export
qini_coef.data.frame <- function(data, truth, estimate, treatment, treated_level = NULL,
                                 event_level = "first", na_rm = TRUE,
                                 case_weights = NULL, ...) {
  prepared <- prepare_columns(data, {{ truth }}, {{ estimate }}, {{ treatment }},
                              treated_level, event_level, na_rm,
                              case_weights_given = !quo_is_null(enquo(case_weights)))
  dplyr::summarize(
    data,
    .metric    = "qini_coef",
    .estimator = "standard",
    .estimate  = qini_coef_value(
      group_inputs(dplyr::pick(dplyr::all_of(prepared$columns)), prepared, na_rm)
    )
  )
}

#' @rdname qini_coef
#' @export
qini_coef_vec <- function(truth, estimate, treatment, treated_level = NULL,
                          event_level = "first", na_rm = TRUE, case_weights = NULL, ...) {
  checked <- check_vec_inputs(truth, estimate, treatment, treated_level, event_level,
                              na_rm, case_weights_given = !is.null(case_weights))
  qini_coef_value(convert_inputs(truth, estimate, treatment, checked, na_rm))
}

#' Qini curve
#'
#' The Qini curve shows, for each share of units treated in order of their
#' estimated effects (highest first), the estimated gain per unit on the whole
#' list. The area between it and a random ranking's line is the Qini
#' coefficient ([qini_coef()]).
#'
#' @inheritParams qini_coef
#' @param na_rm If `TRUE` (default), rows with a missing value in any of the
#'   three columns are dropped. If `FALSE`, missing values are an error.
#'
#' @details
#' Units with the same estimate enter the curve together, so there is one point
#' per distinct estimate. A point where the top group lacks treated or control
#' units has no observed difference, so it is left out. See [qini_coef()] for
#' how the curve is defined and what it assumes.
#'
#' A random ranking's line is `.share` times the curve's last `.gain`, the
#' overall difference in means.
#'
#' @return A tibble of class `qini_df`, with one row per point, from the start
#'   of the curve to its end (for grouped data, the grouping columns come
#'   first):
#'   * `.threshold`: the lowest estimate in the top group (`Inf` at the start,
#'     where no unit is treated).
#'   * `.n_treated`, `.n_control`: the number of treated and control units in
#'     the top group.
#'   * `.share`: the share of all units in the top group.
#'   * `.gain`: the gain per unit on the whole list from treating the top group:
#'     the difference between the treated and control units' mean outcomes in
#'     the top group, times `.share`.
#'
#' @family uplift metrics
#' @inherit qini_coef examples
#' @export
qini_curve <- function(data, ...) {
  UseMethod("qini_curve")
}

#' @rdname qini_curve
#' @export
qini_curve.data.frame <- function(data, truth, estimate, treatment, treated_level = NULL,
                                  event_level = "first", na_rm = TRUE,
                                  case_weights = NULL, ...) {
  prepared <- prepare_columns(data, {{ truth }}, {{ estimate }}, {{ treatment }},
                              treated_level, event_level, na_rm,
                              case_weights_given = !quo_is_null(enquo(case_weights)))
  check_no_missing(data, prepared$names, na_rm)
  curve <- dplyr::reframe(
    data,
    qini_curve_rows(group_inputs(dplyr::pick(dplyr::all_of(prepared$columns)), prepared, na_rm))
  )
  class(curve) <- c("qini_df", class(curve))
  curve
}

# The calculations -----------------------------------------------------------

# Qini curve: one point per distinct estimate, from the highest down (tied
# units enter together). For each top group, .gain = (treated mean - control
# mean) x .share, the estimated gain per unit on the whole list from treating
# that top group. Points where the top group lacks a treated or a control unit
# are skipped. Starts at (0, 0), with .threshold = Inf (nobody treated);
# otherwise .threshold is the lowest estimate in the top group.
qini_curve_rows <- function(inputs) {
  start <- tibble::tibble(.threshold = Inf, .n_treated = 0L, .n_control = 0L,
                          .share = 0, .gain = 0)
  if (is.null(inputs) || !has_both_groups(inputs, "The Qini curve")) {
    return(start)
  }
  y <- inputs$y
  treated <- inputs$treated

  # Running totals over the distinct estimates, from the highest down
  thresholds <- sort(unique(inputs$estimate), decreasing = TRUE)
  index <- match(inputs$estimate, thresholds)
  n <- length(thresholds)
  n_treated <- cumsum(tabulate(index[treated], nbins = n))
  n_control <- cumsum(tabulate(index[!treated], nbins = n))
  y_treated <- cumsum(sum_by(y[treated], index[treated], n))
  y_control <- cumsum(sum_by(y[!treated], index[!treated], n))

  share <- (n_treated + n_control) / length(y)
  points <- tibble::tibble(
    .threshold = thresholds,
    .n_treated = n_treated,
    .n_control = n_control,
    .share     = share,
    .gain      = (y_treated / n_treated - y_control / n_control) * share
  )
  points <- points[n_treated > 0 & n_control > 0, ]
  dplyr::bind_rows(start, points)
}

# Qini coefficient: the area between the curve and the random line (the
# straight line from (0, 0) to the curve's end), by trapezoids
qini_coef_value <- function(inputs) {
  if (is.null(inputs) || !has_both_groups(inputs, "The Qini coefficient")) {
    return(NA_real_)
  }
  curve <- qini_curve_rows(inputs)
  share <- curve$.share
  above_random <- curve$.gain - share * curve$.gain[nrow(curve)]
  sum(diff(share) * (above_random[-1] + above_random[-nrow(curve)]) / 2)
}

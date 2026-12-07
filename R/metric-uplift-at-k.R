#' Uplift at k
#'
#' Uplift at k is the observed effect among the units with the highest
#' estimated effects: the difference between the mean outcomes of the treated
#' and the control units in the top share `k` (by default, the top 30%). It
#' answers "if we treated only the top 30%, how much would treatment raise
#' their outcome, on average?" Like [qini_coef()], it needs only the observed
#' outcomes, so it works on real data.
#'
#' @inheritParams qini_coef
#' @param truth The observed outcome column, unquoted: numeric, or a factor
#'   with two levels for a binary outcome. For `uplift_at_k_vec()`, a vector.
#' @param estimate The estimated effect column, unquoted, such as `.pred_cate`.
#'   For `uplift_at_k_vec()`, a numeric vector.
#' @param treatment The treatment column, unquoted (e.g., `treatment =
#'   emailed`), coded as in [fit()][fit.s_learner()]: numeric 0/1, logical, or a
#'   factor or character column with exactly two values. For
#'   `uplift_at_k_vec()`, a vector.
#' @param k The share of units at the top of the ranking, a number above 0 and
#'   at most 1 (default `0.3`, the top 30%).
#' @param std_error If `TRUE`, add the estimate's standard error and a
#'   confidence interval. `FALSE` (default) returns the estimate alone.
#'
#' @details
#' The top group is the `ceiling(k * n)` units with the highest estimates,
#' taken from all units at once (treated and control together), plus any units
#' tied with the last one in, so it can be a little larger. If it has no
#' treated or no control units, the result is `NA`, with a warning.
#'
#' Uplift at k is an effect per unit in the top group. The Qini curve's height
#' at share `k` ([qini_curve()]) is about the same effect times `k`: the gain
#' spread over every unit on the list.
#'
#' It makes the same assumptions as [qini_coef()] (a completely randomized
#' experiment in which every unit had the same chance of being treated, scored
#' on units the learner wasn't fit on) and is just as noisy on small test sets:
#' the top 30% of 500 units is only 150 units. It can be combined with
#' [qini_coef()] in [yardstick::metric_set()]; `k` is then passed on to it too.
#'
#' With `std_error = TRUE`, the result adds the standard error (`.std_error`)
#' and a confidence interval (`.lower`, `.upper`). The standard error is that
#' of a difference in two means within the top group, `sqrt(var(treated) /
#' n_treated + var(control) / n_control)`, as in [cate_cal_table()], so it
#' needs no bootstrap or seed. It is `NA` when the top group has fewer than
#' two treated or two control units. The interval is the estimate plus or
#' minus z standard errors, where z is the normal quantile for `level` (1.96
#' for 95%). To compare two learners scored on the same units, use
#' [compare_metrics()], whose paired standard errors are usually much smaller.
#'
#' @return For `uplift_at_k()`, a tibble with columns `.metric`, `.estimator`,
#'   and `.estimate`, and one row (one per group for grouped data). With
#'   `std_error = TRUE`, it also has `.std_error`, `.lower`, and `.upper`. For
#'   `uplift_at_k_vec()`, a single number (it has no standard error).
#'
#' @family uplift metrics
#' @inherit qini_coef examples
#' @export
uplift_at_k <- function(data, ...) {
  UseMethod("uplift_at_k")
}
uplift_at_k <- yardstick::new_numeric_metric(
  uplift_at_k,
  direction = "maximize",
  range = c(-Inf, Inf)
)

#' @rdname uplift_at_k
#' @export
uplift_at_k.data.frame <- function(data, truth, estimate, treatment, k = 0.3,
                                   treated_level = NULL, event_level = "first",
                                   na_rm = TRUE, case_weights = NULL, std_error = FALSE,
                                   level = 0.95, ...) {
  check_k(k)
  check_std_error_args(std_error, level)
  prepared <- prepare_columns(data, {{ truth }}, {{ estimate }}, {{ treatment }},
                              treated_level, event_level, na_rm,
                              case_weights_given = !quo_is_null(enquo(case_weights)))
  dplyr::summarize(
    data,
    .metric    = "uplift_at_k",
    .estimator = "standard",
    uplift_at_k_result(
      group_inputs(dplyr::pick(dplyr::all_of(prepared$columns)), prepared, na_rm),
      k, std_error, level
    )
  )
}

#' @rdname uplift_at_k
#' @export
uplift_at_k_vec <- function(truth, estimate, treatment, k = 0.3, treated_level = NULL,
                            event_level = "first", na_rm = TRUE, case_weights = NULL, ...) {
  check_no_std_error(..., fn = "uplift_at_k")
  check_k(k)
  checked <- check_vec_inputs(truth, estimate, treatment, treated_level, event_level,
                              na_rm, case_weights_given = !is.null(case_weights))
  uplift_at_k_value(convert_inputs(truth, estimate, treatment, checked, na_rm), k)
}

# Treated mean - control mean in the top group (top_group(), below): the
# share k of units with the highest estimates, plus ties
uplift_at_k_value <- function(inputs, k) {
  if (is.null(inputs) || !has_both_groups(inputs, "Uplift at k")) {
    return(NA_real_)
  }
  top <- top_group(inputs$estimate, k)
  missing_group <- c(treated = !any(top & inputs$treated),
                     control = !any(top & !inputs$treated))
  if (any(missing_group)) {
    percent <- round(100 * k, 10)
    cli::cli_warn(c(
      "The top {percent}% of units has no {names(missing_group)[missing_group]} units, so uplift at k is NA.",
      "i" = "Try a larger {.arg k}."
    ))
    return(NA_real_)
  }
  mean(inputs$y[top & inputs$treated]) - mean(inputs$y[top & !inputs$treated])
}

# The top group: the share k of units with the highest estimates, plus any
# units tied with the last one in. The round() guards against floating-point
# error (e.g., 0.7 * 10 can come out a hair above 7, which ceiling() would
# turn into 8).
top_group <- function(estimate, k) {
  n_top <- max(1, ceiling(round(k * length(estimate), 10)))
  estimate >= sort(estimate, decreasing = TRUE)[n_top]
}

# The standard error of uplift at k: that of a difference in two means within
# the top group. NA when either group there has fewer than two units.
uplift_at_k_std_error <- function(inputs, k) {
  top <- top_group(inputs$estimate, k)
  y_treated <- inputs$y[top & inputs$treated]
  y_control <- inputs$y[top & !inputs$treated]
  if (length(y_treated) < 2 || length(y_control) < 2) {
    return(NA_real_)
  }
  sqrt(stats::var(y_treated) / length(y_treated) + stats::var(y_control) / length(y_control))
}

# One group's result: uplift at k, plus its standard error and interval
uplift_at_k_result <- function(inputs, k, std_error, level) {
  estimate <- uplift_at_k_value(inputs, k)
  if (!std_error) {
    return(metric_result(estimate))
  }
  std_err <- if (is.na(estimate)) NA_real_ else uplift_at_k_std_error(inputs, k)
  metric_result(estimate, std_err, level)
}

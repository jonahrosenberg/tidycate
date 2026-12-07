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
#' @param std_error If `TRUE`, add the estimate's standard error and a
#'   confidence interval. `FALSE` (default) returns the estimate alone.
#' @param level The confidence interval's level, a number between 0 and 1
#'   (default `0.95`). Used only with `std_error = TRUE`.
#' @param times The number of bootstrap half-samples for the standard error, a
#'   whole number, at least 2 (default `200`). Used only with `std_error =
#'   TRUE`.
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
#' # Standard errors
#'
#' The coefficient is noisy: with a few hundred units, its sampling error can
#' be larger than the differences between learners, and even a random ranking
#' can score well. With `std_error = TRUE`, the result adds the standard error
#' (`.std_error`) and a confidence interval (`.lower`, `.upper`).
#'
#' The standard error comes from the half-sample bootstrap, following
#' Yadlowsky et al. (2025), who show that the coefficient is approximately
#' normal in large samples, and the grf package: `times` times, half of the
#' units are drawn without replacement and the coefficient is computed on
#' them. The standard error is the standard deviation of those values. (No
#' correction for the half size is needed: a half-sample's coefficient varies
#' around the full sample's by about as much as the full sample's varies
#' around the truth.) The interval is the estimate plus or minus z standard
#' errors, where z is the normal quantile for `level` (1.96 for 95%).
#'
#' The bootstrap draws R's random numbers, so call [set.seed()] right before
#' `qini_coef()` to get the same standard error every time. The default 200
#' half-samples take under a second per group on 10,000 units.
#'
#' The interval covers the sampling noise of the units scored, not the noise
#' of fitting the learner: a learner refit on new training data would rank
#' units somewhat differently.
#'
#' To compare two learners scored on the same units, use [compare_metrics()]:
#' their scores share the test set's noise, so the standard error of their
#' difference is usually much smaller than either one's own.
#'
#' # Combining metrics
#'
#' `qini_coef()` and [uplift_at_k()] are yardstick metrics, so they can be
#' combined with [yardstick::metric_set()], which passes `treatment`,
#' `treated_level`, and `std_error` (and `level` and `times`) on to them.
#' Other metrics in the same set, such as [yardstick::rmse()], ignore these.
#' [r_loss()] can join them too.
#'
#' A group of grouped data that lacks treated or control units gets `NA`, with
#' a warning.
#'
#' @return For `qini_coef()`, a tibble with columns `.metric`, `.estimator`,
#'   and `.estimate`, and one row (one per group for grouped data). With
#'   `std_error = TRUE`, it also has `.std_error`, `.lower`, and `.upper`. For
#'   `qini_coef_vec()`, a single number (it has no standard error).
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
#' Yadlowsky, S., Fleming, S., Shah, N., Brunskill, E., & Wager, S. (2025).
#' Evaluating treatment prioritization rules via rank-weighted average
#' treatment effects. *Journal of the American Statistical Association*,
#' 120(549), 38-51. \doi{10.1080/01621459.2024.2393466}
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
#' # With standard errors and 95% confidence intervals (set a seed first,
#' # since the Qini coefficient's comes from the bootstrap)
#' set.seed(2)
#' qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
#'           std_error = TRUE)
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
                                 case_weights = NULL, std_error = FALSE, level = 0.95,
                                 times = 200, ...) {
  check_std_error_args(std_error, level, times)
  prepared <- prepare_columns(data, {{ truth }}, {{ estimate }}, {{ treatment }},
                              treated_level, event_level, na_rm,
                              case_weights_given = !quo_is_null(enquo(case_weights)))
  dplyr::summarize(
    data,
    .metric    = "qini_coef",
    .estimator = "standard",
    qini_coef_result(
      group_inputs(dplyr::pick(dplyr::all_of(prepared$columns)), prepared, na_rm),
      std_error, level, times
    )
  )
}

#' @rdname qini_coef
#' @export
qini_coef_vec <- function(truth, estimate, treatment, treated_level = NULL,
                          event_level = "first", na_rm = TRUE, case_weights = NULL, ...) {
  check_no_std_error(..., fn = "qini_coef")
  checked <- check_vec_inputs(truth, estimate, treatment, treated_level, event_level,
                              na_rm, case_weights_given = !is.null(case_weights))
  qini_coef_value(convert_inputs(truth, estimate, treatment, checked, na_rm))
}

#' Qini curve
#'
#' The Qini curve shows, for each share of units treated in order of their
#' estimated effects (highest first), the estimated gain per unit on the whole
#' list. The area between it and a random ranking's line is the Qini
#' coefficient ([qini_coef()]). Plot it with [autoplot()][autoplot.qini_df()].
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
#' Each point's standard error is `.share` times that of the difference in
#' means in its top group, `sqrt(var(treated) / n_treated + var(control) /
#' n_control)`, as in [cate_cal_table()]. It holds for each point on its own:
#' neighboring points share most of their units, so their errors move
#' together.
#'
#' @return A tibble of class `qini_df`, with one row per point, from the start
#'   of the curve to its end. Grouped data stays grouped, with the grouping
#'   columns first.
#'   * `.threshold`: the lowest estimate in the top group (`Inf` at the start,
#'     where no unit is treated).
#'   * `.n_treated`, `.n_control`: the number of treated and control units in
#'     the top group.
#'   * `.share`: the share of all units in the top group.
#'   * `.gain`: the gain per unit on the whole list from treating the top group:
#'     the difference between the treated and control units' mean outcomes in
#'     the top group, times `.share`.
#'   * `.std_error`: the standard error of `.gain` (0 at the start; `NA` while
#'     the top group has fewer than two treated or two control units).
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
  # reframe() drops the groups; put them back, so autoplot() can tell the
  # groups (e.g., models) apart
  curve <- dplyr::group_by(curve, dplyr::across(dplyr::all_of(dplyr::group_vars(data))))
  class(curve) <- c("qini_df", class(curve))
  curve
}

# The calculations -----------------------------------------------------------

# The Qini curve's points, as vectors: one per distinct estimate, from the
# highest down (tied units enter together). For each top group, gain =
# (treated mean - control mean) x share, the estimated gain per unit on the
# whole list from treating that top group. Points where the top group lacks a
# treated or a control unit are skipped. The start, (0, 0), isn't included.
#
# With std_error = TRUE, also each point's standard error: the share times
# that of the difference in means. The variances come from running sums of
# outcomes centered at their mean, which leaves them unchanged but keeps
# precision for large outcomes.
qini_points <- function(inputs, std_error = FALSE) {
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
  keep <- n_treated > 0 & n_control > 0
  points <- list(
    threshold = thresholds[keep],
    n_treated = n_treated[keep],
    n_control = n_control[keep],
    share     = share[keep],
    gain      = ((y_treated / n_treated - y_control / n_control) * share)[keep]
  )
  if (std_error) {
    centered <- y - mean(y)
    variance_treated <- running_variance(centered[treated], index[treated], n)
    variance_control <- running_variance(centered[!treated], index[!treated], n)
    points$std_error <- (share * sqrt(variance_treated / n_treated +
                                        variance_control / n_control))[keep]
  }
  points
}

# The variance of the values in the first 1, 2, ... of `n` groups (`index`)
# taken together, from running sums and sums of squares. NA until there are
# two values; pmax() stops rounding from making a zero variance negative.
running_variance <- function(x, index, n) {
  count <- cumsum(tabulate(index, nbins = n))
  total <- cumsum(sum_by(x, index, n))
  total_sq <- cumsum(sum_by(x^2, index, n))
  variance <- pmax((total_sq - total^2 / count) / (count - 1), 0)
  variance[count < 2] <- NA
  variance
}

# The Qini curve as a tibble, with the start (0, 0) first and .threshold = Inf
# there (nobody treated); otherwise .threshold is the lowest estimate in the
# top group
qini_curve_rows <- function(inputs) {
  start <- tibble::tibble(.threshold = Inf, .n_treated = 0L, .n_control = 0L,
                          .share = 0, .gain = 0, .std_error = 0)
  if (is.null(inputs) || !has_both_groups(inputs, "The Qini curve")) {
    return(start)
  }
  points <- qini_points(inputs, std_error = TRUE)
  dplyr::bind_rows(
    start,
    tibble::tibble(
      .threshold = points$threshold,
      .n_treated = points$n_treated,
      .n_control = points$n_control,
      .share     = points$share,
      .gain      = points$gain,
      .std_error = points$std_error
    )
  )
}

# Qini coefficient: the area between the curve and the random line (the
# straight line from (0, 0) to the curve's end), by trapezoids
qini_coef_value <- function(inputs) {
  if (is.null(inputs) || !has_both_groups(inputs, "The Qini coefficient")) {
    return(NA_real_)
  }
  qini_area(inputs)
}

qini_area <- function(inputs) {
  points <- qini_points(inputs)
  share <- c(0, points$share)
  gain <- c(0, points$gain)
  above_random <- gain - share * gain[length(gain)]
  sum(diff(share) * (above_random[-1] + above_random[-length(gain)]) / 2)
}

# The Qini coefficient's standard error, from the half-sample bootstrap
# (Yadlowsky et al., 2025; grf's default): `times` times, draw half of the
# units without replacement and compute the coefficient on them. The standard
# error is the standard deviation of those values. No correction for the half
# size is needed: a half-sample's coefficient varies around the full sample's
# by about as much as the full sample's varies around the truth (if one unit
# adds variance s2, that's s2 * (2/n - 1/n) = s2 / n either way). A
# half-sample without treated or control units (possible only with a handful
# of units) has no coefficient, so it is skipped.
qini_coef_std_error <- function(inputs, times) {
  n <- length(inputs$y)
  replicates <- vapply(seq_len(times), function(i) {
    rows <- sample.int(n, floor(n / 2))
    half <- list(y = inputs$y[rows], treated = inputs$treated[rows],
                 estimate = inputs$estimate[rows])
    if (!any(half$treated) || all(half$treated)) {
      return(NA_real_)
    }
    qini_area(half)
  }, numeric(1))
  stats::sd(replicates, na.rm = TRUE)
}

# One group's result: the coefficient, plus its standard error and interval
qini_coef_result <- function(inputs, std_error, level, times) {
  estimate <- qini_coef_value(inputs)
  if (!std_error) {
    return(metric_result(estimate))
  }
  std_err <- if (is.na(estimate)) NA_real_ else qini_coef_std_error(inputs, times)
  metric_result(estimate, std_err, level)
}

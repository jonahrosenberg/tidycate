#' Calibration table for estimated effects
#'
#' Splits units into bins by their estimated effect and compares each bin's
#' mean estimate with its observed effect, the difference between the mean
#' outcomes of its treated and control units. If the estimates are well
#' calibrated, the two are close in every bin. The Qini coefficient
#' ([qini_coef()]) only checks the order of the estimates; this table also
#' checks their size, which matters when a decision depends on how large an
#' effect is (e.g., whether it is worth the cost of treating). Plot it with
#' [autoplot()][autoplot.cate_cal_df()].
#'
#' @inheritParams qini_curve
#' @param bins The number of bins, a whole number (default `10`). Bin 1 holds
#'   the smallest estimates.
#'
#' @details
#' Units are split into `bins` bins of equal size by their estimate, as
#' [dplyr::ntile()] does. Units with the same estimate are then kept in the
#' same bin (the lowest bin any of them landed in), so with ties some bins
#' are larger than others, and there can be fewer bins than asked for: constant
#' estimates give a single bin.
#'
#' The standard error of a bin's observed effect is that of a difference in
#' two means, `sqrt(var(treated) / n_treated + var(control) / n_control)`. The
#' observed effect is `NA` when a bin has no treated or no control units, and
#' the standard error is `NA` when either group has fewer than two.
#'
#' It makes the same assumptions as [qini_coef()]: a completely randomized
#' experiment in which every unit had the same chance of being treated, scored
#' on units the learner wasn't fit on. With small bins the observed effects
#' are noisy, so compare the gaps with the standard errors.
#'
#' @return A tibble of class `cate_cal_df`, with one row per bin. Grouped data
#'   stays grouped, with the grouping columns first.
#'   * `.bin`: the bin number, from 1 (smallest estimates) up.
#'   * `.n_treated`, `.n_control`: the number of treated and control units in
#'     the bin.
#'   * `.mean_estimate`: the bin's mean estimated effect.
#'   * `.observed`: the bin's observed effect, the treated units' mean outcome
#'     minus the control units'.
#'   * `.std_error`: the standard error of `.observed`.
#'
#' @family uplift metrics
#' @inherit qini_coef examples
#' @export
cate_cal_table <- function(data, ...) {
  UseMethod("cate_cal_table")
}

#' @rdname cate_cal_table
#' @export
cate_cal_table.data.frame <- function(data, truth, estimate, treatment, treated_level = NULL,
                                      event_level = "first", bins = 10, na_rm = TRUE,
                                      case_weights = NULL, ...) {
  check_bins(bins)
  prepared <- prepare_columns(data, {{ truth }}, {{ estimate }}, {{ treatment }},
                              treated_level, event_level, na_rm,
                              case_weights_given = !quo_is_null(enquo(case_weights)))
  check_no_missing(data, prepared$names, na_rm)
  table <- dplyr::reframe(
    data,
    cal_table_rows(
      group_inputs(dplyr::pick(dplyr::all_of(prepared$columns)), prepared, na_rm),
      bins
    )
  )
  # reframe() drops the groups; put them back, so autoplot() can tell the
  # groups (e.g., models) apart
  table <- dplyr::group_by(table, dplyr::across(dplyr::all_of(dplyr::group_vars(data))))
  class(table) <- c("cate_cal_df", class(table))
  table
}

# Split units into `bins` equal-size bins by estimate (bin 1 = smallest), as
# ntile() does, then move tied units to the lowest bin any of them landed in,
# so ties stay together, and number the bins left 1, 2, ... Per bin: group
# sizes, mean estimate, observed effect (treated mean - control mean), and its
# standard error. A bin missing a group gets NA.
cal_table_rows <- function(inputs, bins) {
  empty <- tibble::tibble(.bin = integer(), .n_treated = integer(),
                          .n_control = integer(), .mean_estimate = double(),
                          .observed = double(), .std_error = double())
  if (is.null(inputs) || length(inputs$estimate) == 0) {
    return(empty)
  }
  estimate <- inputs$estimate
  y <- inputs$y
  treated <- inputs$treated

  bin <- dplyr::ntile(estimate, bins)
  # Each distinct estimate's lowest bin: assigning in order of decreasing bin
  # means the lowest bin is written last, so it is the one kept
  distinct <- unique(estimate)
  index <- match(estimate, distinct)
  lowest <- integer(length(distinct))
  by_bin <- order(bin, decreasing = TRUE)
  lowest[index[by_bin]] <- bin[by_bin]
  bin <- lowest[index]
  bin <- match(bin, sort(unique(bin)))

  rows <- lapply(split(seq_along(estimate), bin), function(rows) {
    y_treated <- y[rows][treated[rows]]
    y_control <- y[rows][!treated[rows]]
    n_treated <- length(y_treated)
    n_control <- length(y_control)
    tibble::tibble(
      .n_treated     = n_treated,
      .n_control     = n_control,
      .mean_estimate = mean(estimate[rows]),
      .observed      = if (n_treated > 0 && n_control > 0) {
        mean(y_treated) - mean(y_control)
      } else {
        NA_real_
      },
      .std_error     = sqrt(stats::var(y_treated) / n_treated +
                              stats::var(y_control) / n_control)
    )
  })
  # split() orders the bins 1, 2, ...
  tibble::add_column(dplyr::bind_rows(rows), .bin = seq_along(rows), .before = 1)
}

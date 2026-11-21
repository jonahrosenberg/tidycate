#' Add estimated effects to data
#'
#' Returns `new_data` with each unit's estimated effect added as the first
#' column, `.pred_cate`, ready for the uplift metrics such as [qini_coef()].
#' Works for every learner's fit.
#'
#' @param x A fitted learner, from [fit()][fit.s_learner()] on any of
#'   [s_learner()], [t_learner()], [x_learner()], [r_learner()], or
#'   [dr_learner()].
#' @param new_data A data frame with the predictors the learner needs (see its
#'   `predict()` method). It doesn't need the treatment column, but keep it,
#'   along with the outcome, to score the estimates.
#' @param ... Not currently used.
#'
#' @return A tibble: `.pred_cate`, followed by the columns of `new_data`.
#'
#' @family uplift metrics
#' @inherit qini_coef examples
#' @export
augment.cate_fit <- function(x, new_data, ...) {
  check_dots_empty()
  dplyr::bind_cols(predict(x, new_data = new_data), new_data)
}

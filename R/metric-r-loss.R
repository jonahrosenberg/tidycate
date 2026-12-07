#' R-loss
#'
#' The R-loss of Nie and Wager (2021) scores estimated effects on held-out
#' data from a randomized experiment. Unlike [qini_coef()] and [uplift_at_k()],
#' which only check how the estimates rank units, it also checks their size:
#' a learner whose estimates are all twice too large can rank units perfectly,
#' but its R-loss is higher. Lower is better. It is a tool for comparing
#' learners, or one learner with different base models, on the same test set:
#' its value alone means little.
#'
#' @inheritParams qini_coef
#' @param truth The observed outcome column, unquoted: numeric, or a factor
#'   with two levels for a binary outcome. For `r_loss_vec()`, a vector.
#' @param estimate The estimated effect column, unquoted, such as `.pred_cate`.
#'   For `r_loss_vec()`, a numeric vector.
#' @param treatment The treatment column, unquoted (e.g., `treatment =
#'   emailed`), coded as in [fit()][fit.s_learner()]: numeric 0/1, logical, or a
#'   factor or character column with exactly two values. For `r_loss_vec()`, a
#'   vector.
#' @param outcome_pred The column of each unit's predicted outcome from a model
#'   that leaves out the treatment, unquoted (for `r_loss_vec()`, a numeric
#'   vector). The model must be fit on other data, such as the training set,
#'   and every learner being compared must be scored with the same predictions.
#'   For a binary outcome, the predicted probability of the event. See Details.
#' @param propensity The chance each unit had of being treated in the
#'   experiment, a single number between 0 and 1, such as `0.5` for a coin
#'   flip. Use the experiment's known value, even for a learner that estimated
#'   its own propensities.
#' @param std_error If `TRUE`, add the estimate's standard error and a
#'   confidence interval. `FALSE` (default) returns the estimate alone.
#' @param na_rm If `TRUE` (default), rows with a missing value in any of the
#'   four columns are dropped. If `FALSE`, missing values make the result `NA`.
#'
#' @details
#' For each unit, with observed outcome \eqn{Y}, treatment \eqn{W} (1 or 0),
#' estimated effect \eqn{\hat\tau}, predicted outcome \eqn{\hat m}
#' (`outcome_pred`), and propensity \eqn{e}, the loss is
#' \deqn{\big[(Y - \hat m) - (W - e)\,\hat\tau\big]^2,}{[(Y - m) - (W - e) tau]^2,}
#' and the R-loss is its mean. The R-learner ([r_learner()]) fits its effect
#' model by making this loss small on the training data; `r_loss()` scores any
#' learner's estimates on test data.
#'
#' Why it works: in a randomized experiment with a known propensity, a unit's
#' expected loss is \eqn{(m - \hat m)^2 + e(1 - e)(\hat\tau - \tau)^2} plus the
#' variance of its outcome, where \eqn{m} is the unit's true mean outcome and
#' \eqn{\tau} its true effect. Only the middle term depends on the learner, so
#' two learners' expected R-losses differ by \eqn{e(1 - e)} times the
#' difference in their squared PEHEs (the root mean squared error of the
#' estimates against the true effects). The R-loss ranks learners by accuracy
#' without the true effects, as long as every learner is scored with the same
#' `outcome_pred`.
#'
#' To get `outcome_pred`, fit an outcome model without the treatment (e.g., a
#' workflow with `spend ~ recency + history`) on the training data, predict the
#' test set, and add the predictions to it as a column before scoring. It must
#' never be fit on the outcomes being scored. A better model makes comparisons
#' less noisy, but a poor one adds no bias.
#'
#' With `std_error = TRUE`, the result adds the standard error (`.std_error`)
#' and a confidence interval (`.lower`, `.upper`). The R-loss is a mean over
#' units, so its standard error is the standard deviation of the units' losses
#' divided by the square root of their number. The interval is the estimate
#' plus or minus z standard errors, where z is the normal quantile for `level`
#' (1.96 for 95%). Most of that uncertainty is shared by every learner scored
#' on the same test set, so to compare learners, use [compare_metrics()],
#' whose paired standard errors are much smaller.
#'
#' `r_loss()` is a yardstick metric, so it can be combined with [qini_coef()]
#' and [uplift_at_k()] in [yardstick::metric_set()], which passes
#' `outcome_pred` and `propensity` on to it. A group of grouped data that lacks
#' treated or control units gets `NA`, with a warning.
#'
#' @return For `r_loss()`, a tibble with columns `.metric`, `.estimator`, and
#'   `.estimate`, and one row (one per group for grouped data). With `std_error
#'   = TRUE`, it also has `.std_error`, `.lower`, and `.upper`. For
#'   `r_loss_vec()`, a single number (it has no standard error).
#'
#' @references
#' Nie, X., & Wager, S. (2021). Quasi-oracle estimation of heterogeneous
#' treatment effects. *Biometrika*, 108(2), 299-319.
#' \doi{10.1093/biomet/asaa076}
#'
#' @seealso [compare_metrics()] to compare learners' R-losses with paired
#'   standard errors.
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
#' # The predicted outcome without the treatment: an outcome model fit on the
#' # training data (here the same workflow), added to the test set as m_hat
#' outcome_fit <- fit(wf, data = train)
#' test$m_hat <- predict(outcome_fit, new_data = test)$.pred
#'
#' scored <- augment(fitted, new_data = test)
#' r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
#'        outcome_pred = m_hat, propensity = 0.5, std_error = TRUE)
#'
#' # With the uplift metrics
#' metrics <- yardstick::metric_set(qini_coef, uplift_at_k, r_loss)
#' metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
#'         outcome_pred = m_hat, propensity = 0.5)
#' @export
r_loss <- function(data, ...) {
  UseMethod("r_loss")
}
r_loss <- yardstick::new_numeric_metric(
  r_loss,
  direction = "minimize",
  range = c(0, Inf)
)

#' @rdname r_loss
#' @export
r_loss.data.frame <- function(data, truth, estimate, treatment, outcome_pred, propensity,
                              treated_level = NULL, event_level = "first", na_rm = TRUE,
                              case_weights = NULL, std_error = FALSE, level = 0.95, ...) {
  if (missing(propensity)) {
    cli::cli_abort("{.arg propensity} is required.")
  }
  check_known_propensity(propensity)
  check_std_error_args(std_error, level)
  prepared <- prepare_columns(data, {{ truth }}, {{ estimate }}, {{ treatment }},
                              treated_level, event_level, na_rm,
                              case_weights_given = !quo_is_null(enquo(case_weights)))
  outcome_name <- select_one(data, {{ outcome_pred }}, "outcome_pred")
  check_outcome_pred(data[[outcome_name]], outcome_name)
  dplyr::summarize(
    data,
    .metric    = "r_loss",
    .estimator = "standard",
    r_loss_result(
      r_loss_inputs(dplyr::pick(dplyr::all_of(c(prepared$columns, outcome_name))),
                    prepared, outcome_name, na_rm),
      propensity, std_error, level
    )
  )
}

#' @rdname r_loss
#' @export
r_loss_vec <- function(truth, estimate, treatment, outcome_pred, propensity,
                       treated_level = NULL, event_level = "first", na_rm = TRUE,
                       case_weights = NULL, ...) {
  check_no_std_error(..., fn = "r_loss")
  if (missing(propensity)) {
    cli::cli_abort("{.arg propensity} is required.")
  }
  check_known_propensity(propensity)
  checked <- check_vec_inputs(truth, estimate, treatment, treated_level, event_level,
                              na_rm, case_weights_given = !is.null(case_weights))
  if (length(outcome_pred) != length(truth)) {
    cli::cli_abort(
      "{.arg outcome_pred} must have the same length as {.arg truth} ({length(truth)}), not {length(outcome_pred)}."
    )
  }
  check_outcome_pred(outcome_pred, "outcome_pred")
  prepared <- list(
    names   = c(truth = "truth", estimate = "estimate", treatment = "treatment"),
    checked = checked
  )
  columns <- list(truth = truth, estimate = estimate, treatment = treatment,
                  outcome_pred = outcome_pred)
  r_loss_result(r_loss_inputs(columns, prepared, "outcome_pred", na_rm),
                propensity, std_error = FALSE)$.estimate
}

# Checking the inputs --------------------------------------------------------

# The propensity: one known number strictly between 0 and 1, as in a
# completely randomized experiment (the other metrics assume the same)
check_known_propensity <- function(propensity, call = caller_env()) {
  ok <- is.numeric(propensity) && length(propensity) == 1 && !is.na(propensity) &&
    propensity > 0 && propensity < 1
  if (!ok) {
    cli::cli_abort(
      c(
        "{.arg propensity} must be a single number between 0 and 1, not {.val {propensity}}.",
        "i" = "It's the chance each unit had of being treated, such as 0.5 for a coin flip."
      ),
      call = call
    )
  }
}

check_outcome_pred <- function(outcome_pred, name, call = caller_env()) {
  if (!is.numeric(outcome_pred)) {
    cli::cli_abort(
      "The {.arg outcome_pred} column {.field {name}} must be numeric, not {.obj_type_friendly {outcome_pred}}.",
      call = call
    )
  }
}

# The calculations -----------------------------------------------------------

# One group's numbers: as convert_inputs() (outcome as numbers, treatment as
# TRUE/FALSE, estimates), plus the predicted outcomes. Rows with a missing
# value in any of the four columns are dropped (na_rm = TRUE) or make the
# result NULL (na_rm = FALSE), so the score is NA.
r_loss_inputs <- function(columns, prepared, outcome_name, na_rm) {
  names <- prepared$names
  truth        <- columns[[names[["truth"]]]]
  estimate     <- columns[[names[["estimate"]]]]
  treatment    <- columns[[names[["treatment"]]]]
  outcome_pred <- columns[[outcome_name]]

  missing <- is.na(truth) | is.na(estimate) | is.na(treatment) | is.na(outcome_pred)
  if (any(missing)) {
    if (!na_rm) {
      return(NULL)
    }
    truth        <- truth[!missing]
    estimate     <- estimate[!missing]
    treatment    <- treatment[!missing]
    outcome_pred <- outcome_pred[!missing]
  }
  inputs <- convert_inputs(truth, estimate, treatment, prepared$checked, na_rm)
  inputs$outcome_pred <- outcome_pred
  inputs
}

# Each unit's loss, [(Y - m_hat) - (W - e) * tau_hat]^2. `estimate` can be a
# matrix with one column per model (compare_metrics()).
r_losses <- function(y, treated, outcome_pred, estimate, propensity) {
  ((y - outcome_pred) - (treated - propensity) * estimate)^2
}

# One group's result: the R-loss, plus (with std_error = TRUE) its standard
# error, the standard deviation of the units' losses over sqrt(n), and the
# interval. NA without both treated and control units (with a warning), as
# for the other metrics.
r_loss_result <- function(inputs, propensity, std_error, level = 0.95) {
  if (is.null(inputs) || !has_both_groups(inputs, "The R-loss")) {
    return(metric_result(NA_real_, if (std_error) NA_real_, level))
  }
  losses <- r_losses(inputs$y, inputs$treated, inputs$outcome_pred, inputs$estimate,
                     propensity)
  estimate <- mean(losses)
  if (!std_error) {
    return(metric_result(estimate))
  }
  metric_result(estimate, stats::sd(losses) / sqrt(length(losses)), level)
}

#' Create an S-learner
#'
#' The S-learner ("single" learner) estimates the conditional average treatment
#' effect (CATE) with one outcome model that uses the treatment as a predictor.
#' Each unit's outcome is predicted twice, once as treated and once as control,
#' and the difference is the estimated effect.
#'
#' Because the treatment is just one predictor, the estimated effects can only
#' vary across units if the outcome model lets the treatment interact with other
#' predictors. A linear model needs explicit interaction terms (e.g.,
#' `spend ~ (recency + history) * emailed`); tree-based models can find
#' interactions on their own but may rarely split on the treatment, which pulls
#' the estimated effects toward zero.
#'
#' @param outcome_model An unfitted [workflows::workflow()] whose predictors
#'   include the treatment column. Its model can be a regression (numeric
#'   outcome) or a classification with two classes (binary outcome).
#'
#' @return An unfitted `s_learner` object, to be passed to
#'   [fit()][fit.s_learner()].
#'
#' @references
#' Künzel, S. R., Sekhon, J. S., Bickel, P. J., & Yu, B. (2019). Metalearners
#' for estimating heterogeneous treatment effects using machine learning.
#' *Proceedings of the National Academy of Sciences*, 116(10), 4156-4165.
#' \doi{10.1073/pnas.1804597116}
#'
#' @seealso [fit.s_learner()], [predict.s_learner_fit()], [x_learner()]
#'
#' @examples
#' # A small randomized email campaign: the email raises spending more for
#' # customers who bought recently
#' set.seed(1)
#' n <- 200
#' recency <- sample(1:12, n, replace = TRUE)
#' emailed <- rbinom(n, size = 1, prob = 0.5)
#' spend <- 20 - recency + emailed * (10 - 0.75 * recency) + rnorm(n, sd = 5)
#' emails <- data.frame(recency, emailed, spend)
#'
#' # The interaction lets the estimated effect vary with recency
#' wf <- workflows::workflow(spend ~ recency * emailed, parsnip::linear_reg())
#'
#' fitted <- s_learner(wf) |>
#'   fit(data = emails, treatment = emailed)
#'
#' predict(fitted, new_data = head(emails))
#' predict(fitted, new_data = head(emails), type = "potential_outcomes")
#' @export
s_learner <- function(outcome_model) {
  check_unfitted_workflow(outcome_model)

  structure(
    list(outcome_model = outcome_model),
    class = c("s_learner", "cate_learner")
  )
}

#' Fit an S-learner
#'
#' Checks the treatment column, checks that the outcome model uses the
#' treatment as a predictor, and fits the outcome model on `data`.
#'
#' @param object An `s_learner` object from [s_learner()].
#' @param data A data frame with the outcome, the predictors, and the treatment.
#' @param treatment The treatment column, unquoted (e.g., `treatment = emailed`).
#'   It can be numeric 0/1, logical, or a factor or character column with
#'   exactly two values.
#' @param treated_level For a factor or character treatment, the value that
#'   means treated. Required for those treatments and not allowed for 0/1 or
#'   `TRUE`/`FALSE` treatments, where 1 or `TRUE` means treated.
#' @param event_level For a binary outcome, whether the `"first"` (default) or
#'   `"second"` level of the outcome is the event whose probability the effect
#'   is about, following the yardstick convention. Ignored for numeric outcomes.
#' @param ... Not currently used.
#'
#' @details
#' Before the outcome model is fit, only the workflow's preprocessing (its
#' formula or recipe) is run, and `fit()` stops if the treatment is not among
#' the predictors or if preprocessing removed it. To check the second, the
#' preprocessing is run on up to 1,000 rows twice, once with everyone treated
#' and once with everyone in control: if the processed predictors are the
#' same, the treatment was removed. This way a mistake is caught before a
#' possibly slow model fit.
#'
#' After fitting, a warning is given if flipping the treatment does not change
#' any prediction on the training data. This means the model is ignoring the
#' treatment (for example, a tree that never splits on it), so every estimated
#' effect would be zero. To keep this cheap on large data, the first 1,000 rows
#' are checked first, and the rest only if none of their predictions change, so
#' every row is still checked before a warning is given.
#'
#' @return A fitted `s_learner_fit` object, to be passed to
#'   [predict()][predict.s_learner_fit()].
#'
#' @seealso [s_learner()], [predict.s_learner_fit()]
#' @inherit s_learner examples
#' @export
fit.s_learner <- function(object, data, treatment, treated_level = NULL,
                          event_level = c("first", "second"), ...) {
  check_dots_empty()
  event_level <- arg_match(event_level)
  if (missing(treatment)) {
    cli::cli_abort("{.arg treatment} is required, e.g. {.code treatment = emailed}.")
  }

  # Which column is the treatment (D1), and is it coded correctly (D2)?
  treatment_name <- select_treatment(data, {{ treatment }})
  values <- treatment_values(data[[treatment_name]], treatment_name, treated_level)

  # D3: the S-learner's outcome model must use the treatment as a predictor.
  # Run only the preprocessing (formula or recipe) first, so a problem is
  # caught before a possibly slow model fit.
  wf_pre <- workflows::.fit_pre(object$outcome_model, data)
  if (!treatment_name %in% predictor_names(wf_pre)) {
    cli::cli_abort(c(
      "The S-learner's outcome model must use {.field {treatment_name}} as a predictor.",
      "i" = "Add it to the workflow's formula or recipe."
    ))
  }
  if (!treatment_reaches_model(wf_pre, data, treatment_name, values)) {
    cli::cli_abort(c(
      "Preprocessing removed {.field {treatment_name}}, so the outcome model can't use it as a predictor.",
      "i" = "Check the workflow's formula or recipe for a term or step that drops it, such as {.code - {treatment_name}} or {.code step_rm({treatment_name})}."
    ))
  }

  # Numeric or binary outcome? For binary, which probability is the event?
  outcome <- outcome_info(wf_pre, event_level)

  # Fit the outcome model on all the data
  wf_fit <- fit(object$outcome_model, data = data)

  fitted <- structure(
    list(
      fit = wf_fit,
      treatment = treatment_name,
      treated_value = values$treated,
      control_value = values$control,
      mode = outcome$mode,
      event_column = outcome$event_column,
      # For print()
      outcome_name = outcome$name,
      event = outcome$event,
      n = group_counts(data[[treatment_name]] == values$treated),
      models = describe_models(object)
    ),
    class = c("s_learner_fit", "cate_fit")
  )

  # Warn if flipping the treatment never changes a prediction: the model is
  # ignoring the treatment, so every estimated effect would be zero
  if (!treatment_changes_predictions(fitted, data)) {
    cli::cli_warn(c(
      "The outcome model's predictions don't change with {.field {treatment_name}}.",
      "i" = "Every estimated effect will be zero: the model isn't using the treatment (for example, a tree that never splits on it)."
    ))
  }

  fitted
}

#' Predict effects from a fitted S-learner
#'
#' @param object A fitted `s_learner_fit` object from [fit()][fit.s_learner()].
#' @param new_data A data frame of units to predict for. It does not need to
#'   contain the treatment column.
#' @param type `"cate"` (default) for the estimated effect, or
#'   `"potential_outcomes"` for the predicted outcome under control and under
#'   treatment.
#' @param ... Not currently used.
#'
#' @return A tibble with one row per row of `new_data`: a `.pred_cate` column
#'   for `type = "cate"`, or `.pred_control` and `.pred_treated` columns for
#'   `type = "potential_outcomes"`. For binary outcomes these are probabilities
#'   of the event level, so `.pred_cate` is a difference in probabilities.
#'
#' @seealso [s_learner()], [fit.s_learner()]
#' @inherit s_learner examples
#' @export
predict.s_learner_fit <- function(object, new_data,
                                  type = c("cate", "potential_outcomes"), ...) {
  check_dots_empty()
  type <- arg_match(type)
  both <- predict_both_arms(object, new_data)

  if (type == "cate") {
    tibble::tibble(.pred_cate = both$.pred_treated - both$.pred_control)
  } else {
    both
  }
}

# Does flipping the treatment change any prediction on `data`? Checks the
# first `first` rows, then the rest only if none of those changed, so the
# answer is the same as checking every row at once: usually a model that uses
# the treatment shows it in the first rows, and only a model that seems to
# ignore it costs a prediction on all of `data`.
treatment_changes_predictions <- function(fitted, data, first = 1000) {
  changes <- function(rows) {
    both <- predict_both_arms(fitted, rows)
    !all(dplyr::near(both$.pred_treated, both$.pred_control))
  }
  if (changes(dplyr::slice_head(data, n = first))) {
    return(TRUE)
  }
  nrow(data) > first && changes(dplyr::slice_tail(data, n = nrow(data) - first))
}

# Predict every row twice with the one outcome model, once as treated and
# once as control
predict_both_arms <- function(object, new_data) {
  as_treated <- dplyr::mutate(new_data, !!object$treatment := object$treated_value)
  as_control <- dplyr::mutate(new_data, !!object$treatment := object$control_value)

  tibble::tibble(
    .pred_control = predict_outcome(object$fit, as_control, object$mode, object$event_column),
    .pred_treated = predict_outcome(object$fit, as_treated, object$mode, object$event_column)
  )
}

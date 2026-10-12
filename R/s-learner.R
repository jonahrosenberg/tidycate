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
#' @seealso [fit.s_learner()], [predict.s_learner_fit()]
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
  if (!inherits(outcome_model, "workflow")) {
    cli::cli_abort(
      "{.arg outcome_model} must be a workflow, not {.obj_type_friendly {outcome_model}}."
    )
  }
  if (workflows::is_trained_workflow(outcome_model)) {
    cli::cli_abort("{.arg outcome_model} must be an unfitted workflow.")
  }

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
#' the predictors or if a preprocessing step removed it. This way a mistake is
#' caught before a possibly slow model fit.
#'
#' After fitting, a warning is given if flipping the treatment does not change
#' any prediction on the training data. This means the model is ignoring the
#' treatment (for example, a tree that never splits on it), so every estimated
#' effect would be zero.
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
  treatment_name <- names(dplyr::select(data, {{ treatment }}))
  if (length(treatment_name) != 1) {
    cli::cli_abort("{.arg treatment} must select exactly one column.")
  }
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
  if (!any(grepl(treatment_name, processed_predictor_names(wf_pre), fixed = TRUE))) {
    cli::cli_abort(c(
      "Preprocessing removed {.field {treatment_name}}, so the outcome model can't use it as a predictor.",
      "i" = "Check the workflow's recipe for a step that drops or renames {.field {treatment_name}}."
    ))
  }

  # Fit the outcome model on all the data
  wf_fit <- fit(object$outcome_model, data = data)

  # Binary outcomes: which predicted-probability column is the event?
  mode <- hardhat::extract_spec_parsnip(wf_fit)$mode
  event_column <- NULL
  if (mode == "classification") {
    outcome_levels <- hardhat::extract_mold(wf_fit) |>
      purrr::pluck("blueprint", "ptypes", "outcomes", 1) |>
      levels()
    if (length(outcome_levels) != 2) {
      cli::cli_abort(
        "Classification outcomes must have exactly two levels, not {length(outcome_levels)}."
      )
    }
    event <- if (event_level == "first") outcome_levels[1] else outcome_levels[2]
    event_column <- paste0(".pred_", event)
  }

  fitted <- structure(
    list(
      fit = wf_fit,
      treatment = treatment_name,
      treated_value = values$treated,
      control_value = values$control,
      mode = mode,
      event_column = event_column
    ),
    class = c("s_learner_fit", "cate_fit")
  )

  # Warn if flipping the treatment never changes a prediction: the model is
  # ignoring the treatment, so every estimated effect would be zero
  both <- predict_both_arms(fitted, data)
  if (all(dplyr::near(both$.pred_treated, both$.pred_control))) {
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

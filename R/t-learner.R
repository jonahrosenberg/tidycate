#' Create a T-learner
#'
#' The T-learner ("two" learners) estimates the conditional average treatment
#' effect (CATE) by fitting the same outcome model twice: once on the treated
#' units and once on the control units. Each unit's outcome is predicted by
#' both models, and the difference is the estimated effect.
#'
#' Each model is fit within one treatment group, where the treatment is the
#' same for every row, so the outcome model must not use the treatment as a
#' predictor. Because the two models are separate, every part of the model can
#' differ between the groups, and the estimated effects can vary across units
#' without any interaction terms. The trade-off is that each model only sees
#' part of the data, so the estimates can be noisy when one group is small.
#'
#' @param outcome_model An unfitted [workflows::workflow()] whose predictors
#'   don't include the treatment column. Its model can be a regression (numeric
#'   outcome) or a classification with two classes (binary outcome).
#'
#' @return An unfitted `t_learner` object, to be passed to
#'   [fit()][fit.t_learner()].
#'
#' @references
#' Künzel, S. R., Sekhon, J. S., Bickel, P. J., & Yu, B. (2019). Metalearners
#' for estimating heterogeneous treatment effects using machine learning.
#' *Proceedings of the National Academy of Sciences*, 116(10), 4156-4165.
#' \doi{10.1073/pnas.1804597116}
#'
#' @seealso [fit.t_learner()], [predict.t_learner_fit()], [s_learner()],
#'   [x_learner()]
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
#' # The formula leaves out the treatment: fit() splits the data by it
#' wf <- workflows::workflow(spend ~ recency, parsnip::linear_reg())
#'
#' fitted <- t_learner(wf) |>
#'   fit(data = emails, treatment = emailed)
#'
#' predict(fitted, new_data = head(emails))
#' predict(fitted, new_data = head(emails), type = "potential_outcomes")
#' @export
t_learner <- function(outcome_model) {
  check_unfitted_workflow(outcome_model)

  structure(
    list(outcome_model = outcome_model),
    class = c("t_learner", "cate_learner")
  )
}

#' Fit a T-learner
#'
#' Checks the treatment column, checks that the outcome model doesn't use the
#' treatment as a predictor, and fits the outcome model separately on the
#' treated and the control units.
#'
#' @param object A `t_learner` object from [t_learner()].
#' @inheritParams fit.s_learner
#'
#' @details
#' Before any model is fit, only the workflow's preprocessing (its formula or
#' recipe) is run, and `fit()` stops if the treatment would reach the model.
#' To check, the preprocessing is run on up to 1,000 rows twice, once with
#' everyone treated and once with everyone in control: if the processed
#' predictors differ, the model would be using the treatment. Leave it out
#' with a formula such as `spend ~ . - emailed` or a recipe step such as
#' `recipes::step_rm(emailed)`.
#'
#' @return A fitted `t_learner_fit` object, to be passed to
#'   [predict()][predict.t_learner_fit()].
#'
#' @seealso [t_learner()], [predict.t_learner_fit()]
#' @inherit t_learner examples
#' @export
fit.t_learner <- function(object, data, treatment, treated_level = NULL,
                          event_level = c("first", "second"), ...) {
  check_dots_empty()
  event_level <- arg_match(event_level)
  if (missing(treatment)) {
    cli::cli_abort("{.arg treatment} is required, e.g. {.code treatment = emailed}.")
  }

  # Which column is the treatment (D1), and is it coded correctly (D2)?
  treatment_name <- select_treatment(data, {{ treatment }})
  values <- treatment_values(data[[treatment_name]], treatment_name, treated_level)

  # D3: the T-learner's outcome model must not use the treatment as a
  # predictor. Run only the preprocessing (formula or recipe) first, so a
  # problem is caught before any model is fit.
  wf_pre <- workflows::.fit_pre(object$outcome_model, data)
  if (treatment_reaches_model(wf_pre, data, treatment_name, values)) {
    outcome_name <- names(hardhat::extract_mold(wf_pre)$blueprint$ptypes$outcomes)
    cli::cli_abort(c(
      "The T-learner's outcome model can't use {.field {treatment_name}} as a predictor.",
      "i" = "The T-learner fits a separate model in each treatment group, where {.field {treatment_name}} is the same for every row.",
      "i" = "Leave it out of the formula (e.g., {.code {outcome_name} ~ . - {treatment_name}}) or the recipe (e.g., {.code step_rm({treatment_name})})."
    ))
  }

  # Numeric or binary outcome? For binary, which probability is the event?
  outcome <- outcome_info(wf_pre, event_level)

  # Fit the outcome model separately in each treatment group
  in_treated <- data[[treatment_name]] == values$treated
  fit_treated <- fit(object$outcome_model, data = data[in_treated, , drop = FALSE])
  fit_control <- fit(object$outcome_model, data = data[!in_treated, , drop = FALSE])

  structure(
    list(
      # One fitted workflow per treatment group, in a list so more groups can
      # be added later (D11)
      fits = list(control = fit_control, treated = fit_treated),
      treatment = treatment_name,
      treated_value = values$treated,
      control_value = values$control,
      mode = outcome$mode,
      event_column = outcome$event_column,
      # For print()
      outcome_name = outcome$name,
      event = outcome$event,
      n = group_counts(in_treated),
      models = describe_models(object)
    ),
    class = c("t_learner_fit", "cate_fit")
  )
}

#' Predict effects from a fitted T-learner
#'
#' Each unit's outcome is predicted by both treatment groups' models, so
#' `new_data` doesn't need the treatment column.
#'
#' @param object A fitted `t_learner_fit` object from [fit()][fit.t_learner()].
#' @inheritParams predict.s_learner_fit
#'
#' @inherit predict.s_learner_fit return
#'
#' @seealso [t_learner()], [fit.t_learner()]
#' @inherit t_learner examples
#' @export
predict.t_learner_fit <- function(object, new_data,
                                  type = c("cate", "potential_outcomes"), ...) {
  check_dots_empty()
  type <- arg_match(type)
  both <- tibble::tibble(
    .pred_control = predict_outcome(object$fits$control, new_data, object$mode, object$event_column),
    .pred_treated = predict_outcome(object$fits$treated, new_data, object$mode, object$event_column)
  )

  if (type == "cate") {
    tibble::tibble(.pred_cate = both$.pred_treated - both$.pred_control)
  } else {
    both
  }
}

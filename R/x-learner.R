#' Create an X-learner
#'
#' The X-learner estimates the conditional average treatment effect (CATE) in
#' four steps:
#'
#' 1. Fit the outcome model separately on the treated and the control units,
#'    as in the T-learner.
#' 2. Estimate each unit's own effect from its observed outcome and the other
#'    group's prediction for it: observed minus predicted for treated units,
#'    and predicted minus observed for control units.
#' 3. Fit an effect model to those estimated effects, separately in each
#'    group.
#' 4. Combine the two effect models' predictions, weighting the control
#'    group's effect model by the propensity (each unit's chance of being
#'    treated) and the treated group's by one minus the propensity.
#'
#' The control group's effect model is built from the treated group's outcome
#' model, so when few units are treated, that outcome model is the noisy one
#' and the propensity gives it little weight. The effect models can also be
#' simpler than the outcome model, which helps when the effect is simpler
#' than the outcome itself.
#'
#' @param outcome_model An unfitted [workflows::workflow()] whose predictors
#'   don't include the treatment column. Its model can be a regression (numeric
#'   outcome) or a classification with two classes (binary outcome).
#' @param effect_model A parsnip model specification for the effect models,
#'   such as [parsnip::linear_reg()], or `NULL` (default) to reuse
#'   `outcome_model`'s model, with a warning. The effect models use
#'   `outcome_model`'s formula or recipe, so give only the model, not a
#'   workflow; the predictors are encoded the way the effect model expects
#'   (see [fit.x_learner()]). Estimated effects are numbers, so this must be a
#'   regression model; a specification with no mode set is set to regression,
#'   with a warning. Required when the outcome is binary.
#' @param propensity Each unit's chance of being treated: a single number
#'   strictly between 0 and 1 when it is known (e.g., `0.5` in a 50/50
#'   randomized experiment), or an unfitted classification
#'   [workflows::workflow()] that predicts the treatment column. There is no
#'   default.
#'
#' @return An unfitted `x_learner` object, to be passed to
#'   [fit()][fit.x_learner()].
#'
#' @seealso [fit.x_learner()], [predict.x_learner_fit()], [t_learner()]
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
#' # The email was a 50/50 coin flip, so the propensity is known
#' fitted <- x_learner(wf, effect_model = parsnip::linear_reg(), propensity = 0.5) |>
#'   fit(data = emails, treatment = emailed)
#' predict(fitted, new_data = head(emails))
#'
#' # Or estimate the propensity with a classification workflow
#' propensity_wf <- workflows::workflow(emailed ~ recency, parsnip::logistic_reg())
#' estimated <- x_learner(
#'   wf,
#'   effect_model = parsnip::linear_reg(),
#'   propensity = propensity_wf
#' ) |>
#'   fit(data = emails, treatment = emailed)
#' predict(estimated, new_data = head(emails))
#' @export
x_learner <- function(outcome_model, effect_model = NULL, propensity) {
  check_unfitted_workflow(outcome_model)
  effect_model <- check_effect_model(effect_model, outcome_model)
  if (missing(propensity)) {
    cli::cli_abort(c(
      "{.arg propensity} is required.",
      "i" = "Use a number when the chance of treatment is known (e.g., {.code propensity = 0.5} for a 50/50 experiment), or a workflow that predicts the treatment."
    ))
  }
  check_propensity(propensity)

  # With no effect_model, reuse the outcome model's (D5). Last, so its
  # warning only appears once every check has passed.
  effect_model <- effect_model %||% default_effect_model(outcome_model)

  structure(
    list(outcome_model = outcome_model, effect_model = effect_model, propensity = propensity),
    class = c("x_learner", "cate_learner")
  )
}

#' Fit an X-learner
#'
#' Checks the treatment column and the workflows, fits the outcome model in
#' each treatment group, estimates each unit's effect, fits the effect model
#' in each group, and fits the propensity workflow if one was given.
#'
#' @param object An `x_learner` object from [x_learner()].
#' @inheritParams fit.s_learner
#'
#' @details
#' Before any model is fit, `fit()` checks that the treatment doesn't reach the
#' outcome model, as for [fit.t_learner()], and that a propensity workflow's
#' outcome is the treatment column.
#'
#' The effect models use the outcome model's formula or recipe, estimated on
#' each group's data with the effect model in place of the outcome model. A
#' formula therefore encodes the predictors the way the effect model expects:
#' dummy variables for a linear model or xgboost, factors left as they are for
#' a random forest. So, for example, a random forest outcome model can be
#' paired with an xgboost effect model. New data is run through the same
#' fitted preprocessing before the effect models predict. The outcome column
#' is never changed, so recipe steps on the outcome are safe. Because
#' each unit's estimated effect is matched to its own row, preprocessing that
#' removes rows (such as [recipes::step_naomit()]) isn't supported: remove
#' those rows from `data` first.
#'
#' A propensity workflow is a classification model, so it is fit with the
#' treatment converted to a factor (as [factor()] would convert it). If it uses
#' a recipe, create the recipe from data where the treatment is already a
#' factor.
#'
#' @return A fitted `x_learner_fit` object, to be passed to
#'   [predict()][predict.x_learner_fit()].
#'
#' @seealso [x_learner()], [predict.x_learner_fit()]
#' @inherit x_learner examples
#' @export
fit.x_learner <- function(object, data, treatment, treated_level = NULL,
                          event_level = c("first", "second"), ...) {
  check_dots_empty()
  event_level <- arg_match(event_level)
  if (missing(treatment)) {
    cli::cli_abort("{.arg treatment} is required, e.g. {.code treatment = emailed}.")
  }

  # Which column is the treatment (D1), and is it coded correctly (D2)?
  treatment_name <- select_treatment(data, {{ treatment }})
  values <- treatment_values(data[[treatment_name]], treatment_name, treated_level)

  # D3: the outcome model must not use the treatment as a predictor, as in the
  # T-learner. Run only the preprocessing first, so a problem is caught before
  # any model is fit.
  wf_pre <- workflows::.fit_pre(object$outcome_model, data)
  if (treatment_reaches_model(wf_pre, data, treatment_name, values)) {
    outcome_name <- names(hardhat::extract_mold(wf_pre)$blueprint$ptypes$outcomes)
    cli::cli_abort(c(
      "The X-learner's outcome model can't use {.field {treatment_name}} as a predictor.",
      "i" = "The X-learner fits a separate outcome model in each treatment group, where {.field {treatment_name}} is the same for every row.",
      "i" = "Leave it out of the formula (e.g., {.code {outcome_name} ~ . - {treatment_name}}) or the recipe (e.g., {.code step_rm({treatment_name})})."
    ))
  }

  # Numeric or binary outcome? For binary, which level is the event?
  outcome <- outcome_info(wf_pre, event_level)

  # D3 for the propensity workflow: its outcome must be the treatment.
  # Also checked before any model is fit.
  if (inherits(object$propensity, "workflow")) {
    propensity_data <- prepare_propensity(object$propensity, data, treatment_name)
  }

  in_treated <- data[[treatment_name]] == values$treated
  data_treated <- data[in_treated, , drop = FALSE]
  data_control <- data[!in_treated, , drop = FALSE]

  # D4: each group's effect model gets its own preprocessing, prepared before
  # any model is fit
  effect_pre_treated <- effect_preprocessing(object$outcome_model, object$effect_model, data_treated)
  effect_pre_control <- effect_preprocessing(object$outcome_model, object$effect_model, data_control)

  # Step 1: one outcome model per treatment group
  outcome_treated <- fit(object$outcome_model, data = data_treated)
  outcome_control <- fit(object$outcome_model, data = data_control)

  # Step 2: each unit's own effect, from its observed outcome and the other
  # group's prediction for it, always as treated minus control
  observed_treated <- observed_outcome(outcome_treated, outcome)
  observed_control <- observed_outcome(outcome_control, outcome)
  if (length(observed_treated) != nrow(data_treated) ||
      length(observed_control) != nrow(data_control)) {
    cli::cli_abort(c(
      "The X-learner can't use preprocessing that removes rows (e.g., {.code step_naomit()}).",
      "i" = "Remove those rows from {.arg data} before calling {.fn fit}."
    ))
  }
  effects_treated <- observed_treated -
    predict_outcome(outcome_control, data_treated, outcome$mode, outcome$event_column)
  effects_control <- predict_outcome(outcome_treated, data_control, outcome$mode, outcome$event_column) -
    observed_control

  # Step 3: one effect model per treatment group (D4)
  effect_treated <- fit_effect(object$effect_model, effect_pre_treated, effects_treated)
  effect_control <- fit_effect(object$effect_model, effect_pre_control, effects_control)

  # The propensity: the known number, or the workflow fit on all the data
  propensity <- object$propensity
  if (inherits(propensity, "workflow")) {
    propensity <- fit(propensity, data = propensity_data)
  }

  structure(
    list(
      # One fitted model per treatment group, in lists so more groups can be
      # added later (D11)
      outcome_fits = list(control = outcome_control, treated = outcome_treated),
      effect_fits = list(control = effect_control, treated = effect_treated),
      # Each effect model's fitted preprocessing, for processing new data
      effect_preprocessing = list(control = effect_pre_control, treated = effect_pre_treated),
      propensity = propensity,
      treatment = treatment_name,
      treated_value = values$treated,
      control_value = values$control,
      mode = outcome$mode,
      event_column = outcome$event_column
    ),
    class = c("x_learner_fit", "cate_fit")
  )
}

#' Predict effects from a fitted X-learner
#'
#' Combines the two treatment groups' effect models, weighting the control
#' group's by the propensity. `new_data` doesn't need the treatment column,
#' but it needs the propensity workflow's predictors if the propensity was
#' estimated.
#'
#' @param object A fitted `x_learner_fit` object from [fit()][fit.x_learner()].
#' @inheritParams predict.s_learner_fit
#' @param type Only `"cate"` (default), the estimated effect. The X-learner's
#'   estimate combines two effect models rather than subtracting two predicted
#'   outcomes, so it has no potential outcomes to return.
#'
#' @return A tibble with one row per row of `new_data` and one column,
#'   `.pred_cate`. For a binary outcome, it is a difference in probabilities of
#'   the event level.
#'
#' @seealso [x_learner()], [fit.x_learner()]
#' @inherit x_learner examples
#' @export
predict.x_learner_fit <- function(object, new_data, type = "cate", ...) {
  check_dots_empty()
  if (identical(type, "potential_outcomes")) {
    cli::cli_abort(c(
      "The X-learner doesn't predict potential outcomes.",
      "i" = "Its estimate combines two effect models instead of subtracting two outcome predictions, so there are no matching {.code .pred_control} and {.code .pred_treated}.",
      "i" = "Use {.code type = \"cate\"}, or a T-learner if you need potential outcomes."
    ))
  }
  type <- arg_match(type, "cate")

  effect_control <- predict_effect(object$effect_fits$control, object$effect_preprocessing$control, new_data)
  effect_treated <- predict_effect(object$effect_fits$treated, object$effect_preprocessing$treated, new_data)
  propensity <- predict_propensity(object$propensity, new_data, object$treated_value)

  tibble::tibble(.pred_cate = propensity * effect_control + (1 - propensity) * effect_treated)
}

# Check `effect_model` (design decisions D4 and D5) and return it, with its
# mode set to regression if it had none
check_effect_model <- function(effect_model, outcome_model, call = caller_env()) {
  if (is.null(effect_model)) {
    # D5: a binary outcome needs its own effect model, since effects are
    # numbers even when the outcome is yes/no
    if (hardhat::extract_spec_parsnip(outcome_model)$mode == "classification") {
      cli::cli_abort(
        c(
          "{.arg effect_model} is required when {.arg outcome_model} is a classification model.",
          "i" = "The effect models predict estimated effects (differences in predicted probability), which are numbers, so they need a regression model.",
          "i" = "For example: {.code effect_model = linear_reg()}."
        ),
        call = call
      )
    }
    return(NULL)
  }

  if (inherits(effect_model, "workflow")) {
    cli::cli_abort(
      c(
        "{.arg effect_model} must be a model specification, not a workflow.",
        "i" = "The effect models reuse {.arg outcome_model}'s preprocessing, so give only the model, e.g. {.code rand_forest()}."
      ),
      call = call
    )
  }
  if (!inherits(effect_model, "model_spec")) {
    cli::cli_abort(
      "{.arg effect_model} must be a model specification, such as {.code linear_reg()}, not {.obj_type_friendly {effect_model}}.",
      call = call
    )
  }
  # Estimated effects are always numbers, so regression is the only
  # sensible mode
  if (effect_model$mode == "unknown") {
    cli::cli_warn(c(
      "{.arg effect_model} had no mode, so it was set to {.val regression}.",
      "i" = "Effect models are always regressions: they predict estimated effects, which are numbers."
    ))
    effect_model <- parsnip::set_mode(effect_model, "regression")
  }
  if (effect_model$mode != "regression") {
    cli::cli_abort(
      c(
        "{.arg effect_model} must be a regression model, not {.val {effect_model$mode}}.",
        "i" = "The effect models predict estimated effects, which are numbers even when the outcome is binary."
      ),
      call = call
    )
  }
  effect_model
}

# The default effect model when `effect_model` is NULL: `outcome_model`'s own
# model specification (D5), with a warning saying so
default_effect_model <- function(outcome_model) {
  effect_model <- hardhat::extract_spec_parsnip(outcome_model)
  cli::cli_warn(c(
    "No {.arg effect_model} was given, so the effect models reuse {.arg outcome_model}'s model ({.fn {class(effect_model)[1]}}).",
    "i" = "Set {.arg effect_model} to choose it yourself, e.g. {.code effect_model = linear_reg()}."
  ))
  effect_model
}

# Each unit's observed outcome as a number, as its group's outcome model saw
# it after preprocessing: the value itself for a numeric outcome, or 1/0 for
# the event level of a binary outcome. Reading it from the processed data
# keeps it on the same scale as the predictions (e.g., after a recipe step on
# the outcome).
observed_outcome <- function(outcome_fit, outcome) {
  y <- hardhat::extract_mold(outcome_fit)$outcomes[[1]]
  if (outcome$mode == "regression") y else as.numeric(y == outcome$event)
}

# One group's preprocessing for its effect model (design decision D4): the
# outcome model's formula or recipe, estimated on `data` with the effect model
# swapped in. With a formula, workflows encodes the predictors for the model's
# engine (an lm gets an "(Intercept)" column and dummy variables, a random
# forest keeps factors as they are, xgboost gets one-hot columns), so this
# gives the effect model predictors it can use. Only preprocessing runs, and
# the outcome column is never touched, so this works for any formula or
# recipe, including one for a binary outcome.
effect_preprocessing <- function(outcome_model, effect_model, data) {
  workflows::.fit_pre(workflows::update_model(outcome_model, effect_model), data)
}

# Fit the effect model on one group's estimated effects, using that group's
# preprocessed predictors
fit_effect <- function(effect_spec, effect_pre, effects) {
  predictors <- hardhat::extract_mold(effect_pre)$predictors
  parsnip::fit_xy(effect_spec, x = predictors, y = effects)
}

# An effect model's predictions for new data, after running new_data through
# the same fitted preprocessing the effect model was trained on
predict_effect <- function(effect_fit, effect_pre, new_data) {
  blueprint <- hardhat::extract_mold(effect_pre)$blueprint
  predictors <- hardhat::forge(new_data, blueprint)$predictors
  predict(effect_fit, predictors)[[".pred"]]
}

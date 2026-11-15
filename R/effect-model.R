# Helpers for the effect models of the X-, R-, and DR-learners. `n_models` is
# how many effect models the learner fits (2 for the X-learner, one per
# treatment group; 1 for the R- and DR-learners), so messages use the right
# wording.

# Check `effect_model` (design decisions D4 and D5) and return it, with its
# mode set to regression if it had none. Returns NULL if it is NULL and the
# outcome is numeric, so the caller can fall back on default_effect_model()
# once all its other checks have passed.
check_effect_model <- function(effect_model, outcome_model, n_models, call = caller_env()) {
  if (is.null(effect_model)) {
    # D5: a binary outcome needs its own effect model, since effects are
    # numbers even when the outcome is yes/no
    if (hardhat::extract_spec_parsnip(outcome_model)$mode == "classification") {
      cli::cli_abort(
        c(
          "{.arg effect_model} is required when {.arg outcome_model} is a classification model.",
          "i" = "{cli::qty(n_models)}The effect model{?s} predict{?s/} estimated effects (differences in predicted probability), which are numbers, so {?it needs/they need} a regression model.",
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
        "i" = "{cli::qty(n_models)}The effect model{?s} reuse{?s/} {.arg outcome_model}'s preprocessing, so give only the model, e.g. {.code rand_forest()}."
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
        "i" = "{cli::qty(n_models)}The effect model{?s} predict{?s/} estimated effects, which are numbers even when the outcome is binary."
      ),
      call = call
    )
  }
  effect_model
}

# The default effect model when `effect_model` is NULL: `outcome_model`'s own
# model specification (D5), with a warning saying so
default_effect_model <- function(outcome_model, n_models) {
  effect_model <- hardhat::extract_spec_parsnip(outcome_model)
  cli::cli_warn(c(
    "{cli::qty(n_models)}No {.arg effect_model} was given, so the effect model{?s} reuse{?s/} {.arg outcome_model}'s model ({.fn {class(effect_model)[1]}}).",
    "i" = "Set {.arg effect_model} to choose it yourself, e.g. {.code effect_model = linear_reg()}."
  ))
  effect_model
}

# Preprocessing for an effect model (design decision D4): the outcome model's
# formula or recipe, estimated on `data` with the effect model swapped in.
# With a formula, workflows encodes the predictors for the model's engine (an
# lm gets an "(Intercept)" column and dummy variables, a random forest keeps
# factors as they are, xgboost gets one-hot columns), so this gives the effect
# model predictors it can use. Only preprocessing runs, and the outcome column
# is never touched, so this works for any formula or recipe, including one for
# a binary outcome.
effect_preprocessing <- function(outcome_model, effect_model, data) {
  workflows::.fit_pre(workflows::update_model(outcome_model, effect_model), data)
}

# Fit an effect model to estimated effects (or pseudo-outcomes), using the
# preprocessed predictors, with case weights if `weights` is given
fit_effect <- function(effect_spec, effect_pre, effects, weights = NULL) {
  predictors <- hardhat::extract_mold(effect_pre)$predictors
  if (is.null(weights)) {
    parsnip::fit_xy(effect_spec, x = predictors, y = effects)
  } else {
    parsnip::fit_xy(
      effect_spec,
      x = predictors,
      y = effects,
      case_weights = hardhat::importance_weights(weights)
    )
  }
}

# An effect model's predictions for new data, after running new_data through
# the same fitted preprocessing the effect model was trained on
predict_effect <- function(effect_fit, effect_pre, new_data) {
  blueprint <- hardhat::extract_mold(effect_pre)$blueprint
  predictors <- hardhat::forge(new_data, blueprint)$predictors
  predict(effect_fit, predictors)[[".pred"]]
}

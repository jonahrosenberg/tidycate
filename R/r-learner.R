#' Create an R-learner
#'
#' The R-learner (Nie and Wager, 2021) estimates the conditional average
#' treatment effect (CATE) from residuals, in three steps:
#'
#' 1. Cross-fit two models: the outcome model, which predicts the outcome from
#'    the features alone (without the treatment), and the propensity, each
#'    unit's chance of being treated. Each unit's predictions come from models
#'    fit without it.
#' 2. Compute each unit's residuals: its outcome minus the predicted outcome,
#'    and its treatment (1 or 0) minus its propensity. Their ratio, the
#'    pseudo-outcome, is the unit's effect plus noise.
#' 3. Fit an effect model to the pseudo-outcomes, weighting each unit by its
#'    squared treatment residual. This minimizes the R-loss, the squared error
#'    of predicting the outcome residual from the effect times the treatment
#'    residual.
#'
#' Subtracting the predicted outcome removes the part of the outcome that
#' doesn't depend on the treatment, which makes the pseudo-outcomes much less
#' noisy, and working with residuals makes the estimated effects less
#' sensitive to errors in the outcome and propensity models. The
#' pseudo-outcomes are still noisy, so a simpler effect model than the outcome
#' model often works better.
#'
#' @param outcome_model An unfitted [workflows::workflow()] that predicts the
#'   outcome from the features, without the treatment column. Its model can be
#'   a regression (numeric outcome) or a classification with two classes
#'   (binary outcome).
#' @param effect_model A parsnip model specification for the effect model, such
#'   as [parsnip::linear_reg()], or `NULL` (default) to reuse `outcome_model`'s
#'   model, with a warning. The effect model uses `outcome_model`'s formula or
#'   recipe, so give only the model, not a workflow; the predictors are encoded
#'   the way the effect model expects (see [fit.r_learner()]). Effects are
#'   numbers, so this must be a regression model; a specification with no mode
#'   set is set to regression, with a warning. Required when the outcome is
#'   binary. Its engine must accept case weights unless `propensity` is 0.5.
#' @param propensity Each unit's chance of being treated: a single number
#'   strictly between 0 and 1 when it is known (e.g., `0.5` in a 50/50
#'   randomized experiment), or an unfitted classification
#'   [workflows::workflow()] that predicts the treatment column. There is no
#'   default.
#'
#' @return An unfitted `r_learner` object, to be passed to
#'   [fit()][fit.r_learner()].
#'
#' @references
#' Nie, X., & Wager, S. (2021). Quasi-oracle estimation of heterogeneous
#' treatment effects. *Biometrika*, 108(2), 299-319.
#' \doi{10.1093/biomet/asaa076}
#'
#' @seealso [fit.r_learner()], [predict.r_learner_fit()], [x_learner()],
#'   [dr_learner()]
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
#' # The outcome model predicts spending without the treatment
#' wf <- workflows::workflow(spend ~ recency, parsnip::linear_reg())
#'
#' # The email was a 50/50 coin flip, so the propensity is known. fit() makes
#' # random cross-fitting folds, so set the seed for reproducible results.
#' set.seed(2)
#' fitted <- r_learner(wf, effect_model = parsnip::linear_reg(), propensity = 0.5) |>
#'   fit(data = emails, treatment = emailed)
#' predict(fitted, new_data = head(emails))
#'
#' # Or estimate the propensity with a classification workflow
#' propensity_wf <- workflows::workflow(emailed ~ recency, parsnip::logistic_reg())
#' set.seed(2)
#' estimated <- r_learner(
#'   wf,
#'   effect_model = parsnip::linear_reg(),
#'   propensity = propensity_wf
#' ) |>
#'   fit(data = emails, treatment = emailed)
#' predict(estimated, new_data = head(emails))
#' @export
r_learner <- function(outcome_model, effect_model = NULL, propensity) {
  check_unfitted_workflow(outcome_model)
  effect_model <- check_effect_model(effect_model, outcome_model, n_models = 1)
  if (missing(propensity)) {
    cli::cli_abort(c(
      "{.arg propensity} is required.",
      "i" = "Use a number when the chance of treatment is known (e.g., {.code propensity = 0.5} for a 50/50 experiment), or a workflow that predicts the treatment."
    ))
  }
  check_propensity(propensity)

  # With no effect_model, reuse the outcome model's (D5). Last, so its
  # warning only appears once every check has passed.
  effect_model <- effect_model %||% default_effect_model(outcome_model, n_models = 1)

  structure(
    list(outcome_model = outcome_model, effect_model = effect_model, propensity = propensity),
    class = c("r_learner", "cate_learner")
  )
}

#' Fit an R-learner
#'
#' Checks the treatment column and the workflows, cross-fits the outcome model
#' and (if it is a workflow) the propensity, computes each unit's
#' pseudo-outcome and weight, and fits the effect model.
#'
#' @param object An `r_learner` object from [r_learner()].
#' @inheritParams fit.s_learner
#' @param folds The cross-fitting folds: a whole number of folds (default 5),
#'   made with [rsample::vfold_cv()] so that each fold has a similar share of
#'   treated units, or an rsample object built from `data` that holds out every
#'   row exactly once, such as one from [rsample::vfold_cv()] or
#'   [rsample::group_vfold_cv()]. Making folds uses the random number
#'   generator, so call [set.seed()] first for reproducible results.
#'
#' @details
#' Before any model is fit, `fit()` checks that the treatment doesn't reach the
#' outcome model, as for [fit.t_learner()]: the outcome model predicts the
#' outcome from the features alone, so that the treatment's effect is left in
#' the residuals. It also checks that a propensity workflow's outcome is the
#' treatment column, that the effect model's engine accepts case weights when
#' they are needed, and that `folds` is valid.
#'
#' Cross-fitting: for each fold, the outcome model (and a propensity workflow)
#' is fit on the other folds and predicts the units in that fold. A known
#' propensity is used as is.
#'
#' Each unit's pseudo-outcome is its outcome residual divided by its treatment
#' residual, and its weight is the squared treatment residual, rescaled so the
#' weights average 1. With a propensity of 0.5 every weight is equal, so the
#' effect model is fit without weights and any engine can be used; otherwise
#' its engine must accept case weights. `fit()` warns when any propensity is
#' below 0.01 or above 0.99, since those units' pseudo-outcomes can be
#' extreme, and stops if any is exactly 0 or 1. Propensities are never clipped.
#' With a propensity workflow, the fit keeps each unit's cross-fitted
#' propensity, so [plot_overlap()] can show them.
#'
#' The effect model uses the outcome model's formula or recipe, estimated on
#' all of `data` with the effect model in place of the outcome model. A
#' formula therefore encodes the predictors the way the effect model expects:
#' dummy variables for a linear model or xgboost, factors left as they are for
#' a random forest. New data is run through the same fitted preprocessing
#' before the effect model predicts.
#'
#' Each unit's residual is matched to its own row, so preprocessing that
#' removes rows (such as [recipes::step_naomit()]) isn't supported: remove
#' those rows from `data` first. Recipe steps on the outcome should use
#' `skip = TRUE`, as recipes recommends. Avoid outcome steps that learn from
#' the data, such as normalizing the outcome: they would be estimated within
#' each fold for the predicted outcomes but on all of `data` for the observed
#' outcomes.
#'
#' A propensity workflow is a classification model, so it is fit with the
#' treatment converted to a factor (as [factor()] would convert it). If it uses
#' a recipe, create the recipe from data where the treatment is already a
#' factor.
#'
#' @return A fitted `r_learner_fit` object, to be passed to
#'   [predict()][predict.r_learner_fit()].
#'
#' @seealso [r_learner()], [predict.r_learner_fit()]
#' @inherit r_learner examples
#' @export
fit.r_learner <- function(object, data, treatment, treated_level = NULL,
                          event_level = c("first", "second"), folds = 5, ...) {
  check_dots_empty()
  event_level <- arg_match(event_level)
  if (missing(treatment)) {
    cli::cli_abort("{.arg treatment} is required, e.g. {.code treatment = emailed}.")
  }

  # Which column is the treatment (D1), and is it coded correctly (D2)?
  treatment_name <- select_treatment(data, {{ treatment }})
  values <- treatment_values(data[[treatment_name]], treatment_name, treated_level)

  # D3: the outcome model must not use the treatment as a predictor. Run only
  # the preprocessing first, so a problem is caught before any model is fit.
  wf_pre <- workflows::.fit_pre(object$outcome_model, data)
  if (treatment_reaches_model(wf_pre, data, treatment_name, values)) {
    outcome_name <- names(hardhat::extract_mold(wf_pre)$blueprint$ptypes$outcomes)
    cli::cli_abort(c(
      "The R-learner's outcome model can't use {.field {treatment_name}} as a predictor.",
      "i" = "It predicts the outcome from the features alone, so that the treatment's effect is left in the residuals.",
      "i" = "Leave it out of the formula (e.g., {.code {outcome_name} ~ . - {treatment_name}}) or the recipe (e.g., {.code step_rm({treatment_name})})."
    ))
  }

  # Numeric or binary outcome? For binary, which level is the event?
  outcome <- outcome_info(wf_pre, event_level)

  # Each unit's observed outcome, on the scale of the outcome model's
  # predictions. The residuals line up row by row with `data`.
  observed <- observed_outcome(wf_pre, outcome)
  if (length(observed) != nrow(data)) {
    cli::cli_abort(c(
      "The R-learner can't use preprocessing that removes rows (e.g., {.code step_naomit()}).",
      "i" = "Remove those rows from {.arg data} before calling {.fn fit}."
    ))
  }

  # D3 for the propensity workflow: its outcome must be the treatment
  if (inherits(object$propensity, "workflow")) {
    propensity_data <- prepare_propensity(object$propensity, data, treatment_name)
  }

  # The weights are all equal only with a known propensity of exactly 0.5;
  # otherwise the effect model's engine must accept case weights
  equal_weights <- is.numeric(object$propensity) && object$propensity == 0.5
  if (!equal_weights && !parsnip::case_weights_allowed(object$effect_model)) {
    cli::cli_abort(c(
      "The effect model's engine ({.val {object$effect_model$engine}}) can't use case weights, which the R-learner needs here.",
      "i" = "Each unit's weight is (treatment - propensity)^2, so the weights differ unless the propensity is exactly 0.5.",
      "i" = "Choose an effect model whose engine supports case weights, e.g. {.code linear_reg()} or {.code rand_forest()}."
    ))
  }

  # D4: the effect model's own preprocessing, and the folds (D8), both before
  # any model is fit
  effect_pre <- effect_preprocessing(object$outcome_model, object$effect_model, data)
  folds <- make_folds(folds, data, treatment_name)

  # Step 1: cross-fitted predicted outcomes and propensities
  predicted <- cross_fit(object$outcome_model, data, folds, outcome$mode, outcome$event_column)
  propensity <- if (is.numeric(object$propensity)) {
    rep(object$propensity, nrow(data))
  } else {
    cross_fit(
      object$propensity, propensity_data, folds,
      mode = "classification",
      event_column = paste0(".pred_", values$treated)
    )
  }
  warn_extreme_propensity(propensity)
  check_propensity_bounds(propensity)

  # Step 2: residuals and pseudo-outcomes. The outcome residual is about
  # effect * treatment residual + noise, so their ratio is the unit's effect
  # plus noise.
  treated <- as.numeric(data[[treatment_name]] == values$treated)
  outcome_resid <- observed - predicted
  treatment_resid <- treated - propensity
  pseudo_outcome <- outcome_resid / treatment_resid

  # Step 3: the effect model, weighted by the squared treatment residuals,
  # rescaled to average 1 (which doesn't change the R-loss's minimizer, and
  # keeps engines whose regularization depends on the weights' scale, such as
  # xgboost, close to their unweighted behavior)
  weights <- NULL
  if (!equal_weights) {
    weights <- treatment_resid^2 / mean(treatment_resid^2)
  }
  effect_fit <- fit_effect(object$effect_model, effect_pre, pseudo_outcome, weights)

  structure(
    list(
      effect_fit = effect_fit,
      # The effect model's fitted preprocessing, for processing new data
      effect_preprocessing = effect_pre,
      treatment = treatment_name,
      treated_value = values$treated,
      control_value = values$control,
      mode = outcome$mode,
      event_column = outcome$event_column,
      # For print(), from values already computed above
      outcome_name = outcome$name,
      event = outcome$event,
      n = group_counts(treated),
      models = describe_models(object),
      folds = describe_folds(folds),
      propensity_estimates = if (inherits(object$propensity, "workflow")) {
        summarize_propensity(propensity)
      },
      # For plot_overlap(): each training unit's cross-fitted propensity and
      # treatment
      propensities = if (inherits(object$propensity, "workflow")) {
        stored_propensities(propensity, data, treatment_name)
      }
    ),
    class = c("r_learner_fit", "cate_fit")
  )
}

#' Predict effects from a fitted R-learner
#'
#' Predicts each unit's effect from the effect model. `new_data` needs only
#' the outcome model's predictors: not the treatment column, and not the
#' propensity workflow's predictors.
#'
#' @param object A fitted `r_learner_fit` object from [fit()][fit.r_learner()].
#' @inheritParams predict.s_learner_fit
#' @param type Only `"cate"` (default), the estimated effect. The R-learner's
#'   effect model is fit directly to pseudo-outcomes, so it has no potential
#'   outcomes to return.
#'
#' @return A tibble with one row per row of `new_data` and one column,
#'   `.pred_cate`. For a binary outcome, it is a difference in probabilities of
#'   the event level.
#'
#' @seealso [r_learner()], [fit.r_learner()]
#' @inherit r_learner examples
#' @export
predict.r_learner_fit <- function(object, new_data, type = "cate", ...) {
  check_dots_empty()
  if (identical(type, "potential_outcomes")) {
    cli::cli_abort(c(
      "The R-learner doesn't predict potential outcomes.",
      "i" = "Its effect model is fit directly to pseudo-outcomes, so there are no matching {.code .pred_control} and {.code .pred_treated}.",
      "i" = "Use {.code type = \"cate\"}, or a T-learner if you need potential outcomes."
    ))
  }
  type <- arg_match(type, "cate")

  tibble::tibble(
    .pred_cate = predict_effect(object$effect_fit, object$effect_preprocessing, new_data)
  )
}

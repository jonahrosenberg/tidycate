#' Create a DR-learner
#'
#' The DR-learner (Kennedy, 2023), or doubly robust learner, estimates the
#' conditional average treatment effect (CATE) in three steps:
#'
#' 1. Cross-fit the outcome model separately in each treatment group, so every
#'    unit gets two predicted outcomes, one if treated and one if control, and
#'    cross-fit the propensity, each unit's chance of being treated. Each
#'    unit's predictions come from models fit without it.
#' 2. Compute each unit's pseudo-outcome: the difference between its two
#'    predicted outcomes, plus a correction from its observed outcome, its
#'    residual from its own group's model divided by its chance of being in
#'    that group.
#' 3. Fit an effect model to the pseudo-outcomes.
#'
#' The pseudo-outcome is doubly robust: averaged over units with the same
#' features, it equals the true effect if either the outcome models or the
#' propensity is correct. With a known propensity, as in a randomized
#' experiment, the pseudo-outcomes are centered on the true effects however
#' well the outcome models fit; better outcome models make them less noisy.
#' They are still noisy, so a simpler effect model than the outcome model
#' often works better.
#'
#' @param outcome_model An unfitted [workflows::workflow()] that predicts the
#'   outcome from the features, without the treatment column. It is fit
#'   separately on the treated and the control units. Its model can be a
#'   regression (numeric outcome) or a classification with two classes (binary
#'   outcome).
#' @param effect_model A parsnip model specification for the effect model, such
#'   as [parsnip::linear_reg()], or `NULL` (default) to reuse `outcome_model`'s
#'   model, with a warning. The effect model uses `outcome_model`'s formula or
#'   recipe, so give only the model, not a workflow; the predictors are encoded
#'   the way the effect model expects (see [fit.dr_learner()]). Effects are
#'   numbers, so this must be a regression model; a specification with no mode
#'   set is set to regression, with a warning. Required when the outcome is
#'   binary.
#' @param propensity Each unit's chance of being treated: a single number
#'   strictly between 0 and 1 when it is known (e.g., `0.5` in a 50/50
#'   randomized experiment), or an unfitted classification
#'   [workflows::workflow()] that predicts the treatment column. There is no
#'   default.
#'
#' @return An unfitted `dr_learner` object, to be passed to
#'   [fit()][fit.dr_learner()].
#'
#' @references
#' Kennedy, E. H. (2023). Towards optimal doubly robust estimation of
#' heterogeneous causal effects. *Electronic Journal of Statistics*, 17(2),
#' 3008-3049. \doi{10.1214/23-EJS2157}
#'
#' @seealso [fit.dr_learner()], [predict.dr_learner_fit()], [r_learner()],
#'   [t_learner()]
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
#' # The outcome model predicts spending without the treatment; it is fit
#' # separately on the emailed and the not-emailed customers
#' wf <- workflows::workflow(spend ~ recency, parsnip::linear_reg())
#'
#' # The email was a 50/50 coin flip, so the propensity is known. fit() makes
#' # random cross-fitting folds, so set the seed for reproducible results.
#' set.seed(2)
#' fitted <- dr_learner(wf, effect_model = parsnip::linear_reg(), propensity = 0.5) |>
#'   fit(data = emails, treatment = emailed)
#' predict(fitted, new_data = head(emails))
#'
#' # Or estimate the propensity with a classification workflow
#' propensity_wf <- workflows::workflow(emailed ~ recency, parsnip::logistic_reg())
#' set.seed(2)
#' estimated <- dr_learner(
#'   wf,
#'   effect_model = parsnip::linear_reg(),
#'   propensity = propensity_wf
#' ) |>
#'   fit(data = emails, treatment = emailed)
#' predict(estimated, new_data = head(emails))
#' @export
dr_learner <- function(outcome_model, effect_model = NULL, propensity) {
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
    class = c("dr_learner", "cate_learner")
  )
}

#' Fit a DR-learner
#'
#' Checks the treatment column and the workflows, cross-fits the outcome model
#' in each treatment group and (if it is a workflow) the propensity, computes
#' each unit's pseudo-outcome, and fits the effect model.
#'
#' @param object A `dr_learner` object from [dr_learner()].
#' @inheritParams fit.r_learner
#'
#' @details
#' Before any model is fit, `fit()` checks that the treatment doesn't reach the
#' outcome model, as for [fit.t_learner()]: the outcome model is fit separately
#' in each treatment group, where the treatment is the same for every unit. It
#' also checks that a propensity workflow's outcome is the treatment column,
#' that `folds` is valid, and that every fold's training rows (the other folds)
#' include both treated and control units.
#'
#' Cross-fitting: for each fold, the outcome model is fit on the other folds
#' twice, once on their treated units and once on their control units, and both
#' fits predict every unit in the fold. A propensity workflow is fit on the
#' other folds too. A known propensity is used as is.
#'
#' Each unit's pseudo-outcome is its predicted outcome if treated minus its
#' predicted outcome if control, plus its residual from its own group's
#' outcome model, divided by its propensity (treated units) or by 1 minus its
#' propensity (control units). The effect model is fit to all units'
#' pseudo-outcomes at once, without weights, so any engine can be used.
#' (Kennedy, 2023, instead fits the effect model on a separate sample from the
#' outcome and propensity models, optionally swapping the samples and averaging
#' the two estimates.) `fit()` warns when any propensity is below 0.01 or above
#' 0.99, since those units' pseudo-outcomes can be extreme, and stops if any is
#' exactly 0 or 1. Propensities are never clipped. With a propensity
#' workflow, the fit keeps each unit's cross-fitted propensity, so
#' [plot_overlap()] can show them.
#'
#' The effect model uses the outcome model's formula or recipe, estimated on
#' all of `data` with the effect model in place of the outcome model. A
#' formula therefore encodes the predictors the way the effect model expects:
#' dummy variables for a linear model or xgboost, factors left as they are for
#' a random forest. New data is run through the same fitted preprocessing
#' before the effect model predicts.
#'
#' Each unit's pseudo-outcome is matched to its own row, so preprocessing that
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
#' @return A fitted `dr_learner_fit` object, to be passed to
#'   [predict()][predict.dr_learner_fit()].
#'
#' @seealso [dr_learner()], [predict.dr_learner_fit()]
#' @inherit dr_learner examples
#' @export
fit.dr_learner <- function(object, data, treatment, treated_level = NULL,
                           event_level = c("first", "second"), folds = 5, ...) {
  check_dots_empty()
  event_level <- arg_match(event_level)
  if (missing(treatment)) {
    cli::cli_abort("{.arg treatment} is required, e.g. {.code treatment = emailed}.")
  }

  # Which column is the treatment (D1), and is it coded correctly (D2)?
  treatment_name <- select_treatment(data, {{ treatment }})
  values <- treatment_values(data[[treatment_name]], treatment_name, treated_level)
  treated <- data[[treatment_name]] == values$treated

  # D3: the outcome model is fit separately in each treatment group, so it
  # must not use the treatment as a predictor. Run only the preprocessing
  # first, so a problem is caught before any model is fit.
  wf_pre <- workflows::.fit_pre(object$outcome_model, data)
  if (treatment_reaches_model(wf_pre, data, treatment_name, values)) {
    outcome_name <- names(hardhat::extract_mold(wf_pre)$blueprint$ptypes$outcomes)
    cli::cli_abort(c(
      "The DR-learner's outcome model can't use {.field {treatment_name}} as a predictor.",
      "i" = "The DR-learner fits a separate outcome model in each treatment group, where {.field {treatment_name}} is the same for every row.",
      "i" = "Leave it out of the formula (e.g., {.code {outcome_name} ~ . - {treatment_name}}) or the recipe (e.g., {.code step_rm({treatment_name})})."
    ))
  }

  # Numeric or binary outcome? For binary, which level is the event?
  outcome <- outcome_info(wf_pre, event_level)

  # Each unit's observed outcome, on the scale of the outcome model's
  # predictions. The pseudo-outcomes line up row by row with `data`.
  observed <- observed_outcome(wf_pre, outcome)
  if (length(observed) != nrow(data)) {
    cli::cli_abort(c(
      "The DR-learner can't use preprocessing that removes rows (e.g., {.code step_naomit()}).",
      "i" = "Remove those rows from {.arg data} before calling {.fn fit}."
    ))
  }

  # D3 for the propensity workflow: its outcome must be the treatment
  if (inherits(object$propensity, "workflow")) {
    propensity_data <- prepare_propensity(object$propensity, data, treatment_name)
  }

  # D4: the effect model's own preprocessing, and the folds (D8), all before
  # any model is fit. Each fold's outcome models are fit on the other folds'
  # treated and control units, so those need both groups.
  effect_pre <- effect_preprocessing(object$outcome_model, object$effect_model, data)
  folds <- make_folds(folds, data, treatment_name)
  check_folds_have_both_groups(folds, treated, treatment_name)

  # Step 1: cross-fitted predicted outcomes in each group, and propensities.
  # Each group's model predicts every held-out unit, whichever group it is in.
  predicted_treated <- cross_fit(
    object$outcome_model, data, folds, outcome$mode, outcome$event_column,
    fit_rows = treated
  )
  predicted_control <- cross_fit(
    object$outcome_model, data, folds, outcome$mode, outcome$event_column,
    fit_rows = !treated
  )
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
  # The formula below divides by both the propensity and 1 minus it for every
  # unit (the other group's term is multiplied by 0, but 0 / 0 is still NaN),
  # so neither can be 0
  check_propensity_bounds(propensity)

  # Step 2: pseudo-outcomes. The difference in predicted outcomes is the
  # T-learner's estimate; the correction adds each unit's residual from its
  # own group's model, divided by its chance of being in that group. With the
  # right propensity, the corrections cancel the outcome models' errors on
  # average.
  pseudo_outcome <- predicted_treated - predicted_control +
    treated * (observed - predicted_treated) / propensity -
    (1 - treated) * (observed - predicted_control) / (1 - propensity)

  # Step 3: the effect model, fit once to all units' pseudo-outcomes, without
  # weights
  effect_fit <- fit_effect(object$effect_model, effect_pre, pseudo_outcome)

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
    class = c("dr_learner_fit", "cate_fit")
  )
}

#' Predict effects from a fitted DR-learner
#'
#' Predicts each unit's effect from the effect model. `new_data` needs only
#' the outcome model's predictors: not the treatment column, and not the
#' propensity workflow's predictors.
#'
#' @param object A fitted `dr_learner_fit` object from [fit()][fit.dr_learner()].
#' @inheritParams predict.s_learner_fit
#' @param type Only `"cate"` (default), the estimated effect. The DR-learner's
#'   effect model is fit directly to pseudo-outcomes, so it has no potential
#'   outcomes to return.
#'
#' @return A tibble with one row per row of `new_data` and one column,
#'   `.pred_cate`. For a binary outcome, it is a difference in probabilities of
#'   the event level.
#'
#' @seealso [dr_learner()], [fit.dr_learner()]
#' @inherit dr_learner examples
#' @export
predict.dr_learner_fit <- function(object, new_data, type = "cate", ...) {
  check_dots_empty()
  if (identical(type, "potential_outcomes")) {
    cli::cli_abort(c(
      "The DR-learner doesn't predict potential outcomes.",
      "i" = "Its effect model is fit directly to pseudo-outcomes, so there are no matching {.code .pred_control} and {.code .pred_treated}.",
      "i" = "Use {.code type = \"cate\"}, or a T-learner if you need potential outcomes."
    ))
  }
  type <- arg_match(type, "cate")

  tibble::tibble(
    .pred_cate = predict_effect(object$effect_fit, object$effect_preprocessing, new_data)
  )
}

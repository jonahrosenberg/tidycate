# A DR-learner built by hand: the outcome model cross-fitted in each treatment
# group (and a propensity workflow cross-fitted) on the given folds, the
# pseudo-outcomes, and an effect model. `propensity` is a number or a
# workflow. For a binary outcome, `event` is the event level.
hand_built_dr <- function(data, new_data, outcome_wf, effect_spec, folds, propensity,
                          effect_formula = pseudo ~ recency + history + newbie,
                          outcome = "spend", event = NULL) {
  n <- nrow(data)
  treated <- data$emailed
  predict_y <- function(wf_fit, rows) {
    if (is.null(event)) {
      predict(wf_fit, data[rows, ])$.pred
    } else {
      predict(wf_fit, data[rows, ], type = "prob")[[paste0(".pred_", event)]]
    }
  }

  # Each group's outcome model, fit on the other folds' units in that group,
  # predicts every held-out unit
  group_predictions <- function(group) {
    predicted <- numeric(n)
    for (split in folds$splits) {
      held_out <- rsample::complement(split)
      group_fit <- fit(outcome_wf, data = data[setdiff(which(treated == group), held_out), ])
      predicted[held_out] <- predict_y(group_fit, held_out)
    }
    predicted
  }
  mu1 <- group_predictions(1)
  mu0 <- group_predictions(0)

  e <- rep(if (is.numeric(propensity)) propensity else NA_real_, n)
  if (!is.numeric(propensity)) {
    propensity_data <- dplyr::mutate(data, emailed = factor(emailed))
    for (split in folds$splits) {
      held_out <- rsample::complement(split)
      propensity_fit <- fit(propensity, data = propensity_data[-held_out, ])
      e[held_out] <- predict(propensity_fit, propensity_data[held_out, ], type = "prob")$.pred_1
    }
  }

  y <- if (is.null(event)) data[[outcome]] else as.numeric(data[[outcome]] == event)
  data$pseudo <- mu1 - mu0 + treated * (y - mu1) / e - (1 - treated) * (y - mu0) / (1 - e)
  effect_fit <- fit(workflows::workflow(effect_formula, effect_spec), data = data)
  predict(effect_fit, new_data)$.pred
}

# A linear DR-learner: linear outcome and effect models
linear_dr <- function(propensity = 0.5) {
  dr_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = propensity)
}

# Constructor -------------------------------------------------------------

test_that("dr_learner() returns an unfitted learner", {
  learner <- linear_dr()
  expect_s3_class(learner, c("dr_learner", "cate_learner"))
})

test_that("dr_learner() rejects non-workflows", {
  expect_snapshot(error = TRUE, dr_learner(parsnip::linear_reg(), propensity = 0.5))
})

test_that("dr_learner() checks `effect_model`", {
  expect_snapshot(error = TRUE, dr_learner(per_arm_wf(), effect_model = per_arm_wf(), propensity = 0.5))
  expect_snapshot(error = TRUE, dr_learner(per_arm_wf(), effect_model = "lm", propensity = 0.5))
  expect_snapshot(error = TRUE, dr_learner(per_arm_wf(), effect_model = parsnip::logistic_reg(), propensity = 0.5))
})

test_that("an effect model with no mode is set to regression, with a warning", {
  skip_if_not_installed("rpart")
  expect_snapshot(
    learner <- dr_learner(per_arm_wf(), effect_model = parsnip::decision_tree(), propensity = 0.5)
  )
  expect_identical(learner$effect_model$mode, "regression")
})

test_that("with no effect model, the outcome model's is reused, with a warning", {
  skip_if_not_installed("rpart")
  expect_snapshot(learner <- dr_learner(per_arm_tree_wf(), propensity = 0.5))
  expect_identical(learner$effect_model, hardhat::extract_spec_parsnip(per_arm_tree_wf()))
})

test_that("a binary outcome needs an effect model", {
  wf <- workflows::workflow(bought ~ recency, parsnip::logistic_reg())
  expect_snapshot(error = TRUE, dr_learner(wf, propensity = 0.5))
})

test_that("dr_learner() checks `propensity`", {
  regression_wf <- workflows::workflow(emailed ~ recency, parsnip::linear_reg())
  expect_snapshot(error = TRUE, dr_learner(per_arm_wf(), effect_model = parsnip::linear_reg()))
  expect_snapshot(error = TRUE, linear_dr(propensity = 0))
  expect_snapshot(error = TRUE, linear_dr(propensity = regression_wf))
})

# Fitting and predicting --------------------------------------------------

test_that("fit() returns a fitted effect model and its preprocessing", {
  toy <- sim_toy_data()
  fitted <- fit(linear_dr(), data = toy, treatment = emailed)
  expect_s3_class(fitted, c("dr_learner_fit", "cate_fit"))
  expect_identical(fitted$treatment, "emailed")
  expect_s3_class(fitted$effect_fit, "model_fit")
  expect_s3_class(fitted$effect_preprocessing, "workflow")
})

test_that("predict() returns one row per row of new_data", {
  toy <- sim_toy_data()
  fitted <- fit(linear_dr(), data = toy, treatment = emailed)

  cate <- predict(fitted, new_data = toy[1:10, ])
  expect_s3_class(cate, "tbl_df")
  expect_named(cate, ".pred_cate")
  expect_equal(nrow(cate), 10)
})

test_that("predict() has no potential outcomes and validates `type`", {
  toy <- sim_toy_data()
  fitted <- fit(linear_dr(), data = toy, treatment = emailed)
  expect_snapshot(error = TRUE, predict(fitted, new_data = toy, type = "potential_outcomes"))
  expect_snapshot(error = TRUE, predict(fitted, new_data = toy, type = "probability"))
})

test_that("predict() does not need the treatment column", {
  toy <- sim_toy_data()
  fitted <- fit(linear_dr(propensity_wf()), data = toy, treatment = emailed)
  expect_equal(
    predict(fitted, new_data = dplyr::select(toy, -emailed)),
    predict(fitted, new_data = toy)
  )
})

test_that("predict() matches a hand-built DR-learner", {
  skip_if_not_installed("rpart")
  # Tree outcome models with a linear effect model, and a propensity other
  # than 0.5, so the treated and control corrections are scaled differently
  toy <- sim_toy_data()
  folds <- toy_folds(toy)
  learner <- dr_learner(per_arm_tree_wf(), effect_model = parsnip::linear_reg(), propensity = 0.3)
  fitted <- fit(learner, data = toy, treatment = emailed, folds = folds)
  hand_built <- hand_built_dr(toy, toy, per_arm_tree_wf(), parsnip::linear_reg(), folds, propensity = 0.3)
  expect_equal(predict(fitted, new_data = toy)$.pred_cate, hand_built)
})

test_that("a propensity workflow is cross-fitted on the same folds", {
  skip_if_not_installed("rpart")
  toy <- sim_toy_data()
  folds <- toy_folds(toy)
  learner <- dr_learner(per_arm_tree_wf(), effect_model = parsnip::linear_reg(), propensity = propensity_wf())
  fitted <- fit(learner, data = toy, treatment = emailed, folds = folds)
  hand_built <- hand_built_dr(
    toy, toy, per_arm_tree_wf(), parsnip::linear_reg(), folds,
    propensity = propensity_wf()
  )
  expect_equal(predict(fitted, new_data = toy)$.pred_cate, hand_built)
})

test_that("the DR-learner recovers the true effect", {
  toy <- sim_toy_data(n = 2000)
  set.seed(1)
  fitted <- fit(linear_dr(), data = toy, treatment = emailed)
  cate <- predict(fitted, new_data = toy)$.pred_cate
  expect_lt(sqrt(mean((cate - toy$tau)^2)), 0.5)
})

# Folds (D8) --------------------------------------------------------------

test_that("a number of folds makes stratified folds with vfold_cv()", {
  toy <- sim_toy_data()
  set.seed(2)
  by_number <- fit(linear_dr(), data = toy, treatment = emailed, folds = 4)
  set.seed(2)
  by_rset <- fit(
    linear_dr(),
    data = toy,
    treatment = emailed,
    folds = rsample::vfold_cv(toy, v = 4, strata = emailed)
  )
  expect_equal(predict(by_number, new_data = toy), predict(by_rset, new_data = toy))
})

test_that("grouped folds work", {
  toy <- sim_toy_data()
  set.seed(1)
  grouped <- rsample::group_vfold_cv(
    dplyr::mutate(toy, customer_group = rep(1:40, length.out = dplyr::n())),
    group = customer_group,
    v = 5
  )
  fitted <- fit(linear_dr(), data = toy, treatment = emailed, folds = grouped)
  expect_equal(nrow(predict(fitted, new_data = toy)), nrow(toy))
})

test_that("fit() errors before fitting on invalid folds", {
  # unfittable_spec() errors if a model is ever fit, so these errors must come
  # from fit()'s checks
  toy <- sim_toy_data()
  learner <- dr_learner(
    workflows::workflow(spend ~ recency + history + newbie, unfittable_spec()),
    effect_model = parsnip::linear_reg(),
    propensity = 0.5
  )
  set.seed(1)
  bootstrapped <- rsample::bootstraps(toy, times = 3)

  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed, folds = 1))
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed, folds = bootstrapped))
})

test_that("fit() errors before fitting if a fold's training rows have only one group", {
  # Two folds: one holds out every control unit, so it would train only on
  # treated units, and the other the reverse
  toy <- sim_toy_data()
  treated_rows <- which(toy$emailed == 1)
  control_rows <- which(toy$emailed == 0)
  one_group <- rsample::manual_rset(
    list(
      rsample::make_splits(list(analysis = treated_rows, assessment = control_rows), toy),
      rsample::make_splits(list(analysis = control_rows, assessment = treated_rows), toy)
    ),
    c("Fold1", "Fold2")
  )
  learner <- dr_learner(
    workflows::workflow(spend ~ recency + history + newbie, unfittable_spec()),
    effect_model = parsnip::linear_reg(),
    propensity = 0.5
  )
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed, folds = one_group))
})

# Treatment coding (D2) ---------------------------------------------------

test_that("0/1, logical, factor, and character treatments give the same effects", {
  # With a propensity workflow, so its probability column is found for every
  # coding
  toy <- sim_toy_data()
  folds <- toy_folds(toy)
  as_factor <- factor(ifelse(toy$emailed == 1, "email", "no_email"), levels = c("no_email", "email"))
  learner <- linear_dr(propensity_wf())

  numeric_fit <- fit(learner, data = toy, treatment = emailed, folds = folds)
  logical_fit <- fit(learner, data = dplyr::mutate(toy, emailed = emailed == 1), treatment = emailed, folds = folds)
  factor_fit <- fit(
    learner,
    data = dplyr::mutate(toy, emailed = as_factor),
    treatment = emailed,
    treated_level = "email",
    folds = folds
  )
  character_fit <- fit(
    learner,
    data = dplyr::mutate(toy, emailed = as.character(as_factor)),
    treatment = emailed,
    treated_level = "email",
    folds = folds
  )

  expected <- predict(numeric_fit, new_data = toy)
  expect_equal(predict(logical_fit, new_data = toy), expected)
  expect_equal(predict(factor_fit, new_data = toy), expected)
  expect_equal(predict(character_fit, new_data = toy), expected)
})

test_that("fit() errors on badly specified treatments", {
  toy <- sim_toy_data()
  expect_snapshot(error = TRUE, fit(linear_dr(), data = toy))
  expect_snapshot(error = TRUE, fit(linear_dr(), data = dplyr::filter(toy, emailed == 1), treatment = emailed))
})

# Checks before fitting (D3) ----------------------------------------------

test_that("fit() errors before fitting if the outcome model uses the treatment", {
  toy <- sim_toy_data() |> dplyr::select(-tau)
  all_columns <- workflows::workflow(spend ~ ., unfittable_spec())
  learner <- dr_learner(all_columns, effect_model = parsnip::linear_reg(), propensity = 0.5)
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed))
})

test_that("fit() errors before fitting if the propensity workflow doesn't predict the treatment", {
  toy <- sim_toy_data() |> dplyr::mutate(newbie = factor(newbie))
  outcome_wf <- workflows::workflow(spend ~ recency + history, unfittable_spec())
  wrong_outcome <- workflows::workflow(newbie ~ recency, parsnip::logistic_reg())
  learner <- dr_learner(outcome_wf, effect_model = parsnip::linear_reg(), propensity = wrong_outcome)
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed))
})

test_that("a propensity recipe needs the treatment as a factor", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data()
  numeric_recipe <- recipes::recipe(emailed ~ recency + history + newbie, data = toy)
  # Match only this package's message: recipes' own (the parent error) may
  # change between versions
  expect_error(
    fit(
      linear_dr(workflows::workflow(numeric_recipe, parsnip::logistic_reg())),
      data = toy,
      treatment = emailed
    ),
    "already a factor"
  )
})

test_that("fit() errors if preprocessing removes rows", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data() |> dplyr::mutate(history = replace(history, 1:5, NA))
  removes_rows <- recipes::recipe(spend ~ recency + history + newbie, data = toy) |>
    recipes::step_naomit(recipes::all_predictors())
  learner <- dr_learner(
    workflows::workflow(removes_rows, unfittable_spec()),
    effect_model = parsnip::linear_reg(),
    propensity = 0.5
  )
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed))
})

# Overlap -----------------------------------------------------------------

test_that("fit() warns when propensities are below 0.01 or above 0.99", {
  toy <- sim_toy_data()
  folds <- toy_folds(toy)
  expect_snapshot(fitted <- fit(linear_dr(propensity = 0.995), data = toy, treatment = emailed, folds = folds))
  expect_no_warning(fit(linear_dr(propensity = 0.99), data = toy, treatment = emailed, folds = folds))
})

test_that("fit() errors if any propensity is exactly 0 or 1", {
  skip_if_not_installed("rpart")
  # A tree that predicts the treatment from a copy of it gives every unit a
  # propensity of exactly 0 or 1. Without the check, every pseudo-outcome
  # would be NaN (0 / 0 in the other group's term).
  toy <- sim_toy_data() |> dplyr::mutate(copy = emailed)
  folds <- toy_folds(toy)
  certain <- workflows::workflow(emailed ~ copy, parsnip::decision_tree(mode = "classification"))
  expect_snapshot(error = TRUE, fit(linear_dr(certain), data = toy, treatment = emailed, folds = folds))
})

# Binary outcomes ---------------------------------------------------------

test_that("binary outcomes give effects on the probability scale", {
  toy <- sim_toy_data() |>
    dplyr::mutate(bought = factor(ifelse(spend > 40, "yes", "no"), levels = c("yes", "no")))
  folds <- toy_folds(toy)
  wf <- workflows::workflow(bought ~ recency + history + newbie, parsnip::logistic_reg())
  learner <- dr_learner(wf, effect_model = parsnip::linear_reg(), propensity = 0.5)

  first_fit <- fit(learner, data = toy, treatment = emailed, folds = folds)
  second_fit <- fit(learner, data = toy, treatment = emailed, folds = folds, event_level = "second")

  hand_built <- hand_built_dr(
    toy, toy, wf, parsnip::linear_reg(), folds, propensity = 0.5,
    outcome = "bought", event = "yes"
  )
  expect_equal(predict(first_fit, new_data = toy)$.pred_cate, hand_built)

  # Switching the event level flips the sign of every estimated effect
  expect_equal(
    predict(second_fit, new_data = toy)$.pred_cate,
    -predict(first_fit, new_data = toy)$.pred_cate
  )
})

# Preprocessing (D4) ------------------------------------------------------

test_that("the effect model gets predictors encoded for its own engine", {
  skip_if_not_installed("rpart")
  # A tree outcome model keeps a factor predictor as a factor, but xgboost
  # needs numbers
  skip_if_not_installed("xgboost")
  toy <- sim_toy_data() |>
    dplyr::mutate(segment = factor(rep(c("a", "b", "c", "d"), length.out = dplyr::n())))
  folds <- toy_folds(toy)
  outcome_wf <- workflows::workflow(
    spend ~ recency + history + newbie + segment,
    parsnip::decision_tree(mode = "regression")
  )
  effect_spec <- parsnip::boost_tree(mode = "regression")
  fitted <- fit(
    dr_learner(outcome_wf, effect_model = effect_spec, propensity = 0.5),
    data = toy,
    treatment = emailed,
    folds = folds
  )
  hand_built <- hand_built_dr(
    toy, toy, outcome_wf, effect_spec, folds, propensity = 0.5,
    effect_formula = pseudo ~ recency + history + newbie + segment
  )
  expect_equal(predict(fitted, new_data = toy)$.pred_cate, hand_built)
})

test_that("a linear outcome model's intercept column doesn't reach other effect models", {
  skip_if_not_installed("rpart")
  toy <- sim_toy_data()
  fitted <- fit(
    dr_learner(per_arm_wf(), effect_model = parsnip::decision_tree(mode = "regression"), propensity = 0.5),
    data = toy,
    treatment = emailed
  )
  predictors <- hardhat::extract_mold(fitted$effect_preprocessing)$predictors
  expect_named(predictors, c("recency", "history", "newbie"))
})

test_that("an outcome recipe step is applied to the observed outcome too", {
  skip_if_not_installed("recipes")
  # step_log() on the outcome gives the same effects as modeling log(spend)
  # directly. The offset keeps every value positive.
  toy <- sim_toy_data()
  folds <- toy_folds(toy)
  log_recipe <- recipes::recipe(spend ~ recency + history + newbie, data = toy) |>
    recipes::step_log(spend, offset = 50, skip = TRUE)
  recipe_fit <- fit(
    dr_learner(workflows::workflow(log_recipe, parsnip::linear_reg()), effect_model = parsnip::linear_reg(), propensity = 0.5),
    data = toy,
    treatment = emailed,
    folds = folds
  )
  logged <- dplyr::mutate(toy, log_spend = log(spend + 50))
  formula_fit <- fit(
    dr_learner(
      workflows::workflow(log_spend ~ recency + history + newbie, parsnip::linear_reg()),
      effect_model = parsnip::linear_reg(),
      propensity = 0.5
    ),
    data = logged,
    treatment = emailed,
    folds = folds
  )
  expect_equal(predict(recipe_fit, new_data = toy), predict(formula_fit, new_data = logged))
})

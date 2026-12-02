# An X-learner built by hand from separate workflows: outcome models per
# group, each unit's effect from the other group's model, effect models per
# group, and a propensity-weighted combination. `propensity` is a number or a
# function of new data.
hand_built_x <- function(data, new_data, outcome_wf, effect_spec, propensity,
                         effect_formula = effect ~ recency + history + newbie) {
  treated <- dplyr::filter(data, emailed == 1)
  control <- dplyr::filter(data, emailed == 0)
  outcome_treated <- fit(outcome_wf, data = treated)
  outcome_control <- fit(outcome_wf, data = control)

  treated$effect <- treated$spend - predict(outcome_control, treated)$.pred
  control$effect <- predict(outcome_treated, control)$.pred - control$spend
  effect_wf <- workflows::workflow(effect_formula, effect_spec)
  effect_treated <- fit(effect_wf, data = treated)
  effect_control <- fit(effect_wf, data = control)

  g <- if (is.function(propensity)) propensity(new_data) else propensity
  g * predict(effect_control, new_data)$.pred + (1 - g) * predict(effect_treated, new_data)$.pred
}

# A linear X-learner: linear outcome and effect models
linear_x <- function(propensity = 0.5) {
  x_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = propensity)
}

# Constructor -------------------------------------------------------------

test_that("x_learner() returns an unfitted learner", {
  learner <- linear_x()
  expect_s3_class(learner, c("x_learner", "cate_learner"))
})

test_that("x_learner() rejects non-workflows and fitted workflows", {
  toy <- sim_toy_data()
  expect_snapshot(error = TRUE, x_learner(parsnip::linear_reg(), propensity = 0.5))
  expect_snapshot(error = TRUE, x_learner(fit(per_arm_wf(), data = toy), propensity = 0.5))
})

test_that("x_learner() checks `effect_model`", {
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), effect_model = per_arm_wf(), propensity = 0.5))
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), effect_model = "lm", propensity = 0.5))
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), effect_model = parsnip::logistic_reg(), propensity = 0.5))
})

test_that("an effect model with no mode is set to regression, with a warning", {
  skip_if_not_installed("rpart")
  expect_snapshot(
    learner <- x_learner(per_arm_wf(), effect_model = parsnip::decision_tree(), propensity = 0.5)
  )
  expect_identical(learner$effect_model$mode, "regression")
})

test_that("with no effect model, the outcome model's is reused, with a warning", {
  skip_if_not_installed("rpart")
  expect_snapshot(learner <- x_learner(per_arm_tree_wf(), propensity = 0.5))
  expect_identical(learner$effect_model, hardhat::extract_spec_parsnip(per_arm_tree_wf()))
})

test_that("a binary outcome needs an effect model", {
  wf <- workflows::workflow(bought ~ recency, parsnip::logistic_reg())
  expect_snapshot(error = TRUE, x_learner(wf, propensity = 0.5))
})

test_that("x_learner() checks `propensity`", {
  toy <- sim_toy_data()
  fitted_wf <- fit(propensity_wf(), data = dplyr::mutate(toy, emailed = factor(emailed)))
  regression_wf <- workflows::workflow(emailed ~ recency, parsnip::linear_reg())

  expect_snapshot(error = TRUE, x_learner(per_arm_wf()))
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), propensity = 0))
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), propensity = 1))
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), propensity = c(0.4, 0.6)))
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), propensity = "0.5"))
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), propensity = fitted_wf))
  expect_snapshot(error = TRUE, x_learner(per_arm_wf(), propensity = regression_wf))
})

# Fitting and predicting --------------------------------------------------

test_that("fit() returns outcome and effect models for each treatment group", {
  toy <- sim_toy_data()
  fitted <- fit(linear_x(), data = toy, treatment = emailed)
  expect_s3_class(fitted, c("x_learner_fit", "cate_fit"))
  expect_identical(fitted$treatment, "emailed")
  expect_named(fitted$outcome_fits, c("control", "treated"))
  expect_named(fitted$effect_fits, c("control", "treated"))
  expect_named(fitted$effect_preprocessing, c("control", "treated"))
})

test_that("predict() returns one row per row of new_data", {
  toy <- sim_toy_data()
  fitted <- fit(linear_x(), data = toy, treatment = emailed)

  cate <- predict(fitted, new_data = toy[1:10, ])
  expect_s3_class(cate, "tbl_df")
  expect_named(cate, ".pred_cate")
  expect_equal(nrow(cate), 10)
})

test_that("predict() has no potential outcomes and validates `type`", {
  toy <- sim_toy_data()
  fitted <- fit(linear_x(), data = toy, treatment = emailed)
  expect_snapshot(error = TRUE, predict(fitted, new_data = toy, type = "potential_outcomes"))
  expect_snapshot(error = TRUE, predict(fitted, new_data = toy, type = "probability"))
})

test_that("predict() does not need the treatment column", {
  toy <- sim_toy_data()
  fitted <- fit(linear_x(propensity_wf()), data = toy, treatment = emailed)
  expect_equal(
    predict(fitted, new_data = dplyr::select(toy, -emailed)),
    predict(fitted, new_data = toy)
  )
})

test_that("a linear X-learner matches the linear T-learner", {
  # Regressing (outcome - a linear prediction) on the same predictors gives
  # the difference of the two groups' coefficients, which is the T-learner
  toy <- sim_toy_data()
  x_fit <- fit(linear_x(), data = toy, treatment = emailed)
  t_fit <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  expect_equal(predict(x_fit, new_data = toy), predict(t_fit, new_data = toy))
})

test_that("predict() matches a hand-built X-learner", {
  skip_if_not_installed("rpart")
  # Tree outcome models with linear effect models, so the steps don't
  # collapse into a T-learner, and a propensity other than 0.5, so the
  # weights matter
  toy <- sim_toy_data()
  fitted <- fit(
    x_learner(per_arm_tree_wf(), effect_model = parsnip::linear_reg(), propensity = 0.3),
    data = toy,
    treatment = emailed
  )
  hand_built <- hand_built_x(toy, toy, per_arm_tree_wf(), parsnip::linear_reg(), propensity = 0.3)
  expect_equal(predict(fitted, new_data = toy)$.pred_cate, hand_built)
})

test_that("a propensity workflow is fit on all the data and weights each unit", {
  skip_if_not_installed("rpart")
  toy <- sim_toy_data()
  fitted <- fit(
    x_learner(per_arm_tree_wf(), effect_model = parsnip::linear_reg(), propensity = propensity_wf()),
    data = toy,
    treatment = emailed
  )
  propensity_fit <- fit(propensity_wf(), data = dplyr::mutate(toy, emailed = factor(emailed)))
  hand_built <- hand_built_x(
    toy, toy, per_arm_tree_wf(), parsnip::linear_reg(),
    propensity = function(new_data) predict(propensity_fit, new_data, type = "prob")$.pred_1
  )
  expect_equal(predict(fitted, new_data = toy)$.pred_cate, hand_built)
})

test_that("effect models get predictors encoded for their own engine", {
  skip_if_not_installed("rpart")
  # A tree outcome model keeps a factor predictor as a factor, but xgboost
  # needs numbers, so the effect models must encode the predictors themselves
  skip_if_not_installed("xgboost")
  toy <- sim_toy_data() |>
    dplyr::mutate(segment = factor(rep(c("a", "b", "c", "d"), length.out = dplyr::n())))
  outcome_wf <- workflows::workflow(
    spend ~ recency + history + newbie + segment,
    parsnip::decision_tree(mode = "regression")
  )
  effect_spec <- parsnip::boost_tree(mode = "regression")
  fitted <- fit(
    x_learner(outcome_wf, effect_model = effect_spec, propensity = 0.5),
    data = toy,
    treatment = emailed
  )
  hand_built <- hand_built_x(
    toy, toy, outcome_wf, effect_spec, propensity = 0.5,
    effect_formula = effect ~ recency + history + newbie + segment
  )
  expect_equal(predict(fitted, new_data = toy)$.pred_cate, hand_built)
})

test_that("a linear outcome model's intercept column doesn't reach other effect models", {
  skip_if_not_installed("rpart")
  # A formula gives an lm an "(Intercept)" column, which a tree would see as
  # a constant predictor
  toy <- sim_toy_data()
  fitted <- fit(
    x_learner(per_arm_wf(), effect_model = parsnip::decision_tree(mode = "regression"), propensity = 0.5),
    data = toy,
    treatment = emailed
  )
  for (group in c("control", "treated")) {
    predictors <- hardhat::extract_mold(fitted$effect_preprocessing[[group]])$predictors
    expect_named(predictors, c("recency", "history", "newbie"))
  }
})

test_that("the X-learner recovers the true effect", {
  toy <- sim_toy_data(n = 2000)
  fitted <- fit(linear_x(), data = toy, treatment = emailed)
  cate <- predict(fitted, new_data = toy)$.pred_cate
  expect_lt(sqrt(mean((cate - toy$tau)^2)), 0.5)
})

# Treatment coding (D2) ---------------------------------------------------

test_that("0/1, logical, factor, and character treatments give the same effects", {
  skip_if_not_installed("rpart")
  # With a propensity workflow, so its probability column is found for every
  # coding
  toy <- sim_toy_data()
  as_factor <- factor(ifelse(toy$emailed == 1, "email", "no_email"), levels = c("no_email", "email"))
  learner <- x_learner(per_arm_tree_wf(), effect_model = parsnip::linear_reg(), propensity = propensity_wf())

  numeric_fit <- fit(learner, data = toy, treatment = emailed)
  logical_fit <- fit(learner, data = dplyr::mutate(toy, emailed = emailed == 1), treatment = emailed)
  factor_fit <- fit(
    learner,
    data = dplyr::mutate(toy, emailed = as_factor),
    treatment = emailed,
    treated_level = "email"
  )
  character_fit <- fit(
    learner,
    data = dplyr::mutate(toy, emailed = as.character(as_factor)),
    treatment = emailed,
    treated_level = "email"
  )

  expected <- predict(numeric_fit, new_data = toy)
  expect_equal(predict(logical_fit, new_data = toy), expected)
  expect_equal(predict(factor_fit, new_data = toy), expected)
  expect_equal(predict(character_fit, new_data = toy), expected)
})

test_that("fit() errors on badly specified treatments", {
  toy <- sim_toy_data()
  learner <- linear_x()

  expect_snapshot(error = TRUE, fit(learner, data = toy))
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = c(emailed, newbie)))
  expect_snapshot(error = TRUE, fit(learner, data = dplyr::filter(toy, emailed == 1), treatment = emailed))
})

# Checks before fitting (D3) ----------------------------------------------

test_that("fit() errors before fitting if the outcome model uses the treatment", {
  # unfittable_spec() errors if a model is ever fit, so these errors must come
  # from fit()'s checks
  toy <- sim_toy_data() |> dplyr::select(-tau)
  all_columns <- workflows::workflow(spend ~ ., unfittable_spec())
  learner <- x_learner(all_columns, effect_model = parsnip::linear_reg(), propensity = 0.5)
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed))
})

test_that("fit() errors before fitting if the propensity workflow doesn't predict the treatment", {
  toy <- sim_toy_data() |> dplyr::mutate(newbie = factor(newbie))
  outcome_wf <- workflows::workflow(spend ~ recency + history, unfittable_spec())
  wrong_outcome <- workflows::workflow(newbie ~ recency, parsnip::logistic_reg())
  learner <- x_learner(outcome_wf, effect_model = parsnip::linear_reg(), propensity = wrong_outcome)
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed))
})

test_that("a propensity recipe needs the treatment as a factor", {
  skip_if_not_installed("recipes")
  skip_if_not_installed("rpart")
  toy <- sim_toy_data()
  numeric_recipe <- recipes::recipe(emailed ~ recency + history + newbie, data = toy)
  # Match only this package's message: recipes' own (the parent error) may
  # change between versions
  expect_error(
    fit(
      linear_x(workflows::workflow(numeric_recipe, parsnip::logistic_reg())),
      data = toy,
      treatment = emailed
    ),
    "already a factor"
  )

  factor_recipe <- recipes::recipe(
    emailed ~ recency + history + newbie,
    data = dplyr::mutate(toy, emailed = factor(emailed))
  )
  learner <- function(propensity) {
    x_learner(per_arm_tree_wf(), effect_model = parsnip::linear_reg(), propensity = propensity)
  }
  recipe_fit <- fit(
    learner(workflows::workflow(factor_recipe, parsnip::logistic_reg())),
    data = toy,
    treatment = emailed
  )
  formula_fit <- fit(learner(propensity_wf()), data = toy, treatment = emailed)
  expect_equal(predict(recipe_fit, new_data = toy), predict(formula_fit, new_data = toy))
})

test_that("fit() errors if preprocessing removes rows", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data() |> dplyr::mutate(history = replace(history, 1:5, NA))
  removes_rows <- recipes::recipe(spend ~ recency + history + newbie, data = toy) |>
    recipes::step_naomit(recipes::all_predictors())
  wf <- workflows::workflow(removes_rows, parsnip::linear_reg())
  learner <- x_learner(wf, effect_model = parsnip::linear_reg(), propensity = 0.5)
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed))
})

# Binary outcomes ---------------------------------------------------------

test_that("binary outcomes give effects on the probability scale", {
  toy <- sim_toy_data() |>
    dplyr::mutate(bought = factor(ifelse(spend > 40, "yes", "no"), levels = c("yes", "no")))
  wf <- workflows::workflow(bought ~ recency + history + newbie, parsnip::logistic_reg())
  learner <- x_learner(wf, effect_model = parsnip::linear_reg(), propensity = 0.5)

  first_fit <- fit(learner, data = toy, treatment = emailed)
  second_fit <- fit(learner, data = toy, treatment = emailed, event_level = "second")

  # Switching the event level flips the sign of every estimated effect
  expect_equal(
    predict(second_fit, new_data = toy)$.pred_cate,
    -predict(first_fit, new_data = toy)$.pred_cate
  )
})

test_that("fit() errors on outcomes with more than two classes", {
  skip_if_not_installed("rpart")
  toy <- sim_toy_data() |>
    dplyr::mutate(spend_group = cut(spend, breaks = 3, labels = c("low", "mid", "high")))
  wf <- workflows::workflow(
    spend_group ~ recency + history,
    parsnip::decision_tree(mode = "classification")
  )
  learner <- x_learner(wf, effect_model = parsnip::linear_reg(), propensity = 0.5)
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed))
})

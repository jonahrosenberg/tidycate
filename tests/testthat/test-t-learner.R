# Constructor -------------------------------------------------------------

test_that("t_learner() returns an unfitted learner", {
  learner <- t_learner(per_arm_wf())
  expect_s3_class(learner, c("t_learner", "cate_learner"))
})

test_that("t_learner() rejects non-workflows and fitted workflows", {
  toy <- sim_toy_data()
  expect_snapshot(error = TRUE, t_learner(parsnip::linear_reg()))
  expect_snapshot(error = TRUE, t_learner(fit(per_arm_wf(), data = toy)))
})

# Fitting and predicting --------------------------------------------------

test_that("fit() returns a fitted learner with one model per treatment group", {
  toy <- sim_toy_data()
  fitted <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  expect_s3_class(fitted, c("t_learner_fit", "cate_fit"))
  expect_identical(fitted$treatment, "emailed")
  expect_named(fitted$fits, c("control", "treated"))
})

test_that("predict() returns one row per row of new_data", {
  toy <- sim_toy_data()
  fitted <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)

  cate <- predict(fitted, new_data = toy[1:10, ])
  expect_s3_class(cate, "tbl_df")
  expect_named(cate, ".pred_cate")
  expect_equal(nrow(cate), 10)

  potential <- predict(fitted, new_data = toy[1:10, ], type = "potential_outcomes")
  expect_named(potential, c(".pred_control", ".pred_treated"))
  expect_equal(cate$.pred_cate, potential$.pred_treated - potential$.pred_control)
})

test_that("predict() matches a hand-built T-learner", {
  toy <- sim_toy_data()
  fitted <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)

  treated_fit <- fit(per_arm_wf(), data = dplyr::filter(toy, emailed == 1))
  control_fit <- fit(per_arm_wf(), data = dplyr::filter(toy, emailed == 0))
  hand_built <- predict(treated_fit, toy)$.pred - predict(control_fit, toy)$.pred

  expect_equal(predict(fitted, new_data = toy)$.pred_cate, hand_built)
})

test_that("a linear T-learner matches the fully interacted linear S-learner", {
  # Interacting every term with the treatment lets every coefficient differ
  # between the groups, which is the same as fitting one model per group
  toy <- sim_toy_data()
  t_fit <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  s_fit <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)
  expect_equal(predict(t_fit, new_data = toy), predict(s_fit, new_data = toy))
})

test_that("the T-learner recovers the true effect", {
  toy <- sim_toy_data(n = 2000)
  fitted <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  cate <- predict(fitted, new_data = toy)$.pred_cate
  expect_lt(sqrt(mean((cate - toy$tau)^2)), 0.5)
})

test_that("predict() does not need the treatment column", {
  toy <- sim_toy_data()
  fitted <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  expect_equal(
    predict(fitted, new_data = dplyr::select(toy, -emailed)),
    predict(fitted, new_data = toy)
  )
})

test_that("predict() validates `type`", {
  toy <- sim_toy_data()
  fitted <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  expect_snapshot(error = TRUE, predict(fitted, new_data = toy, type = "probability"))
})

# Treatment coding (D2) ---------------------------------------------------

test_that("0/1, logical, factor, and character treatments give the same effects", {
  toy <- sim_toy_data()
  as_factor <- factor(ifelse(toy$emailed == 1, "email", "no_email"), levels = c("no_email", "email"))

  numeric_fit <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  logical_fit <- fit(
    t_learner(per_arm_wf()),
    data = dplyr::mutate(toy, emailed = emailed == 1),
    treatment = emailed
  )
  factor_fit <- fit(
    t_learner(per_arm_wf()),
    data = dplyr::mutate(toy, emailed = as_factor),
    treatment = emailed,
    treated_level = "email"
  )
  character_fit <- fit(
    t_learner(per_arm_wf()),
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
  learner <- t_learner(per_arm_wf())

  expect_snapshot(error = TRUE, fit(learner, data = toy))
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = c(emailed, newbie)))
  expect_snapshot(error = TRUE, fit(learner, data = dplyr::filter(toy, emailed == 1), treatment = emailed))
})

# Treatment left out of the outcome model (D3) ----------------------------

test_that("fit() errors before fitting if the workflow uses the treatment", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data() |> dplyr::select(-tau)
  toy_factor <- dplyr::mutate(toy, emailed = factor(ifelse(emailed == 1, "email", "no_email")))
  # unfittable_spec() errors if a model is ever fit, so these errors must come
  # from fit()'s check
  all_columns <- workflows::workflow(spend ~ ., unfittable_spec())
  interaction <- workflows::workflow(spend ~ (recency + history) * emailed, unfittable_spec())
  dummies <- workflows::workflow(
    recipes::recipe(spend ~ recency + emailed, data = toy_factor) |>
      recipes::step_dummy(emailed),
    unfittable_spec()
  )

  expect_snapshot(error = TRUE, fit(t_learner(all_columns), data = toy, treatment = emailed))
  expect_snapshot(error = TRUE, fit(t_learner(interaction), data = toy, treatment = emailed))
  expect_snapshot(error = TRUE, fit(t_learner(dummies), data = toy_factor, treatment = emailed, treated_level = "email"))
})

test_that("formulas and recipes that leave out the treatment are accepted", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data() |> dplyr::select(-tau)
  expected <- predict(fit(t_learner(per_arm_wf()), data = toy, treatment = emailed), new_data = toy)

  subtracted <- workflows::workflow(spend ~ . - emailed, parsnip::linear_reg())
  removed <- workflows::workflow(
    recipes::recipe(spend ~ ., data = toy) |> recipes::step_rm(emailed),
    parsnip::linear_reg()
  )

  subtracted_fit <- fit(t_learner(subtracted), data = toy, treatment = emailed)
  removed_fit <- fit(t_learner(removed), data = toy, treatment = emailed)
  expect_equal(predict(subtracted_fit, new_data = toy), expected)
  expect_equal(predict(removed_fit, new_data = toy), expected)
})

# Binary outcomes ---------------------------------------------------------

test_that("binary outcomes give effects on the probability scale", {
  toy <- sim_toy_data() |>
    dplyr::mutate(bought = factor(ifelse(spend > 40, "yes", "no"), levels = c("yes", "no")))
  wf <- workflows::workflow(bought ~ recency + history + newbie, parsnip::logistic_reg())

  first_fit <- fit(t_learner(wf), data = toy, treatment = emailed)
  second_fit <- fit(t_learner(wf), data = toy, treatment = emailed, event_level = "second")

  potential <- predict(first_fit, new_data = toy, type = "potential_outcomes")
  expect_true(all(potential$.pred_control >= 0 & potential$.pred_control <= 1))
  expect_true(all(potential$.pred_treated >= 0 & potential$.pred_treated <= 1))

  # Switching the event level flips the sign of the effect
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
  expect_snapshot(error = TRUE, fit(t_learner(wf), data = toy, treatment = emailed))
})

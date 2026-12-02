# Constructor -------------------------------------------------------------

test_that("s_learner() returns an unfitted learner", {
  learner <- s_learner(interaction_wf())
  expect_s3_class(learner, c("s_learner", "cate_learner"))
})

test_that("s_learner() rejects non-workflows and fitted workflows", {
  toy <- sim_toy_data()
  expect_snapshot(error = TRUE, s_learner(parsnip::linear_reg()))
  expect_snapshot(error = TRUE, s_learner(fit(interaction_wf(), data = toy)))
})

# Fitting and predicting --------------------------------------------------

test_that("fit() returns a fitted learner", {
  toy <- sim_toy_data()
  fitted <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)
  expect_s3_class(fitted, c("s_learner_fit", "cate_fit"))
  expect_identical(fitted$treatment, "emailed")
})

test_that("predict() returns one row per row of new_data", {
  toy <- sim_toy_data()
  fitted <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)

  cate <- predict(fitted, new_data = toy[1:10, ])
  expect_s3_class(cate, "tbl_df")
  expect_named(cate, ".pred_cate")
  expect_equal(nrow(cate), 10)

  potential <- predict(fitted, new_data = toy[1:10, ], type = "potential_outcomes")
  expect_named(potential, c(".pred_control", ".pred_treated"))
  expect_equal(cate$.pred_cate, potential$.pred_treated - potential$.pred_control)
})

test_that("predict() matches a hand-built S-learner", {
  toy <- sim_toy_data()
  fitted <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)

  hand_fit <- fit(interaction_wf(), data = toy)
  as_treated <- predict(hand_fit, dplyr::mutate(toy, emailed = 1))$.pred
  as_control <- predict(hand_fit, dplyr::mutate(toy, emailed = 0))$.pred

  expect_equal(predict(fitted, new_data = toy)$.pred_cate, as_treated - as_control)
})

test_that("the interaction S-learner recovers the true effect", {
  toy <- sim_toy_data(n = 2000)
  fitted <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)
  cate <- predict(fitted, new_data = toy)$.pred_cate
  expect_lt(sqrt(mean((cate - toy$tau)^2)), 0.5)
})

test_that("predict() does not need the treatment column", {
  toy <- sim_toy_data()
  fitted <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)
  expect_equal(
    predict(fitted, new_data = dplyr::select(toy, -emailed)),
    predict(fitted, new_data = toy)
  )
})

test_that("predict() validates `type`", {
  toy <- sim_toy_data()
  fitted <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)
  expect_snapshot(error = TRUE, predict(fitted, new_data = toy, type = "probability"))
})

# Treatment coding (D2) ---------------------------------------------------

test_that("0/1, logical, factor, and character treatments give the same effects", {
  toy <- sim_toy_data()
  as_factor <- factor(ifelse(toy$emailed == 1, "email", "no_email"), levels = c("no_email", "email"))

  numeric_fit <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)
  logical_fit <- fit(
    s_learner(interaction_wf()),
    data = dplyr::mutate(toy, emailed = emailed == 1),
    treatment = emailed
  )
  factor_fit <- fit(
    s_learner(interaction_wf()),
    data = dplyr::mutate(toy, emailed = as_factor),
    treatment = emailed,
    treated_level = "email"
  )
  character_fit <- fit(
    s_learner(interaction_wf()),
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
  learner <- s_learner(interaction_wf())
  toy_factor <- dplyr::mutate(
    toy,
    emailed = factor(ifelse(emailed == 1, "email", "no_email"))
  )

  expect_snapshot(error = TRUE, fit(learner, data = toy))
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = c(emailed, newbie)))
  expect_snapshot(error = TRUE, fit(learner, data = toy, treatment = emailed, treated_level = "1"))
  expect_snapshot(error = TRUE, fit(learner, data = dplyr::mutate(toy, emailed = emailed * 2), treatment = emailed))
  expect_snapshot(error = TRUE, fit(learner, data = dplyr::mutate(toy, emailed = dplyr::if_else(dplyr::row_number() == 1, NA, emailed)), treatment = emailed))
  expect_snapshot(error = TRUE, fit(learner, data = dplyr::filter(toy, emailed == 1), treatment = emailed))
  expect_snapshot(error = TRUE, fit(learner, data = toy_factor, treatment = emailed))
  expect_snapshot(error = TRUE, fit(learner, data = toy_factor, treatment = emailed, treated_level = "yes"))
})

# Treatment as a predictor (D3) -------------------------------------------

test_that("fit() errors if the workflow doesn't use the treatment", {
  toy <- sim_toy_data()
  no_treatment <- workflows::workflow(spend ~ recency + history, parsnip::linear_reg())
  expect_snapshot(error = TRUE, fit(s_learner(no_treatment), data = toy, treatment = emailed))
})

test_that("fit() errors before fitting if preprocessing removes the treatment", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data() |> dplyr::select(-tau)
  # unfittable_spec() errors if a model is ever fit, so these errors must come
  # from fit()'s check
  removed <- workflows::workflow(
    recipes::recipe(spend ~ ., data = toy) |> recipes::step_rm(emailed),
    unfittable_spec()
  )
  subtracted <- workflows::workflow(spend ~ . - emailed, unfittable_spec())
  expect_snapshot(error = TRUE, fit(s_learner(removed), data = toy, treatment = emailed))
  expect_snapshot(error = TRUE, fit(s_learner(subtracted), data = toy, treatment = emailed))
})

test_that("a short treatment name is checked by its values, not its name", {
  skip_if_not_installed("recipes")
  # `newbie` contains the letter "w", which fooled an earlier name-based check
  toy <- sim_toy_data() |> dplyr::rename(w = emailed)
  removed <- workflows::workflow(
    recipes::recipe(spend ~ recency + history + newbie + w, data = toy) |>
      recipes::step_rm(w),
    unfittable_spec()
  )
  expect_snapshot(error = TRUE, fit(s_learner(removed), data = toy, treatment = w))
})

test_that("preprocessing that renames the treatment's columns is accepted", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data()
  # PCA mixes the treatment into PC1 and PC2, which don't carry its name
  pca <- recipes::recipe(spend ~ recency + history + newbie + emailed, data = toy) |>
    recipes::step_normalize(recipes::all_predictors()) |>
    recipes::step_pca(recipes::all_predictors(), num_comp = 2)
  wf <- workflows::workflow(pca, parsnip::linear_reg())
  fitted <- fit(s_learner(wf), data = toy, treatment = emailed)
  expect_s3_class(fitted, "s_learner_fit")
})

test_that("a treatment turned into dummy variables still counts as a predictor", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data() |>
    dplyr::mutate(emailed = factor(ifelse(emailed == 1, "email", "no_email")))
  dummies <- recipes::recipe(spend ~ recency + emailed, data = toy) |>
    recipes::step_dummy(emailed) |>
    recipes::step_interact(~ recency:emailed_no_email)
  wf <- workflows::workflow(dummies, parsnip::linear_reg())
  fitted <- fit(s_learner(wf), data = toy, treatment = emailed, treated_level = "email")
  expect_s3_class(fitted, "s_learner_fit")
})

test_that("fit() warns if the model ignores the treatment", {
  skip_if_not_installed("rpart")
  toy <- sim_toy_data()
  # A tree that can't split predicts the same value for everyone
  no_split <- workflows::workflow(
    spend ~ recency + emailed,
    parsnip::decision_tree(mode = "regression", cost_complexity = 1)
  )
  expect_snapshot(fitted <- fit(s_learner(no_split), data = toy, treatment = emailed))
})

test_that("the check looks past the first 1,000 rows before warning", {
  skip_if_not_installed("rpart")
  # The email only matters for the 200 "rare" customers in rows 1,001 to
  # 1,200: the tree splits on rare first, then on emailed among the rare
  # customers only, so flipping the treatment changes no prediction in the
  # first 1,000 rows
  late <- tibble::tibble(
    rare    = rep(c(0, 1), c(1000, 200)),
    emailed = rep(c(0, 1), 600),
    spend   = 10 * emailed * rare
  )
  tree <- workflows::workflow(
    spend ~ rare + emailed,
    parsnip::decision_tree(mode = "regression")
  )
  expect_no_warning(fitted <- fit(s_learner(tree), data = late, treatment = emailed))
  cate <- predict(fitted, new_data = late)$.pred_cate
  expect_equal(cate, 10 * late$rare)

  # A model that ignores the treatment still warns on data this size
  no_split <- workflows::workflow(
    spend ~ rare + emailed,
    parsnip::decision_tree(mode = "regression", cost_complexity = 1)
  )
  expect_warning(
    fit(s_learner(no_split), data = late, treatment = emailed),
    class = "rlang_warning"
  )
})

# Binary outcomes ---------------------------------------------------------

test_that("binary outcomes give effects on the probability scale", {
  toy <- sim_toy_data() |>
    dplyr::mutate(bought = factor(ifelse(spend > 40, "yes", "no"), levels = c("yes", "no")))
  wf <- workflows::workflow(
    bought ~ (recency + history + newbie) * emailed,
    parsnip::logistic_reg()
  )

  first_fit <- fit(s_learner(wf), data = toy, treatment = emailed)
  second_fit <- fit(s_learner(wf), data = toy, treatment = emailed, event_level = "second")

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
    spend_group ~ recency * emailed,
    parsnip::decision_tree(mode = "classification")
  )
  expect_snapshot(error = TRUE, fit(s_learner(wf), data = toy, treatment = emailed))
})

# Re-exported generic -----------------------------------------------------

test_that("fit() is re-exported from generics", {
  expect_identical(tidycate::fit, generics::fit)
})

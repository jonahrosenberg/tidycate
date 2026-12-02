test_that("unfitted learners print their models", {
  skip_if_not_installed("rpart")
  expect_snapshot({
    print(s_learner(interaction_wf()))
    print(t_learner(per_arm_wf()))
    print(x_learner(per_arm_tree_wf(), effect_model = parsnip::linear_reg(), propensity = 0.5))
    print(r_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = propensity_wf()))
    print(dr_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = 0.5))
  })
})

test_that("fitted learners print their outcome, treatment, rows, and models", {
  skip_if_not_installed("rpart")
  toy <- sim_toy_data()
  folds <- toy_folds(toy)
  lm_spec <- parsnip::linear_reg()

  s_fit <- fit(s_learner(interaction_wf()), data = toy, treatment = emailed)
  t_fit <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  x_fit <- fit(
    x_learner(per_arm_tree_wf(), effect_model = lm_spec, propensity = 0.5),
    data = toy, treatment = emailed
  )
  r_fit <- fit(
    r_learner(per_arm_wf(), effect_model = lm_spec, propensity = propensity_wf()),
    data = toy, treatment = emailed, folds = folds
  )
  # Folds made by fit() from a number are stratified by the treatment
  set.seed(1)
  dr_fit <- fit(
    dr_learner(per_arm_wf(), effect_model = lm_spec, propensity = 0.5),
    data = toy, treatment = emailed, folds = 5
  )

  expect_snapshot({
    print(s_fit)
    print(t_fit)
    print(x_fit)
    print(r_fit)
    print(dr_fit)
  })
})

test_that("print() describes binary outcomes and other treatment codings", {
  toy <- sim_toy_data()
  toy$big_spender <- factor(
    ifelse(toy$spend > stats::median(toy$spend), "yes", "no"),
    levels = c("yes", "no")
  )
  toy$email_group <- ifelse(toy$emailed == 1, "email", "none")
  toy$got_email <- toy$emailed == 1

  binary_fit <- fit(
    s_learner(workflows::workflow(
      big_spender ~ (recency + history + newbie) * emailed,
      parsnip::logistic_reg()
    )),
    data = toy, treatment = emailed, event_level = "second"
  )
  character_fit <- fit(
    x_learner(
      per_arm_wf(),
      effect_model = parsnip::linear_reg(),
      propensity = workflows::workflow(email_group ~ recency + history + newbie, parsnip::logistic_reg())
    ),
    data = toy, treatment = email_group, treated_level = "email"
  )
  logical_fit <- fit(t_learner(per_arm_wf()), data = toy, treatment = got_email)

  expect_snapshot({
    print(binary_fit)
    print(character_fit)
    print(logical_fit)
  })
})

test_that("print() shows recipes and add_variables() preprocessing", {
  skip_if_not_installed("recipes")
  toy <- sim_toy_data()
  base_recipe <- recipes::recipe(spend ~ recency + history + newbie, data = toy)
  one_step <- recipes::step_normalize(base_recipe, recipes::all_numeric_predictors())
  # More than 5 steps: the first 5 are named, then how many more
  seven_steps <- Reduce(
    function(rec, i) recipes::step_mutate(rec, recency_copy = recency),
    seq_len(7),
    base_recipe
  )
  variables_wf <- workflows::workflow() |>
    workflows::add_variables(outcomes = spend, predictors = c(recency, history, newbie)) |>
    workflows::add_model(parsnip::linear_reg())

  expect_snapshot({
    print(t_learner(workflows::workflow(base_recipe, parsnip::linear_reg())))
    print(t_learner(workflows::workflow(one_step, parsnip::linear_reg())))
    print(t_learner(workflows::workflow(seven_steps, parsnip::linear_reg())))
    print(x_learner(variables_wf, effect_model = parsnip::linear_reg(), propensity = 0.5))
  })
})

test_that("print() describes the R-learner's weights and user-made folds", {
  toy <- sim_toy_data()
  lm_spec <- parsnip::linear_reg()
  set.seed(1)
  group_folds <- rsample::group_vfold_cv(toy, group = recency, v = 4)

  # A known 0.3 weights the effect model; a known 0.5 doesn't
  weighted_fit <- fit(
    r_learner(per_arm_wf(), effect_model = lm_spec, propensity = 0.3),
    data = toy, treatment = emailed, folds = toy_folds(toy)
  )
  grouped_fit <- fit(
    dr_learner(per_arm_wf(), effect_model = lm_spec, propensity = 0.5),
    data = toy, treatment = emailed, folds = group_folds
  )

  expect_snapshot({
    print(r_learner(per_arm_wf(), effect_model = lm_spec, propensity = 0.5))
    print(weighted_fit)
    print(grouped_fit)
  })
})

test_that("print() counts propensities below 0.01 or above 0.99", {
  toy <- sim_toy_data()
  # A propensity model that nearly sees the treatment itself
  set.seed(1)
  toy$leak <- toy$emailed + stats::rnorm(nrow(toy), sd = 0.15)
  leaky <- workflows::workflow(emailed ~ leak, parsnip::logistic_reg())

  fitted <- suppressWarnings(fit(
    dr_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = leaky),
    data = toy, treatment = emailed, folds = toy_folds(toy)
  ))
  expect_snapshot(print(fitted))
})

test_that("print() returns the object invisibly", {
  learner <- t_learner(per_arm_wf())
  fitted <- fit(learner, data = sim_toy_data(), treatment = emailed)

  expect_output(printed <- withVisible(print(learner)))
  expect_false(printed$visible)
  expect_identical(printed$value, learner)

  expect_output(printed <- withVisible(print(fitted)))
  expect_false(printed$visible)
  expect_identical(printed$value, fitted)
})

test_that("fit() stores the group sizes, folds, and propensity range", {
  toy <- sim_toy_data()
  n_treated <- sum(toy$emailed == 1)

  r_fit <- fit(
    r_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = propensity_wf()),
    data = toy, treatment = emailed, folds = toy_folds(toy)
  )
  expect_identical(r_fit$n, c(treated = n_treated, control = nrow(toy) - n_treated))
  expect_identical(r_fit$outcome_name, "spend")
  expect_identical(r_fit$folds$n, 5L)
  expect_identical(r_fit$folds$type, "vfold_cv")
  expect_length(r_fit$propensity_estimates$range, 2)
  expect_true(all(r_fit$propensity_estimates$range > 0 & r_fit$propensity_estimates$range < 1))

  # Nothing to summarize for a known propensity, or for the X-learner, which
  # never predicts propensities for the training rows
  dr_fit <- fit(
    dr_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = 0.5),
    data = toy, treatment = emailed, folds = toy_folds(toy)
  )
  x_fit <- fit(
    x_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = propensity_wf()),
    data = toy, treatment = emailed
  )
  expect_null(dr_fit$propensity_estimates)
  expect_null(x_fit$propensity_estimates)
  expect_null(x_fit$folds)
})

test_that("propensities are formatted from the nearer end", {
  expect_identical(format_propensity(0.4123), "0.41")
  expect_identical(format_propensity(0.598), "0.60")
  expect_identical(format_propensity(0.5), "0.50")
  expect_identical(format_propensity(0.9951), "0.9951")
  expect_identical(format_propensity(0.0043), "0.0043")
  expect_identical(format_propensity(0.0004), "<0.001")
  expect_identical(format_propensity(0.9996), ">0.999")
})

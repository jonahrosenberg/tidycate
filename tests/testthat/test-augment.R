test_that("augment() adds .pred_cate first, for every learner", {
  toy <- sim_toy_data()
  folds <- toy_folds(toy)
  fits <- list(
    s = fit(s_learner(interaction_wf()), data = toy, treatment = emailed),
    t = fit(t_learner(per_arm_wf()), data = toy, treatment = emailed),
    x = x_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = 0.5) |>
      fit(data = toy, treatment = emailed),
    r = r_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = 0.5) |>
      fit(data = toy, treatment = emailed, folds = folds),
    dr = dr_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = 0.5) |>
      fit(data = toy, treatment = emailed, folds = folds)
  )

  for (fitted in fits) {
    augmented <- augment(fitted, new_data = toy[1:10, ])
    expect_s3_class(augmented, "tbl_df")
    expect_named(augmented, c(".pred_cate", names(toy)))
    expect_identical(augmented$.pred_cate, predict(fitted, new_data = toy[1:10, ])$.pred_cate)
    expect_identical(augmented[-1], toy[1:10, ])
  }
})

test_that("augment() doesn't need the treatment column", {
  toy <- sim_toy_data()
  fitted <- fit(t_learner(per_arm_wf()), data = toy, treatment = emailed)
  new_data <- dplyr::select(toy, -emailed)
  expect_named(augment(fitted, new_data = new_data), c(".pred_cate", names(new_data)))
})

effect_spec <- function() parsnip::linear_reg()

test_that("R- and DR-learner fits keep their cross-fitted propensities", {
  toy <- sim_toy_data()
  r_fit <- r_learner(per_arm_wf(), effect_model = effect_spec(), propensity = propensity_wf()) |>
    fit(data = toy, treatment = emailed, folds = toy_folds(toy))
  expect_named(r_fit$propensities, c(".propensity", "emailed"))
  expect_identical(nrow(r_fit$propensities), 400L)
  expect_identical(r_fit$propensities$emailed, toy$emailed)
  expect_equal(range(r_fit$propensities$.propensity), r_fit$propensity_estimates$range)

  dr_fit <- dr_learner(per_arm_wf(), effect_model = effect_spec(), propensity = propensity_wf()) |>
    fit(data = toy, treatment = emailed, folds = toy_folds(toy))
  expect_named(dr_fit$propensities, c(".propensity", "emailed"))
  expect_equal(range(dr_fit$propensities$.propensity), dr_fit$propensity_estimates$range)

  # With a known propensity, there's nothing to keep
  known <- r_learner(per_arm_wf(), effect_model = effect_spec(), propensity = 0.5) |>
    fit(data = toy, treatment = emailed)
  expect_null(known$propensities)
})

test_that("plot_overlap() plots an R- or DR-learner fit's propensities", {
  toy <- sim_toy_data()
  fitted <- dr_learner(per_arm_wf(), effect_model = effect_spec(), propensity = propensity_wf()) |>
    fit(data = toy, treatment = emailed, folds = toy_folds(toy))
  plot <- plot_overlap(fitted, bins = 20)
  expect_s3_class(plot, "ggplot")
  expect_identical(layer_geoms(plot), c("GeomBar", "GeomVline"))
  expect_identical(plot$labels$fill, "emailed")
  counts <- ggplot2::layer_data(plot, 1)
  expect_equal(sum(counts$count), 400)
})

test_that("plot_overlap() plots an X-learner's propensities for new data", {
  toy <- sim_toy_data()
  test <- sim_toy_data(n = 200, seed = 2)
  fitted <- x_learner(per_arm_wf(), effect_model = effect_spec(), propensity = propensity_wf()) |>
    fit(data = toy, treatment = emailed)
  plot <- plot_overlap(fitted, new_data = test, bins = 20)
  counts <- ggplot2::layer_data(plot, 1)
  expect_equal(sum(counts$count), 200)

  expect_snapshot(error = TRUE, plot_overlap(fitted))
  expect_snapshot(error = TRUE, plot_overlap(fitted, new_data = dplyr::select(test, -emailed)))
})

test_that("plot_overlap() takes a data frame of propensities", {
  propensities <- tibble::tibble(
    p = c(0.2, 0.4, 0.5, 0.6, 0.8, 0.9),
    group = c("a", "a", "a", "b", "b", "b")
  )
  plot <- plot_overlap(propensities, propensity = p, treatment = group, bins = 5)
  expect_identical(plot$labels$fill, "group")
  expect_equal(sum(ggplot2::layer_data(plot, 1)$count), 6)
})

test_that("plot_overlap() explains when there's nothing to plot", {
  toy <- sim_toy_data()
  known <- r_learner(per_arm_wf(), effect_model = effect_spec(), propensity = 0.5) |>
    fit(data = toy, treatment = emailed)
  expect_snapshot(error = TRUE, plot_overlap(known))

  x_known <- x_learner(per_arm_wf(), effect_model = effect_spec(), propensity = 0.5) |>
    fit(data = toy, treatment = emailed)
  expect_snapshot(error = TRUE, plot_overlap(x_known, new_data = toy))

  s_fit <- s_learner(interaction_wf()) |>
    fit(data = toy, treatment = emailed)
  expect_snapshot(error = TRUE, plot_overlap(s_fit))

  estimated <- r_learner(per_arm_wf(), effect_model = effect_spec(),
                         propensity = propensity_wf()) |>
    fit(data = toy, treatment = emailed, folds = toy_folds(toy))
  expect_snapshot(error = TRUE, plot_overlap(estimated, new_data = toy))
})

test_that("overlap plots look right", {
  skip_if_not_installed("vdiffr")
  toy <- sim_toy_data()
  fitted <- dr_learner(per_arm_wf(), effect_model = effect_spec(), propensity = propensity_wf()) |>
    fit(data = toy, treatment = emailed, folds = toy_folds(toy))
  vdiffr::expect_doppelganger("overlap dr fit", plot_overlap(fitted, bins = 20))
})

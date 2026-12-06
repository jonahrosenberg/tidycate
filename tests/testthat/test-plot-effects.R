test_that("plot_effect_hist() draws one histogram per model", {
  scored <- scored_models()
  plot <- plot_effect_hist(scored, bins = 20)
  expect_s3_class(plot, "ggplot")
  expect_identical(layer_geoms(plot), "GeomBar")
  expect_identical(plot$labels$x, "Estimated effect")
  counts <- ggplot2::layer_data(plot, 1)
  # 20 bins for each of the two models, counting all 400 units each
  expect_identical(nrow(counts), 40L)
  expect_equal(sum(counts$count), 800)

  # Without groups, one histogram, with no fill by model
  one <- plot_effect_hist(dplyr::ungroup(scored) |> dplyr::filter(model == "true"))
  expect_null(one$mapping$fill)
})

test_that("plot_effect_by() draws the mean estimate at each of a few values", {
  scored <- scored_models()
  plot <- plot_effect_by(scored, recency)
  expect_identical(layer_geoms(plot), c("GeomPoint", "GeomLine"))
  means <- ggplot2::layer_data(plot, 2)
  # 12 recency values for each of the two models
  expect_identical(nrow(means), 24L)
  true_means <- scored |>
    dplyr::ungroup() |>
    dplyr::filter(model == "true") |>
    dplyr::summarize(effect = mean(.pred_cate), .by = recency)
  expect_true(all(true_means$effect %in% means$y))

  # The jitter has a fixed seed, so the plot is the same every time
  expect_identical(ggplot2::layer_data(plot, 1), ggplot2::layer_data(plot_effect_by(scored, recency), 1))
})

test_that("plot_effect_by() draws a smooth line for a feature with many values", {
  plot <- plot_effect_by(scored_models(), history)
  expect_identical(layer_geoms(plot), c("GeomPoint", "GeomSmooth"))
  expect_no_error(ggplot2::layer_data(plot, 2))
})

test_that("plot_effect_by() draws box plots for a factor feature", {
  scored <- dplyr::mutate(scored_models(), newbie = factor(newbie, labels = c("no", "yes")))
  plot <- plot_effect_by(scored, newbie)
  expect_identical(layer_geoms(plot), "GeomBoxplot")
})

test_that("the effect plots' inputs are checked", {
  scored <- scored_models()
  expect_snapshot(error = TRUE, plot_effect_hist(scored, estimate = model))
  expect_snapshot(error = TRUE, plot_effect_hist(scored, bins = 0))
  expect_snapshot(error = TRUE, plot_effect_by(scored))
  expect_snapshot(error = TRUE, {
    dated <- dplyr::mutate(scored, day = as.Date("2026-12-01") + recency)
    plot_effect_by(dated, day)
  })
})

test_that("effect plots look right", {
  skip_if_not_installed("vdiffr")
  scored <- scored_models()
  vdiffr::expect_doppelganger("effect histogram", plot_effect_hist(scored, bins = 20))
  vdiffr::expect_doppelganger("effect by recency", plot_effect_by(scored, recency))
  scored_factor <- dplyr::mutate(scored, newbie = factor(newbie, labels = c("no", "yes")))
  vdiffr::expect_doppelganger("effect by newbie", plot_effect_by(scored_factor, newbie))
})

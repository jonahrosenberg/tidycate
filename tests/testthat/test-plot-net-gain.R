test_that("plot_net_gain() subtracts the cost and marks each peak", {
  curve <- qini_curve(scored_models(), truth = spend, estimate = .pred_cate,
                      treatment = emailed)
  plot <- plot_net_gain(curve, cost = 4)
  expect_s3_class(plot, "ggplot")
  expect_identical(layer_geoms(plot), c("GeomHline", "GeomLine", "GeomPoint"))
  expect_identical(plot$labels$y, "Net gain per unit (cost 4 per treated unit)")

  line <- ggplot2::layer_data(plot, 2)
  expect_setequal(line$y, curve$.gain - 4 * curve$.share)
  peaks <- ggplot2::layer_data(plot, 3)
  expected <- dplyr::summarize(curve, best = max(.gain - 4 * .share))
  expect_setequal(peaks$y, expected$best)
})

test_that("plot_net_gain()'s inputs are checked", {
  scored <- scored_models()
  curve <- qini_curve(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
  expect_snapshot(error = TRUE, plot_net_gain(scored, cost = 4))
  expect_snapshot(error = TRUE, plot_net_gain(curve))
  expect_snapshot(error = TRUE, plot_net_gain(curve, cost = -1))
})

test_that("net gain plots look right", {
  skip_if_not_installed("vdiffr")
  curve <- qini_curve(scored_models(), truth = spend, estimate = .pred_cate,
                      treatment = emailed)
  vdiffr::expect_doppelganger("net gain", plot_net_gain(curve, cost = 4))
})

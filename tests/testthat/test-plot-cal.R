two_tables <- function() {
  cate_cal_table(scored_models(), truth = spend, estimate = .pred_cate,
                 treatment = emailed, bins = 5)
}

test_that("the default plot has both reference lines and error bars", {
  table <- two_tables()
  plot <- autoplot(table)
  expect_s3_class(plot, "ggplot")
  expect_identical(layer_geoms(plot),
                   c("GeomAbline", "GeomHline", "GeomLine", "GeomPoint", "GeomErrorbar"))
  expect_identical(plot$labels$x, "Mean estimated effect in the bin")
  expect_identical(plot$labels$y, "Observed effect in the bin")

  dots <- ggplot2::layer_data(plot, 4)
  expect_setequal(dots$x, table$.mean_estimate)
  expect_setequal(dots$y, table$.observed)
  bars <- ggplot2::layer_data(plot, 5)
  expect_setequal(bars$ymax, table$.observed + 1.96 * table$.std_error)

  # The overall line: each model's bins' observed effects, averaged by size
  overall <- ggplot2::layer_data(plot, 2)
  expected <- dplyr::summarize(
    table, overall = stats::weighted.mean(.observed, .n_treated + .n_control)
  )
  expect_setequal(overall$yintercept, expected$overall)
})

test_that("the error bars and reference lines can be turned off", {
  plot <- autoplot(two_tables(), std_error = FALSE, diagonal = FALSE, overall = FALSE)
  expect_identical(layer_geoms(plot), c("GeomLine", "GeomPoint"))
})

test_that("bins without both groups are left out", {
  # 4 bins of 2 customers each have both groups; 8 bins of 1 don't
  scored <- hand_scored()
  table <- cate_cal_table(scored, truth = spend, estimate = .pred_cate,
                          treatment = emailed, bins = 4)
  table$.observed[2] <- NA
  plot <- autoplot(table)
  expect_identical(nrow(ggplot2::layer_data(plot, 4)), 3L)

  single <- cate_cal_table(scored, truth = spend, estimate = .pred_cate,
                           treatment = emailed, bins = 8)
  expect_snapshot(error = TRUE, autoplot(single))
})

test_that("autoplot()'s arguments are checked", {
  table <- two_tables()
  expect_snapshot(error = TRUE, autoplot(table, std_error = "yes"))
  expect_snapshot(error = TRUE, autoplot(table, diagonal = NA))
})

test_that("calibration plots look right", {
  skip_if_not_installed("vdiffr")
  table <- two_tables()
  vdiffr::expect_doppelganger("calibration default", autoplot(table))
  vdiffr::expect_doppelganger(
    "calibration bare",
    autoplot(table, std_error = FALSE, diagonal = FALSE, overall = FALSE)
  )
})

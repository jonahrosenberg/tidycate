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

test_that("`band` adds a shaded band under the line, with or without the error bars", {
  table <- two_tables()
  plot <- autoplot(table, std_error = FALSE, band = TRUE)
  expect_identical(layer_geoms(plot),
                   c("GeomAbline", "GeomHline", "GeomRibbon", "GeomLine", "GeomPoint"))
  expect_false(is.null(plot$mapping$fill))
  band <- ggplot2::layer_data(plot, 3)
  expect_equal(sort(band$x), sort(table$.mean_estimate))
  expect_equal(sort(band$ymax), sort(table$.observed + 1.96 * table$.std_error))
  expect_equal(sort(band$ymin), sort(table$.observed - 1.96 * table$.std_error))

  both <- autoplot(table, band = TRUE)
  expect_identical(
    layer_geoms(both),
    c("GeomAbline", "GeomHline", "GeomRibbon", "GeomLine", "GeomPoint", "GeomErrorbar")
  )
})

test_that("both axes get equal scales and the same limits", {
  table <- two_tables()
  # Wide enough for the error bars
  plot <- autoplot(table)
  covered <- range(c(table$.mean_estimate,
                     table$.observed - 1.96 * table$.std_error,
                     table$.observed + 1.96 * table$.std_error))
  expect_identical(plot$coordinates$ratio, 1)
  expect_equal(plot$coordinates$limits$x, covered)
  expect_equal(plot$coordinates$limits$y, covered)
  ranges <- ggplot2::ggplot_build(plot)$layout$panel_params[[1]]
  expect_identical(ranges$x.range, ranges$y.range)

  # Or the band
  band <- autoplot(table, std_error = FALSE, band = TRUE)
  expect_equal(band$coordinates$limits$x, covered)

  # Without either, the estimates and observed effects
  bare <- autoplot(table, std_error = FALSE)
  expect_equal(bare$coordinates$limits$y,
               range(c(table$.mean_estimate, table$.observed)))
})

test_that("bins without a standard error get no error bar or band, quietly", {
  # 4 bins of 2 customers, one in each group: no standard errors
  table <- cate_cal_table(hand_scored(), truth = spend, estimate = .pred_cate,
                          treatment = emailed, bins = 4)
  expect_true(all(is.na(table$.std_error)))
  plot <- autoplot(table, band = TRUE)
  expect_identical(nrow(ggplot2::layer_data(plot, 3)), 0L)
  expect_identical(nrow(ggplot2::layer_data(plot, 6)), 0L)
  expect_no_warning(draw_plot(plot))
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
  expect_snapshot(error = TRUE, autoplot(table, band = "yes"))
})

test_that("calibration plots look right", {
  skip_if_not_installed("vdiffr")
  table <- two_tables()
  vdiffr::expect_doppelganger("calibration default", autoplot(table))
  vdiffr::expect_doppelganger(
    "calibration bare",
    autoplot(table, std_error = FALSE, diagonal = FALSE, overall = FALSE)
  )
  vdiffr::expect_doppelganger("calibration band", autoplot(table, std_error = FALSE, band = TRUE))
})

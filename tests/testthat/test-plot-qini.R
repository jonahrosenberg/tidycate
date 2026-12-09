two_curves <- function() {
  qini_curve(scored_models(), truth = spend, estimate = .pred_cate, treatment = emailed)
}

test_that("the default plot draws each model's whole curve and the random line", {
  curve <- two_curves()
  plot <- autoplot(curve)
  expect_s3_class(plot, "ggplot")
  expect_identical(layer_geoms(plot), c("GeomLine", "GeomLine"))
  expect_identical(plot$labels$x, "Share treated, highest estimate first")
  expect_identical(plot$labels$y, "Gain per unit")

  # Every point of both curves, with gain on the y-axis
  line <- ggplot2::layer_data(plot, 2)
  expect_identical(nrow(line), nrow(curve))
  expect_setequal(line$y, curve$.gain)

  # The random line runs to each curve's end, the overall difference in means
  random <- ggplot2::layer_data(plot, 1)
  ends <- dplyr::summarize(curve, end = dplyr::last(.gain))
  expect_setequal(random$y[random$x == 1], ends$end)
  expect_identical(unique(random$y[random$x == 0]), 0)
})

test_that("`ntiles` draws the line through n-tile points only", {
  curve <- qini_curve(sim_toy_data() |> dplyr::mutate(.pred_cate = history),
                      truth = spend, estimate = .pred_cate, treatment = emailed)
  plot <- autoplot(curve, ntiles = 10, random = FALSE)
  line <- ggplot2::layer_data(plot, 1)
  # 400 distinct estimates, so each 10% is exactly 40 more units
  expect_equal(line$x, seq(0, 1, by = 0.1))
  expect_equal(line$y, curve$.gain[match(seq(0, 400, by = 40), round(curve$.share * 400))])
})

test_that("`points` adds dots with 95% error bars at every 10%", {
  curve <- qini_curve(sim_toy_data() |> dplyr::mutate(.pred_cate = history),
                      truth = spend, estimate = .pred_cate, treatment = emailed)
  plot <- autoplot(curve, points = TRUE)
  expect_identical(layer_geoms(plot),
                   c("GeomLine", "GeomLine", "GeomErrorbar", "GeomPoint"))
  dots <- ggplot2::layer_data(plot, 4)
  expect_equal(dots$x, seq(0.1, 1, by = 0.1))
  bars <- ggplot2::layer_data(plot, 3)
  at_dots <- curve[match(round(dots$x * 400), round(curve$.share * 400)), ]
  expect_equal(bars$ymax, at_dots$.gain + 1.96 * at_dots$.std_error)
  expect_equal(bars$ymin, at_dots$.gain - 1.96 * at_dots$.std_error)
})

test_that("`band` adds a shaded 95% band under the line, through the same points", {
  curve <- two_curves()
  plot <- autoplot(curve, band = TRUE)
  expect_identical(layer_geoms(plot), c("GeomLine", "GeomRibbon", "GeomLine"))
  # The models fill the bands, mapped for the whole plot
  expect_false(is.null(plot$mapping$fill))

  band <- ggplot2::layer_data(plot, 2)
  with_se <- dplyr::filter(dplyr::ungroup(curve), !is.na(.std_error))
  expect_identical(nrow(band), nrow(with_se))
  expect_equal(sort(band$ymax), sort(with_se$.gain + 1.96 * with_se$.std_error))
  expect_equal(sort(band$ymin), sort(with_se$.gain - 1.96 * with_se$.std_error))

  # A separate toggle from the dots' error bars
  both <- autoplot(curve, band = TRUE, points = TRUE)
  expect_identical(layer_geoms(both),
                   c("GeomLine", "GeomRibbon", "GeomLine", "GeomErrorbar", "GeomPoint"))
})

test_that("the band leaves out points without a standard error, quietly", {
  # Near the start, one group has a single customer, so no standard error
  curve <- qini_curve(sim_toy_data() |> dplyr::mutate(.pred_cate = history),
                      truth = spend, estimate = .pred_cate, treatment = emailed)
  expect_true(anyNA(curve$.std_error))
  plot <- autoplot(curve, band = TRUE, random = FALSE)
  band <- ggplot2::layer_data(plot, 1)
  expect_identical(nrow(band), sum(!is.na(curve$.std_error)))
  expect_no_warning(draw_plot(plot))
})

test_that("with `ntiles`, the band joins the n-tile points", {
  curve <- qini_curve(sim_toy_data() |> dplyr::mutate(.pred_cate = history),
                      truth = spend, estimate = .pred_cate, treatment = emailed)
  plot <- autoplot(curve, ntiles = 10, band = TRUE, random = FALSE)
  band <- ggplot2::layer_data(plot, 1)
  line <- ggplot2::layer_data(plot, 2)
  expect_equal(band$x, line$x)
  at_line <- curve[match(round(line$x * 400), round(curve$.share * 400)), ]
  expect_equal(band$ymax, at_line$.gain + 1.96 * at_line$.std_error)
})

test_that("with `type = \"average\"`, the band is divided by the share too", {
  curve <- two_curves()
  plot <- autoplot(curve, type = "average", band = TRUE, random = FALSE)
  band <- ggplot2::layer_data(plot, 1)
  with_se <- dplyr::filter(dplyr::ungroup(curve), .share > 0, !is.na(.std_error))
  expect_equal(sort(band$ymax),
               sort((with_se$.gain + 1.96 * with_se$.std_error) / with_se$.share))
  expect_equal(sort(band$ymin),
               sort((with_se$.gain - 1.96 * with_se$.std_error) / with_se$.share))
})

test_that("`k` marks the top group of uplift_at_k(), labeled in the legend", {
  scored <- sim_toy_data() |> dplyr::mutate(.pred_cate = history)
  curve <- qini_curve(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
  plot <- autoplot(curve, type = "average", k = 0.3)
  expect_identical(layer_geoms(plot), c("GeomLine", "GeomLine", "GeomVline", "GeomPoint"))
  expect_identical(ggplot2::layer_data(plot, 3)$xintercept, 0.3)

  # The diamond's height is uplift at 30%, the average effect in that group
  marker <- ggplot2::layer_data(plot, 4)
  expect_equal(marker$y, uplift_at_k_vec(scored$spend, scored$.pred_cate, scored$emailed))
  expect_identical(ggplot2::get_guide_data(plot, "shape")$.label, "Top 30%")
})

test_that("with several models, the `k` marker stays out of the model legend", {
  curve <- two_curves()
  # The drawn legends, in the order shown
  legends <- function(plot) {
    table <- draw_plot(plot)
    box <- table$grobs[[which(table$layout$name == "guide-box-right")]]
    box$grobs[grepl("^guides", box$layout$name)]
  }
  # The glyphs drawn in a legend's first key
  key_glyphs <- function(legend) {
    key <- legend$grobs[[which(legend$layout$name == "key-1-1-bg")]]
    names(key$childrenOrder)[-1]
  }

  plot <- autoplot(curve, points = TRUE, k = 0.3)
  drawn <- legends(plot)
  expect_length(drawn, 2)
  # The model key has the line, the error bar, and the small dot, but not the
  # big diamond
  expect_length(key_glyphs(drawn[[1]]), 3)
  expect_identical(sum(grepl("^geom_point", key_glyphs(drawn[[1]]))), 1L)

  # With a band, colour and fill share one model legend
  drawn <- legends(autoplot(curve, band = TRUE, k = 0.3))
  expect_length(drawn, 2)
  expect_identical(sum(grepl("^geom_point", key_glyphs(drawn[[1]]))), 0L)
  expect_identical(sum(grepl("^geom_ribbon", key_glyphs(drawn[[1]]))), 1L)
})

test_that("`type = \"average\"` shows the gain divided by the share", {
  curve <- two_curves()
  plot <- autoplot(curve, type = "average")
  expect_identical(plot$labels$y, "Average effect in the top group")
  line <- ggplot2::layer_data(plot, 2)
  points <- dplyr::filter(curve, .share > 0)
  expect_setequal(line$y, points$.gain / points$.share)

  # The random line is flat at the overall effect
  random <- ggplot2::layer_data(plot, 1)
  ends <- dplyr::summarize(curve, end = dplyr::last(.gain))
  expect_setequal(random$y, ends$end)
})

test_that("`shares` shows part of the curve, keeping n-tile points by their n-tile", {
  # 400 distinct estimates, so every 1% is exactly 4 more units
  curve <- qini_curve(sim_toy_data() |> dplyr::mutate(.pred_cate = history),
                      truth = spend, estimate = .pred_cate, treatment = emailed)
  plot <- autoplot(curve, shares = c(0, 0.1), ntiles = 100, random = FALSE)
  line <- ggplot2::layer_data(plot, 1)
  expect_equal(line$x, seq(0, 0.1, by = 0.01))

  # Through every point, only those within the range
  all_points <- ggplot2::layer_data(autoplot(curve, shares = c(0.5, 1), random = FALSE), 1)
  expect_gte(min(all_points$x), 0.5)
})

test_that("an ungrouped curve is one line, without colors", {
  curve <- qini_curve(sim_toy_data() |> dplyr::mutate(.pred_cate = tau),
                      truth = spend, estimate = .pred_cate, treatment = emailed)
  plot <- autoplot(curve)
  expect_null(plot$mapping$colour)
  expect_null(autoplot(curve, band = TRUE)$mapping$fill)
})

test_that("autoplot()'s arguments are checked", {
  curve <- two_curves()
  expect_snapshot(error = TRUE, autoplot(curve, type = "lift"))
  expect_snapshot(error = TRUE, autoplot(curve, ntiles = 0))
  expect_snapshot(error = TRUE, autoplot(curve, points = "yes"))
  expect_snapshot(error = TRUE, autoplot(curve, k = 2))
  expect_snapshot(error = TRUE, autoplot(curve, shares = c(0.5, 0.1)))
  expect_snapshot(error = TRUE, autoplot(curve, colour = "red"))
  expect_snapshot(error = TRUE, autoplot(curve, band = 1))
})

test_that("Qini curve plots look right", {
  skip_if_not_installed("vdiffr")
  curve <- two_curves()
  vdiffr::expect_doppelganger("qini default", autoplot(curve))
  vdiffr::expect_doppelganger("qini points and k", autoplot(curve, points = TRUE, k = 0.3))
  vdiffr::expect_doppelganger(
    "qini average from 5%",
    autoplot(curve, type = "average", shares = c(0.05, 1), ntiles = 20, points = TRUE)
  )
  vdiffr::expect_doppelganger("qini band", autoplot(curve, band = TRUE))
  vdiffr::expect_doppelganger(
    "qini average band",
    autoplot(curve, type = "average", shares = c(0.05, 1), band = TRUE)
  )
  vdiffr::expect_doppelganger("qini band and k", autoplot(curve, band = TRUE, k = 0.3))
})

# The true Qini coefficient of a ranking, from the true effects: the same
# curve and area as qini_coef(), with each top group's true total effect in
# place of its observed difference in means
true_qini <- function(estimate, tau) {
  thresholds <- sort(unique(estimate), decreasing = TRUE)
  share <- c(0, vapply(thresholds, \(t) mean(estimate >= t), numeric(1)))
  gain <- c(0, vapply(thresholds, \(t) sum(tau[estimate >= t]) / length(tau), numeric(1)))
  above_random <- gain - share * gain[length(gain)]
  sum(diff(share) * (above_random[-1] + above_random[-length(above_random)]) / 2)
}

# Qini curve ----------------------------------------------------------------

test_that("qini_curve() matches the curve worked out by hand", {
  # Sorted by estimate, highest first. The first customer alone has no
  # control customer, so that point is left out. Then, for example, the top
  # three: emailed customers spent 10 and 6 (mean 8), the one not emailed
  # spent 2, so the gain is (8 - 2) x 3/8 = 9/4.
  curve <- qini_curve(hand_scored(), truth = spend, estimate = .pred_cate,
                      treatment = emailed)
  expected <- tibble::tibble(
    .threshold = c(Inf, 7, 6, 5, 4, 3, 2, 1),
    .n_treated = c(0L, 1L, 2L, 2L, 3L, 3L, 4L, 4L),
    .n_control = c(0L, 1L, 1L, 2L, 2L, 3L, 3L, 4L),
    .share     = c(0, 2, 3, 4, 5, 6, 7, 8) / 8,
    .gain      = c(0, 2, 9 / 4, 5 / 2, 25 / 12, 2, 7 / 6, 3 / 2)
  )
  expect_s3_class(curve, c("qini_df", "tbl_df"))
  expect_equal(tibble::as_tibble(curve), expected)
})

test_that("tied estimates enter the curve together", {
  scored <- hand_scored()
  scored$.pred_cate <- c(8, 8, 8, 5, 5, 3, 3, 3)
  curve <- qini_curve(scored, truth = spend, estimate = .pred_cate, treatment = emailed)

  expect_identical(curve$.threshold, c(Inf, 8, 5, 3))
  expect_equal(curve$.share, c(0, 3, 5, 8) / 8)

  # So row order doesn't matter
  shuffled <- scored[c(3, 1, 8, 2, 5, 7, 4, 6), ]
  expect_identical(
    qini_curve(shuffled, truth = spend, estimate = .pred_cate, treatment = emailed),
    curve
  )
})

# Qini coefficient ----------------------------------------------------------

test_that("qini_coef() matches the area worked out by hand", {
  # The curve's height above the random line (from (0, 0) to (1, 3/2)) at
  # each point is 0, 13/8, 27/16, 7/4, 55/48, 7/8, -7/48, and 0. By the
  # trapezoid rule, the area is 13/64 + 588/768 = 31/32.
  qini <- qini_coef(hand_scored(), truth = spend, estimate = .pred_cate,
                    treatment = emailed)
  expect_s3_class(qini, "tbl_df")
  expect_named(qini, c(".metric", ".estimator", ".estimate"))
  expect_identical(qini$.metric, "qini_coef")
  expect_identical(qini$.estimator, "standard")
  expect_equal(qini$.estimate, 31 / 32)

  scored <- hand_scored()
  expect_equal(qini_coef_vec(scored$spend, scored$.pred_cate, scored$emailed), 31 / 32)
})

test_that("constant estimates give a Qini coefficient of 0", {
  scored <- dplyr::mutate(hand_scored(), .pred_cate = 1)
  qini <- qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
  expect_identical(qini$.estimate, 0)
})

test_that("on a large sample, the Qini coefficient is close to the true one", {
  toy <- sim_toy_data(n = 50000, seed = 2)
  estimated <- qini_coef_vec(toy$spend, toy$tau, toy$emailed)
  expect_equal(estimated, true_qini(toy$tau, toy$tau), tolerance = 0.1)

  # A ranking with no information scores about 0
  set.seed(3)
  random_ranking <- stats::runif(nrow(toy))
  expect_lt(abs(qini_coef_vec(toy$spend, random_ranking, toy$emailed)), 0.15)
})

test_that("qini_coef() and uplift_at_k() work in a metric set", {
  scored <- hand_scored()
  uplift_metrics <- yardstick::metric_set(qini_coef, uplift_at_k)
  scores <- uplift_metrics(scored, truth = spend, estimate = .pred_cate,
                           treatment = emailed, k = 0.5)
  expect_identical(scores$.metric, c("qini_coef", "uplift_at_k"))
  expect_equal(scores$.estimate, c(31 / 32, 5))

  # A factor treatment's treated_level is passed on too
  scored$emailed <- ifelse(scored$emailed == 1, "yes", "no")
  expect_identical(
    uplift_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                   treated_level = "yes", k = 0.5),
    scores
  )
})

test_that("other metrics in the same set ignore the treatment", {
  scored <- hand_scored()
  mixed <- yardstick::metric_set(qini_coef, yardstick::rmse)
  scores <- mixed(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
  expect_equal(scores$.estimate[2], yardstick::rmse_vec(scored$spend, scored$.pred_cate))
})

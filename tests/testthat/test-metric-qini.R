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
  #
  # Standard errors: share x sqrt(var(treated) / n_treated + var(control) /
  # n_control), NA while a group has one unit. The top four: emailed spent 10
  # and 6 (variance 8), not emailed 2 and 4 (variance 2), so the standard
  # error is 1/2 x sqrt(8/2 + 2/2) = sqrt(5)/2. The top five adds an emailed
  # 3 (variance 37/3): 5/8 x sqrt(37/9 + 1) = 5 sqrt(46) / 24. The top six
  # adds a not-emailed 5 (variance 7/3): 3/4 x sqrt(37/9 + 7/9) = sqrt(11)/2.
  # The top seven adds an emailed 1 (variance 46/3): 7/8 x sqrt(46/12 + 7/9).
  # All eight add a not-emailed 3 (variance 5/3): sqrt(46/12 + 5/12).
  curve <- qini_curve(hand_scored(), truth = spend, estimate = .pred_cate,
                      treatment = emailed)
  expected <- tibble::tibble(
    .threshold = c(Inf, 7, 6, 5, 4, 3, 2, 1),
    .n_treated = c(0L, 1L, 2L, 2L, 3L, 3L, 4L, 4L),
    .n_control = c(0L, 1L, 1L, 2L, 2L, 3L, 3L, 4L),
    .share     = c(0, 2, 3, 4, 5, 6, 7, 8) / 8,
    .gain      = c(0, 2, 9 / 4, 5 / 2, 25 / 12, 2, 7 / 6, 3 / 2),
    .std_error = c(0, NA, NA, sqrt(5) / 2, 5 * sqrt(46) / 24, sqrt(11) / 2,
                   7 / 8 * sqrt(46 / 12 + 7 / 9), sqrt(51 / 12))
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

test_that("the curve's standard errors don't lose precision with large outcomes", {
  # Shifting every outcome by a constant changes no difference in means, so
  # no standard error should change either
  scored <- sim_toy_data()
  scored$.pred_cate <- scored$tau
  shifted <- dplyr::mutate(scored, spend = spend + 1e8)
  curve <- qini_curve(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
  curve_shifted <- qini_curve(shifted, truth = spend, estimate = .pred_cate,
                              treatment = emailed)
  expect_equal(curve_shifted$.std_error, curve$.std_error, tolerance = 1e-8)
})

test_that("qini_curve() keeps grouped data grouped", {
  scored <- dplyr::bind_rows(
    dplyr::mutate(hand_scored(), learner = "a"),
    dplyr::mutate(hand_scored(), learner = "b", .pred_cate = rev(.pred_cate))
  )
  curve <- qini_curve(dplyr::group_by(scored, learner), truth = spend,
                      estimate = .pred_cate, treatment = emailed)
  expect_s3_class(curve, c("qini_df", "grouped_df"))
  expect_identical(dplyr::group_vars(curve), "learner")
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

# Standard errors -------------------------------------------------------------

test_that("std_error = FALSE (default) leaves the output unchanged", {
  qini <- qini_coef(hand_scored(), truth = spend, estimate = .pred_cate,
                    treatment = emailed, std_error = FALSE)
  expect_named(qini, c(".metric", ".estimator", ".estimate"))
})

test_that("the Qini coefficient's standard error comes from half-samples", {
  toy <- sim_toy_data()
  set.seed(10)
  qini <- qini_coef(toy, truth = spend, estimate = tau, treatment = emailed,
                    std_error = TRUE, times = 50)
  expect_named(qini, c(".metric", ".estimator", ".estimate", ".std_error",
                       ".lower", ".upper"))

  # By hand: the standard deviation of the coefficient on 50 random halves
  set.seed(10)
  halves <- vapply(1:50, function(i) {
    rows <- sample.int(400, 200)
    qini_coef_vec(toy$spend[rows], toy$tau[rows], toy$emailed[rows])
  }, numeric(1))
  expect_equal(qini$.std_error, stats::sd(halves))
  expect_equal(qini$.estimate,
               qini_coef_vec(toy$spend, toy$tau, toy$emailed))
  expect_equal(qini$.upper - qini$.estimate, stats::qnorm(0.975) * qini$.std_error)
  expect_equal(qini$.estimate - qini$.lower, stats::qnorm(0.975) * qini$.std_error)

  # A 90% interval is narrower
  set.seed(10)
  qini_90 <- qini_coef(toy, truth = spend, estimate = tau, treatment = emailed,
                       std_error = TRUE, times = 50, level = 0.9)
  expect_equal(qini_90$.upper - qini_90$.estimate, stats::qnorm(0.95) * qini$.std_error)
})

test_that("the same seed gives the same standard error", {
  toy <- sim_toy_data()
  score <- function() {
    qini_coef(toy, truth = spend, estimate = tau, treatment = emailed,
              std_error = TRUE, times = 20)
  }
  set.seed(1)
  first <- score()
  set.seed(1)
  expect_identical(score(), first)
})

test_that("standard errors work in a metric set and on grouped data", {
  toy <- sim_toy_data()
  scored <- dplyr::bind_rows(
    dplyr::mutate(toy, learner = "a", .pred_cate = tau),
    dplyr::mutate(toy, learner = "b", .pred_cate = -tau)
  )
  grouped <- dplyr::group_by(scored, learner)
  uplift_metrics <- yardstick::metric_set(qini_coef, uplift_at_k, yardstick::rmse)

  set.seed(4)
  scores <- uplift_metrics(grouped, truth = spend, estimate = .pred_cate,
                           treatment = emailed, std_error = TRUE, times = 20)
  expect_identical(scores$.metric, rep(c("qini_coef", "uplift_at_k", "rmse"), each = 2))
  expect_false(anyNA(scores$.std_error[1:4]))
  expect_identical(scores$.std_error[5:6], c(NA_real_, NA_real_))

  # Each group's resamples come in order, from one seed
  set.seed(4)
  separately <- dplyr::bind_rows(
    qini_coef(dplyr::filter(scored, learner == "a"), truth = spend, estimate = .pred_cate,
              treatment = emailed, std_error = TRUE, times = 20),
    qini_coef(dplyr::filter(scored, learner == "b"), truth = spend, estimate = .pred_cate,
              treatment = emailed, std_error = TRUE, times = 20)
  )
  expect_equal(scores$.std_error[1:2], separately$.std_error)
})

test_that("no estimate means no standard error", {
  scored <- dplyr::bind_rows(
    dplyr::mutate(hand_scored(), learner = "a"),
    dplyr::mutate(hand_scored(), learner = "b", emailed = 1)
  )
  set.seed(1)
  expect_snapshot(
    qini <- qini_coef(dplyr::group_by(scored, learner), truth = spend,
                      estimate = .pred_cate, treatment = emailed, std_error = TRUE)
  )
  expect_identical(qini$.std_error[2], NA_real_)
  expect_false(is.na(qini$.std_error[1]))
})

test_that("the standard-error arguments are checked", {
  scored <- hand_scored()
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
              std_error = 1)
  })
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
              std_error = TRUE, level = 95)
  })
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
              std_error = TRUE, times = 2.5)
  })
  expect_snapshot(error = TRUE, {
    qini_coef_vec(scored$spend, scored$.pred_cate, scored$emailed, std_error = TRUE)
  })
  # level and times are only checked when they're used
  expect_no_error(
    qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
              times = "many")
  )
})

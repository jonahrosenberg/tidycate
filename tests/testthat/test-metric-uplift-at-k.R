test_that("uplift_at_k() matches the values worked out by hand", {
  # The top 30% of 8 customers is ceiling(2.4) = 3: emailed customers spent
  # 10 and 6 (mean 8), the one not emailed spent 2
  scored <- hand_scored()
  uplift <- uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
  expect_named(uplift, c(".metric", ".estimator", ".estimate"))
  expect_identical(uplift$.metric, "uplift_at_k")
  expect_equal(uplift$.estimate, 6)

  uplift_k <- function(k) uplift_at_k_vec(scored$spend, scored$.pred_cate, scored$emailed, k = k)
  expect_equal(uplift_k(0.25), 10 - 2)
  expect_equal(uplift_k(0.5), 8 - 3)
  expect_equal(uplift_k(1), 5 - 3.5)
})

test_that("units tied with the last one in are included", {
  scored <- hand_scored()
  scored$.pred_cate <- c(8, 7, 6, 6, 4, 3, 2, 1)
  # The top 3 ends at an estimate of 6, which the fourth customer shares
  uplift <- uplift_at_k_vec(scored$spend, scored$.pred_cate, scored$emailed)
  expect_equal(uplift, 8 - 3)
})

test_that("k is not thrown off by floating-point error", {
  # 0.7 * 10 is a hair above 7, but the top group has 7 units, not 8
  y <- c(10, 0, 8, 1, 6, 2, 4, 3, 20, 20)
  estimate <- 10:1
  treated <- rep(c(1, 0), 5)
  top <- 1:7
  expected <- mean(y[top][treated[top] == 1]) - mean(y[top][treated[top] == 0])
  expect_equal(uplift_at_k_vec(y, estimate, treated, k = 0.7), expected)
})

test_that("a top group without both treatment groups gives NA, with a warning", {
  scored <- hand_scored()
  expect_snapshot(
    uplift <- uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                          k = 0.1)
  )
  expect_identical(uplift$.estimate, NA_real_)
})

test_that("`k` is checked", {
  scored <- hand_scored()
  expect_snapshot(error = TRUE, {
    uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed, k = 0)
  })
  expect_snapshot(error = TRUE, {
    uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed, k = 30)
  })
  expect_snapshot(error = TRUE, {
    uplift_at_k_vec(scored$spend, scored$.pred_cate, scored$emailed, k = "top")
  })
})

test_that("uplift at k's standard error is that of a difference in two means", {
  # The top half of 8 customers: emailed spent 10 and 6 (variance 8), not
  # emailed 2 and 4 (variance 2), so the standard error is sqrt(8/2 + 2/2)
  scored <- hand_scored()
  uplift <- uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                        k = 0.5, std_error = TRUE)
  expect_named(uplift, c(".metric", ".estimator", ".estimate", ".std_error",
                         ".lower", ".upper"))
  expect_equal(uplift$.estimate, 5)
  expect_equal(uplift$.std_error, sqrt(5))
  expect_equal(uplift$.lower, 5 - stats::qnorm(0.975) * sqrt(5))
  expect_equal(uplift$.upper, 5 + stats::qnorm(0.975) * sqrt(5))

  uplift_90 <- uplift_at_k(scored, truth = spend, estimate = .pred_cate,
                           treatment = emailed, k = 0.5, std_error = TRUE, level = 0.9)
  expect_equal(uplift_90$.upper, 5 + stats::qnorm(0.95) * sqrt(5))
})

test_that("uplift at k's standard error matches the calibration table's", {
  # The top 10% of 400 units is the top bin of 10, when no estimates are tied
  toy <- sim_toy_data()
  toy$.pred_cate <- toy$tau + seq_len(400) / 1e6
  uplift <- uplift_at_k(toy, truth = spend, estimate = .pred_cate, treatment = emailed,
                        k = 0.1, std_error = TRUE)
  table <- cate_cal_table(toy, truth = spend, estimate = .pred_cate, treatment = emailed)
  expect_equal(uplift$.estimate, table$.observed[10])
  expect_equal(uplift$.std_error, table$.std_error[10])
})

test_that("uplift at k's standard error is NA with fewer than two units in a group", {
  # The top 30% (3 customers) has only one not emailed
  scored <- hand_scored()
  uplift <- uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                        std_error = TRUE)
  expect_equal(uplift$.estimate, 6)
  expect_identical(uplift$.std_error, NA_real_)
})

test_that("uplift_at_k()'s standard-error arguments are checked", {
  scored <- hand_scored()
  expect_snapshot(error = TRUE, {
    uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                std_error = "yes")
  })
  expect_snapshot(error = TRUE, {
    uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                std_error = TRUE, level = 1)
  })
  expect_snapshot(error = TRUE, {
    uplift_at_k_vec(scored$spend, scored$.pred_cate, scored$emailed, std_error = TRUE)
  })
})

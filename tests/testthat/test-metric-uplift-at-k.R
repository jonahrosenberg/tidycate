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

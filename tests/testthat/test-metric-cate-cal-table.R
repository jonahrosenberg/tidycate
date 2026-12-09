test_that("cate_cal_table() matches the table worked out by hand", {
  # Bin 1: estimates 4 to 1; emailed customers spent 3 and 1 (mean 2), the
  # others 5 and 3 (mean 4). Bin 2: estimates 8 to 5; 10 and 6 (mean 8)
  # against 2 and 4 (mean 3). Each standard error is
  # sqrt(var(emailed) / 2 + var(not emailed) / 2).
  table <- cate_cal_table(hand_scored(), truth = spend, estimate = .pred_cate,
                          treatment = emailed, bins = 2)
  expected <- tibble::tibble(
    .bin           = 1:2,
    .n_treated     = c(2L, 2L),
    .n_control     = c(2L, 2L),
    .mean_estimate = c(2.5, 6.5),
    .observed      = c(2 - 4, 8 - 3),
    .std_error     = c(sqrt(2 / 2 + 2 / 2), sqrt(8 / 2 + 2 / 2))
  )
  expect_equal(tibble::as_tibble(table), expected)
})

test_that("tied estimates stay in the same bin", {
  scored <- hand_scored()
  scored$.pred_cate <- c(8, 7, 5, 5, 5, 3, 2, 1)
  # Equal-size bins would split the three 5s across bins 1 and 2; they all
  # go to bin 1, the lowest any of them landed in
  table <- cate_cal_table(scored, truth = spend, estimate = .pred_cate,
                          treatment = emailed, bins = 2)
  expect_identical(table$.n_treated + table$.n_control, c(6L, 2L))

  # So row order doesn't matter
  shuffled <- scored[c(3, 1, 8, 2, 5, 7, 4, 6), ]
  expect_identical(
    cate_cal_table(shuffled, truth = spend, estimate = .pred_cate, treatment = emailed,
                   bins = 2),
    table
  )

  # Constant estimates give one bin: the overall difference in means
  scored$.pred_cate <- 1
  table <- cate_cal_table(scored, truth = spend, estimate = .pred_cate, treatment = emailed)
  expect_identical(table$.bin, 1L)
  expect_equal(table$.observed, mean(c(10, 6, 3, 1)) - mean(c(2, 4, 5, 3)))
})

test_that("a bin without both treatment groups has NA", {
  # With 8 bins, every bin has one customer
  table <- cate_cal_table(hand_scored(), truth = spend, estimate = .pred_cate,
                          treatment = emailed, bins = 8)
  expect_identical(nrow(table), 8L)
  expect_true(all(is.na(table$.observed)))
  expect_true(all(is.na(table$.std_error)))
  expect_equal(table$.mean_estimate, 1:8)
})

test_that("`bins` is checked", {
  scored <- hand_scored()
  expect_snapshot(error = TRUE, {
    cate_cal_table(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                   bins = 0)
  })
  expect_snapshot(error = TRUE, {
    cate_cal_table(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                   bins = 2.5)
  })
})

test_that("cate_cal_table() has its own class and keeps grouped data grouped", {
  table <- cate_cal_table(hand_scored(), truth = spend, estimate = .pred_cate,
                          treatment = emailed, bins = 2)
  expect_s3_class(table, c("cate_cal_df", "tbl_df"))

  scored <- dplyr::bind_rows(
    dplyr::mutate(hand_scored(), learner = "a"),
    dplyr::mutate(hand_scored(), learner = "b", .pred_cate = rev(.pred_cate))
  )
  grouped <- cate_cal_table(dplyr::group_by(scored, learner), truth = spend,
                            estimate = .pred_cate, treatment = emailed, bins = 2)
  expect_s3_class(grouped, c("cate_cal_df", "grouped_df"))
  expect_identical(dplyr::group_vars(grouped), "learner")
})

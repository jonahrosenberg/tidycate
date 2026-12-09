# Input checks and conversions shared by qini_coef(), uplift_at_k(),
# qini_curve(), and cate_cal_table()

# All four functions' results on the same data, as one list
all_results <- function(data, ...) {
  list(
    qini = qini_coef(data, truth = spend, estimate = .pred_cate, treatment = emailed, ...),
    uplift = uplift_at_k(data, truth = spend, estimate = .pred_cate, treatment = emailed,
                         k = 0.5, ...),
    curve = qini_curve(data, truth = spend, estimate = .pred_cate, treatment = emailed, ...),
    table = cate_cal_table(data, truth = spend, estimate = .pred_cate, treatment = emailed,
                           bins = 2, ...)
  )
}

# Treatment and outcome coding ---------------------------------------------

test_that("every treatment coding gives the same results", {
  scored <- hand_scored()
  expected <- all_results(scored)

  as_logical <- dplyr::mutate(scored, emailed = emailed == 1)
  expect_identical(all_results(as_logical), expected)

  labels <- ifelse(scored$emailed == 1, "yes", "no")
  as_factor <- dplyr::mutate(scored, emailed = factor(labels))
  expect_identical(all_results(as_factor, treated_level = "yes"), expected)

  reordered <- dplyr::mutate(scored, emailed = factor(labels, levels = c("yes", "no")))
  expect_identical(all_results(reordered, treated_level = "yes"), expected)

  as_character <- dplyr::mutate(scored, emailed = labels)
  expect_identical(all_results(as_character, treated_level = "yes"), expected)
})

test_that("a binary factor outcome gives the same results as 0/1", {
  scored <- hand_scored() |>
    dplyr::mutate(spend = as.numeric(spend >= 4))
  expected <- all_results(scored)

  event_first <- dplyr::mutate(
    scored,
    spend = factor(ifelse(spend == 1, "yes", "no"), levels = c("yes", "no"))
  )
  expect_identical(all_results(event_first), expected)

  event_second <- dplyr::mutate(
    scored,
    spend = factor(ifelse(spend == 1, "yes", "no"), levels = c("no", "yes"))
  )
  expect_identical(all_results(event_second, event_level = "second"), expected)
})

# Missing values ------------------------------------------------------------

test_that("`na_rm = TRUE` drops rows with a missing value", {
  scored <- dplyr::bind_rows(
    hand_scored(),
    tibble::tibble(.pred_cate = c(NA, 9, 9), emailed = c(1, NA, 0), spend = c(1, 1, NA))
  )
  expect_identical(all_results(scored), all_results(hand_scored()))
})

test_that("with `na_rm = FALSE`, missing values make the metrics NA", {
  scored <- hand_scored()
  scored$spend[1] <- NA

  qini <- qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    na_rm = FALSE)
  expect_identical(qini$.estimate, NA_real_)
  uplift <- uplift_at_k_vec(scored$spend, scored$.pred_cate, scored$emailed, na_rm = FALSE)
  expect_identical(uplift, NA_real_)
})

test_that("with `na_rm = FALSE`, missing values are an error for the curve and table", {
  scored <- hand_scored()
  scored$spend[1] <- NA
  scored$.pred_cate[2] <- NA

  expect_snapshot(error = TRUE, {
    qini_curve(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
               na_rm = FALSE)
  })
  expect_snapshot(error = TRUE, {
    cate_cal_table(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                   na_rm = FALSE)
  })
})

# Grouped data --------------------------------------------------------------

test_that("grouped data gives one result per group", {
  scored <- dplyr::bind_rows(
    dplyr::mutate(hand_scored(), learner = "a"),
    dplyr::mutate(hand_scored(), learner = "b", .pred_cate = rev(.pred_cate))
  )
  grouped <- all_results(dplyr::group_by(scored, learner))
  one_group <- function(name) {
    all_results(dplyr::filter(scored, learner == name)) |>
      purrr::map(\(result) dplyr::mutate(result, learner = name, .before = 1))
  }
  separately <- purrr::map2(one_group("a"), one_group("b"), dplyr::bind_rows)

  expect_equal(grouped$qini, separately$qini)
  expect_equal(grouped$uplift, separately$uplift)
  expect_equal(tibble::as_tibble(grouped$table), tibble::as_tibble(separately$table))
  expect_equal(tibble::as_tibble(grouped$curve), tibble::as_tibble(separately$curve))
})

test_that("a group without both treatment groups gets NA, with a warning", {
  scored <- dplyr::bind_rows(
    dplyr::mutate(hand_scored(), learner = "a"),
    dplyr::mutate(hand_scored(), learner = "b", emailed = 1)
  )
  grouped <- dplyr::group_by(scored, learner)

  expect_snapshot(
    qini <- qini_coef(grouped, truth = spend, estimate = .pred_cate, treatment = emailed)
  )
  expect_identical(qini$.estimate[2], NA_real_)
  expect_false(is.na(qini$.estimate[1]))
})

# Errors --------------------------------------------------------------------

test_that("the columns are checked", {
  scored <- hand_scored()
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spend, estimate = .pred_cate)
  })
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spent, estimate = .pred_cate, treatment = emailed)
  })
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = c(spend, emailed), estimate = .pred_cate, treatment = emailed)
  })
  expect_snapshot(error = TRUE, {
    words <- dplyr::mutate(scored, .pred_cate = as.character(.pred_cate))
    qini_coef(words, truth = spend, estimate = .pred_cate, treatment = emailed)
  })
})

# Each snapshot below changes its own copy of the data: assignments inside
# expect_snapshot() carry over to the next one

test_that("the outcome is checked", {
  scored <- hand_scored()
  expect_snapshot(error = TRUE, {
    logical_outcome <- dplyr::mutate(scored, spend = spend > 4)
    qini_coef(logical_outcome, truth = spend, estimate = .pred_cate, treatment = emailed)
  })
  expect_snapshot(error = TRUE, {
    four_levels <- dplyr::mutate(scored, spend = factor(rep(c("a", "b", "c", "d"), 2)))
    qini_coef(four_levels, truth = spend, estimate = .pred_cate, treatment = emailed)
  })
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
              event_level = "third")
  })
})

test_that("the treatment is checked as in fit()", {
  scored <- hand_scored()
  expect_snapshot(error = TRUE, {
    zero_two <- dplyr::mutate(scored, emailed = 2 * emailed)
    qini_coef(zero_two, truth = spend, estimate = .pred_cate, treatment = emailed)
  })
  expect_snapshot(error = TRUE, {
    yes_no <- dplyr::mutate(scored, emailed = ifelse(emailed == 1, "yes", "no"))
    qini_coef(yes_no, truth = spend, estimate = .pred_cate, treatment = emailed)
  })
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
              treated_level = 1)
  })
  expect_snapshot(error = TRUE, {
    all_emailed <- dplyr::mutate(scored, emailed = 1)
    qini_coef(all_emailed, truth = spend, estimate = .pred_cate, treatment = emailed)
  })
})

test_that("`case_weights` and `na_rm` are checked", {
  scored <- dplyr::mutate(hand_scored(), weight = 1)
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
              case_weights = weight)
  })
  expect_snapshot(error = TRUE, {
    qini_coef_vec(scored$spend, scored$.pred_cate, scored$emailed, case_weights = rep(1, 8))
  })
  expect_snapshot(error = TRUE, {
    qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
              na_rm = "yes")
  })
})

test_that("the vector versions check that the lengths match", {
  scored <- hand_scored()
  expect_snapshot(error = TRUE, {
    qini_coef_vec(scored$spend, scored$.pred_cate[-1], scored$emailed)
  })
})

# hand_scored() plus a predicted outcome of 4 for every customer. With a
# propensity of 0.5, each customer's loss, [(y - 4) - (w - 0.5) * estimate]^2,
# works out by hand to 4, 2.25, 1, 6.25, 9, 6.25, 16, 0.25.
hand_losses <- c(4, 2.25, 1, 6.25, 9, 6.25, 16, 0.25)

hand_scored_m <- function() {
  dplyr::mutate(hand_scored(), m_hat = 4)
}

test_that("r_loss() matches the losses worked out by hand", {
  scored <- hand_scored_m()
  loss <- r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                 outcome_pred = m_hat, propensity = 0.5)
  expect_named(loss, c(".metric", ".estimator", ".estimate"))
  expect_identical(loss$.metric, "r_loss")
  expect_equal(loss$.estimate, 45 / 8)
  expect_equal(mean(hand_losses), 45 / 8)

  expect_equal(
    r_loss_vec(scored$spend, scored$.pred_cate, scored$emailed, scored$m_hat,
               propensity = 0.5),
    45 / 8
  )
})

test_that("the propensity enters each loss", {
  scored <- hand_scored_m()
  w <- scored$emailed
  expected <- mean(((scored$spend - 4) - (w - 0.3) * scored$.pred_cate)^2)
  loss <- r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                 outcome_pred = m_hat, propensity = 0.3)
  expect_equal(loss$.estimate, expected)
})

test_that("the R-loss's standard error is that of a mean", {
  scored <- hand_scored_m()
  loss <- r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                 outcome_pred = m_hat, propensity = 0.5, std_error = TRUE)
  expect_named(loss, c(".metric", ".estimator", ".estimate", ".std_error",
                       ".lower", ".upper"))
  std_err <- stats::sd(hand_losses) / sqrt(8)
  expect_equal(loss$.std_error, std_err)
  expect_equal(loss$.lower, 45 / 8 - stats::qnorm(0.975) * std_err)
  expect_equal(loss$.upper, 45 / 8 + stats::qnorm(0.975) * std_err)

  loss_90 <- r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    outcome_pred = m_hat, propensity = 0.5, std_error = TRUE,
                    level = 0.9)
  expect_equal(loss_90$.upper, 45 / 8 + stats::qnorm(0.95) * std_err)
})

test_that("every treatment coding gives the same R-loss", {
  scored <- hand_scored_m()
  score <- function(data, ...) {
    r_loss(data, truth = spend, estimate = .pred_cate, treatment = emailed,
           outcome_pred = m_hat, propensity = 0.5, ...)$.estimate
  }
  expected <- score(scored)
  expect_equal(score(dplyr::mutate(scored, emailed = emailed == 1)), expected)
  expect_equal(
    score(dplyr::mutate(scored, emailed = factor(ifelse(emailed == 1, "yes", "no"))),
          treated_level = "yes"),
    expected
  )
  expect_equal(
    score(dplyr::mutate(scored, emailed = ifelse(emailed == 1, "yes", "no")),
          treated_level = "yes"),
    expected
  )
})

test_that("a binary outcome is scored as 1 for the event and 0 otherwise", {
  scored <- hand_scored_m()
  scored$bought <- c(1, 0, 1, 1, 0, 0, 1, 0)
  scored$bought_factor <- factor(ifelse(scored$bought == 1, "yes", "no"),
                                 levels = c("yes", "no"))
  scored$m_hat <- 0.5
  numeric <- r_loss(scored, truth = bought, estimate = .pred_cate, treatment = emailed,
                    outcome_pred = m_hat, propensity = 0.5)
  first <- r_loss(scored, truth = bought_factor, estimate = .pred_cate,
                  treatment = emailed, outcome_pred = m_hat, propensity = 0.5)
  expect_equal(first$.estimate, numeric$.estimate)

  # With "no" as the event, the outcome is 1 - bought
  scored$not_bought <- 1 - scored$bought
  expect_equal(
    r_loss(scored, truth = bought_factor, estimate = .pred_cate, treatment = emailed,
           outcome_pred = m_hat, propensity = 0.5, event_level = "second")$.estimate,
    r_loss(scored, truth = not_bought, estimate = .pred_cate, treatment = emailed,
           outcome_pred = m_hat, propensity = 0.5)$.estimate
  )
})

test_that("missing values are dropped, or make the R-loss NA", {
  scored <- hand_scored_m()
  scored$m_hat[8] <- NA
  dropped <- r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    outcome_pred = m_hat, propensity = 0.5)
  expect_equal(dropped$.estimate, mean(hand_losses[1:7]))

  kept <- r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                 outcome_pred = m_hat, propensity = 0.5, na_rm = FALSE, std_error = TRUE)
  expect_identical(kept$.estimate, NA_real_)
  expect_identical(kept$.std_error, NA_real_)
})

test_that("a group without both treatment groups gets NA, with a warning", {
  scored <- dplyr::bind_rows(
    dplyr::mutate(hand_scored_m(), learner = "a"),
    dplyr::mutate(hand_scored_m(), learner = "b", emailed = 1)
  )
  expect_snapshot(
    loss <- r_loss(dplyr::group_by(scored, learner), truth = spend,
                   estimate = .pred_cate, treatment = emailed, outcome_pred = m_hat,
                   propensity = 0.5, std_error = TRUE)
  )
  expect_equal(loss$.estimate, c(45 / 8, NA))
  expect_identical(loss$.std_error[2], NA_real_)
})

test_that("r_loss() works in a metric set with the uplift metrics", {
  toy <- sim_toy_data()
  scored <- dplyr::bind_rows(
    dplyr::mutate(toy, learner = "a", .pred_cate = tau),
    dplyr::mutate(toy, learner = "b", .pred_cate = -tau)
  ) |>
    dplyr::mutate(m_hat = mean(spend)) |>
    dplyr::group_by(learner)
  metrics <- yardstick::metric_set(qini_coef, uplift_at_k, r_loss, yardstick::rmse)

  set.seed(4)
  scores <- metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    outcome_pred = m_hat, propensity = 0.5, std_error = TRUE, times = 20)
  expect_identical(scores$.metric,
                   rep(c("qini_coef", "uplift_at_k", "r_loss", "rmse"), each = 2))
  expect_false(anyNA(scores$.std_error[1:6]))

  loss <- r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                 outcome_pred = m_hat, propensity = 0.5, std_error = TRUE)
  expect_equal(scores$.estimate[5:6], loss$.estimate)
  expect_equal(scores$.std_error[5:6], loss$.std_error)
})

test_that("on a large sample, the R-loss ranks estimates by their accuracy", {
  # With the true mean outcome as m_hat, the expected gap between two sets of
  # estimates is e(1 - e) times the difference in their mean squared errors:
  # 0.25 * 4 = 1 for estimates off by noise with standard deviation 2
  toy <- sim_toy_data(n = 50000, seed = 2)
  toy$m <- 20 + 0.1 * toy$history - toy$recency + 5 * toy$newbie + 0.5 * toy$tau
  set.seed(3)
  noisy <- toy$tau + stats::rnorm(nrow(toy), sd = 2)
  exact <- r_loss_vec(toy$spend, toy$tau, toy$emailed, toy$m, propensity = 0.5)
  off <- r_loss_vec(toy$spend, noisy, toy$emailed, toy$m, propensity = 0.5)

  # Exactly, the gap is 0.25 * error^2 plus a term from the outcome's noise
  # that averages to 0 (its standard error here is about 0.045)
  error <- noisy - toy$tau
  noise <- toy$spend - toy$m - (toy$emailed - 0.5) * toy$tau
  expect_equal(off - exact,
               mean(0.25 * error^2 - 2 * (toy$emailed - 0.5) * error * noise))
  expect_equal(off - exact, 1, tolerance = 0.25)

  # With the true effects and the true mean outcome, what's left is the noise
  # variance, 25
  expect_equal(exact, 25, tolerance = 0.05)
})

test_that("r_loss()'s arguments are checked", {
  scored <- hand_scored_m()
  expect_snapshot(error = TRUE, {
    r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
           outcome_pred = m_hat)
  })
  expect_snapshot(error = TRUE, {
    r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
           outcome_pred = m_hat, propensity = 1)
  })
  expect_snapshot(error = TRUE, {
    r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
           outcome_pred = m_hat, propensity = c(0.4, 0.6))
  })
  expect_snapshot(error = TRUE, {
    r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
           propensity = 0.5)
  })
  expect_snapshot(error = TRUE, {
    r_loss(dplyr::mutate(scored, m_hat = "four"), truth = spend, estimate = .pred_cate,
           treatment = emailed, outcome_pred = m_hat, propensity = 0.5)
  })
  expect_snapshot(error = TRUE, {
    r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
           outcome_pred = m_hat, propensity = 0.5, std_error = TRUE, level = 95)
  })
})

test_that("r_loss_vec()'s arguments are checked", {
  scored <- hand_scored_m()
  expect_snapshot(error = TRUE, {
    r_loss_vec(scored$spend, scored$.pred_cate, scored$emailed, scored$m_hat)
  })
  expect_snapshot(error = TRUE, {
    r_loss_vec(scored$spend, scored$.pred_cate, scored$emailed, 1:3, propensity = 0.5)
  })
  expect_snapshot(error = TRUE, {
    r_loss_vec(scored$spend, scored$.pred_cate, scored$emailed, scored$m_hat,
               propensity = 0.5, std_error = TRUE)
  })
})

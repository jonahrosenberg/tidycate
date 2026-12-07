# scored_models() (400 toy customers ranked by their true effect, "true", and
# by the true effect plus noise, "noisy") with a predicted outcome for the
# R-loss: the mean outcome without the treatment, plus noise
compared_models <- function() {
  scored <- scored_models()
  set.seed(5)
  m_hat <- 20 + 0.1 * scored$history[1:400] - scored$recency[1:400] +
    5 * scored$newbie[1:400] + stats::rnorm(400, sd = 2)
  scored$m_hat <- rep(m_hat, 2)
  scored
}

all_metrics <- c("qini_coef", "uplift_at_k", "r_loss")

test_that("compare_metrics() returns one row per metric and model", {
  set.seed(1)
  comparison <- compare_metrics(compared_models(), truth = spend, estimate = .pred_cate,
                                treatment = emailed, metrics = all_metrics,
                                baseline = "true", outcome_pred = m_hat,
                                propensity = 0.5, times = 20)
  expect_named(comparison, c("model", ".metric", ".baseline", ".estimate",
                             ".std_error", ".lower", ".upper"))
  expect_identical(comparison$model, rep("noisy", 3))
  expect_identical(comparison$.metric, all_metrics)
  expect_identical(comparison$.baseline, rep("true", 3))
  expect_equal(comparison$.upper - comparison$.estimate,
               stats::qnorm(0.975) * comparison$.std_error)
  expect_equal(comparison$.estimate - comparison$.lower,
               stats::qnorm(0.975) * comparison$.std_error)
})

test_that("the differences are each model's score minus the baseline's", {
  scored <- compared_models()
  set.seed(1)
  comparison <- compare_metrics(scored, truth = spend, estimate = .pred_cate,
                                treatment = emailed, metrics = all_metrics,
                                baseline = "true", outcome_pred = m_hat,
                                propensity = 0.5, times = 20)
  scores <- function(metric, model, ...) {
    data <- dplyr::filter(dplyr::ungroup(scored), model == !!model)
    metric(data$spend, data$.pred_cate, data$emailed, ...)
  }
  expect_equal(comparison$.estimate[1],
               scores(qini_coef_vec, "noisy") - scores(qini_coef_vec, "true"))
  expect_equal(comparison$.estimate[2],
               scores(uplift_at_k_vec, "noisy") - scores(uplift_at_k_vec, "true"))
  expect_equal(
    comparison$.estimate[3],
    scores(r_loss_vec, "noisy", outcome_pred = scored$m_hat[1:400], propensity = 0.5) -
      scores(r_loss_vec, "true", outcome_pred = scored$m_hat[1:400], propensity = 0.5)
  )
})

test_that("the Qini and uplift standard errors come from shared half-samples", {
  scored <- compared_models()
  set.seed(10)
  comparison <- compare_metrics(scored, truth = spend, estimate = .pred_cate,
                                treatment = emailed, metrics = c("qini_coef", "uplift_at_k"),
                                baseline = "true", times = 30)

  # By hand: each half of the customers scores both models
  true <- dplyr::filter(dplyr::ungroup(scored), model == "true")
  noisy <- dplyr::filter(dplyr::ungroup(scored), model == "noisy")
  set.seed(10)
  halves <- t(vapply(1:30, function(i) {
    rows <- sample.int(400, 200)
    difference <- function(metric) {
      metric(noisy$spend[rows], noisy$.pred_cate[rows], noisy$emailed[rows]) -
        metric(true$spend[rows], true$.pred_cate[rows], true$emailed[rows])
    }
    c(difference(qini_coef_vec), difference(uplift_at_k_vec))
  }, numeric(2)))
  expect_equal(comparison$.std_error, c(stats::sd(halves[, 1]), stats::sd(halves[, 2])))
})

test_that("the R-loss's standard error is that of a mean of paired differences", {
  scored <- compared_models()
  comparison <- compare_metrics(scored, truth = spend, estimate = .pred_cate,
                                treatment = emailed, metrics = "r_loss",
                                baseline = "true", outcome_pred = m_hat,
                                propensity = 0.5)
  true <- dplyr::filter(dplyr::ungroup(scored), model == "true")
  noisy <- dplyr::filter(dplyr::ungroup(scored), model == "noisy")
  loss <- function(data) {
    ((data$spend - data$m_hat) - (data$emailed - 0.5) * data$.pred_cate)^2
  }
  by_customer <- loss(noisy) - loss(true)
  expect_equal(comparison$.estimate, mean(by_customer))
  expect_equal(comparison$.std_error, stats::sd(by_customer) / sqrt(400))
})

test_that("the comparison doesn't need a seed for the R-loss alone", {
  scored <- compared_models()
  compare <- function() {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "r_loss", baseline = "true", outcome_pred = m_hat,
                    propensity = 0.5)
  }
  expect_identical(compare(), compare())
})

test_that("the same seed gives the same comparison", {
  scored <- compared_models()
  compare <- function() {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = all_metrics, baseline = "true", outcome_pred = m_hat,
                    propensity = 0.5, times = 20)
  }
  set.seed(1)
  first <- compare()
  set.seed(1)
  expect_identical(compare(), first)
})

test_that("a model the same as the baseline differs by exactly 0", {
  scored <- compared_models() |>
    dplyr::ungroup() |>
    dplyr::filter(model == "true")
  scored <- dplyr::bind_rows(scored, dplyr::mutate(scored, model = "copy")) |>
    dplyr::group_by(model)
  set.seed(1)
  comparison <- compare_metrics(scored, truth = spend, estimate = .pred_cate,
                                treatment = emailed, metrics = all_metrics,
                                baseline = "true", outcome_pred = m_hat,
                                propensity = 0.5, times = 20)
  expect_equal(comparison$.estimate, c(0, 0, 0))
  expect_equal(comparison$.std_error, c(0, 0, 0))
})

test_that("several models are compared with one baseline, in group order", {
  scored <- compared_models() |>
    dplyr::ungroup()
  flat <- dplyr::filter(scored, model == "true") |>
    dplyr::mutate(model = "flat", .pred_cate = 5)
  scored <- dplyr::bind_rows(scored, flat) |>
    dplyr::mutate(model = factor(model, levels = c("true", "noisy", "flat"))) |>
    dplyr::group_by(model)
  set.seed(1)
  comparison <- compare_metrics(scored, truth = spend, estimate = .pred_cate,
                                treatment = emailed, metrics = c("r_loss", "qini_coef"),
                                baseline = "noisy", outcome_pred = m_hat,
                                propensity = 0.5, times = 20)
  expect_identical(comparison$.metric, rep(c("r_loss", "qini_coef"), each = 2))
  # The model column keeps its type
  expect_identical(comparison$model,
                   factor(rep(c("true", "flat"), 2), levels = c("true", "noisy", "flat")))
  # Constant estimates have a Qini coefficient of 0
  noisy <- dplyr::filter(dplyr::ungroup(scored), model == "noisy")
  expect_equal(comparison$.estimate[4],
               -qini_coef_vec(noisy$spend, noisy$.pred_cate, noisy$emailed))
})

test_that("every treatment coding gives the same comparison", {
  scored <- compared_models()
  compare <- function(data, ...) {
    set.seed(1)
    compare_metrics(data, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = all_metrics, baseline = "true", outcome_pred = m_hat,
                    propensity = 0.5, times = 20, ...)
  }
  expected <- compare(scored)
  expect_identical(compare(dplyr::mutate(scored, emailed = emailed == 1)), expected)
  expect_identical(
    compare(dplyr::mutate(scored, emailed = ifelse(emailed == 1, "yes", "no")),
            treated_level = "yes"),
    expected
  )
})

test_that("a customer missing a value for any model is dropped for every model", {
  scored <- compared_models()
  scored$.pred_cate[400 + 7] <- NA  # the noisy model's 7th customer
  compare <- function(data, ...) {
    set.seed(1)
    compare_metrics(data, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = all_metrics, baseline = "true", outcome_pred = m_hat,
                    propensity = 0.5, times = 20, ...)
  }
  without <- compared_models() |>
    dplyr::filter(dplyr::row_number() != 7)
  expect_equal(compare(scored), compare(without))

  kept <- compare(scored, na_rm = FALSE)
  expect_true(all(is.na(kept$.estimate)))
  expect_true(all(is.na(kept$.std_error)))
})

test_that("a binary outcome is compared as 1 for the event and 0 otherwise", {
  scored <- compared_models()
  scored$bought <- as.numeric(scored$spend > stats::median(scored$spend))
  scored$bought_factor <- factor(ifelse(scored$bought == 1, "yes", "no"),
                                 levels = c("yes", "no"))
  scored$m_hat <- 0.5
  compare <- function(truth) {
    set.seed(1)
    compare_metrics(scored, truth = {{ truth }}, estimate = .pred_cate,
                    treatment = emailed, metrics = all_metrics, baseline = "true",
                    outcome_pred = m_hat, propensity = 0.5, times = 20)
  }
  expect_identical(compare(bought_factor), compare(bought))
})

test_that("models must be scored on the same customers, in the same order", {
  scored <- compared_models()
  compare <- function(data, metrics = all_metrics) {
    compare_metrics(data, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = metrics, baseline = "true", outcome_pred = m_hat,
                    propensity = 0.5, times = 20)
  }
  # One model with a customer fewer
  expect_snapshot(error = TRUE, {
    compare(dplyr::filter(scored, !(model == "noisy" & dplyr::row_number() == 1)))
  })
  # One model's customers in a different order
  reordered <- dplyr::bind_rows(
    dplyr::filter(dplyr::ungroup(scored), model == "true"),
    dplyr::filter(dplyr::ungroup(scored), model == "noisy") |>
      dplyr::arrange(spend)
  ) |>
    dplyr::group_by(model)
  expect_snapshot(error = TRUE, compare(reordered))
  # Different predicted outcomes (checked only for the R-loss)
  different_m <- dplyr::mutate(scored, m_hat = ifelse(model == "noisy", m_hat + 1, m_hat))
  expect_snapshot(error = TRUE, compare(different_m))
  expect_no_error(compare(different_m, metrics = "qini_coef"))
})

test_that("the models are checked", {
  scored <- compared_models()
  compare <- function(data, baseline = "true") {
    compare_metrics(data, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "qini_coef", baseline = baseline, times = 20)
  }
  expect_snapshot(error = TRUE, compare(dplyr::ungroup(scored)))
  expect_snapshot(error = TRUE, compare(dplyr::group_by(scored, model, newbie)))
  expect_snapshot(error = TRUE, compare(dplyr::filter(scored, model == "true")))
  expect_snapshot(error = TRUE, compare(scored, baseline = "best"))
  expect_snapshot(error = TRUE, compare(scored, baseline = c("true", "noisy")))
})

test_that("compare_metrics()'s arguments are checked", {
  scored <- compared_models()
  expect_snapshot(error = TRUE, {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    baseline = "true")
  })
  expect_snapshot(error = TRUE, {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "rmse", baseline = "true")
  })
  expect_snapshot(error = TRUE, {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "qini_coef")
  })
  expect_snapshot(error = TRUE, {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "r_loss", baseline = "true", propensity = 0.5)
  })
  expect_snapshot(error = TRUE, {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "r_loss", baseline = "true", outcome_pred = m_hat)
  })
  expect_snapshot(error = TRUE, {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "uplift_at_k", baseline = "true", k = 0)
  })
  expect_snapshot(error = TRUE, {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "qini_coef", baseline = "true", times = 1)
  })
  expect_snapshot(error = TRUE, {
    compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
                    metrics = "qini_coef", baseline = "true", level = 0)
  })
})

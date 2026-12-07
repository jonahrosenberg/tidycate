#' Compare models' scores with paired standard errors
#'
#' `compare_metrics()` answers "is this model really better than that one?" on
#' the same test set. It compares every model with a `baseline` model on the
#' Qini coefficient ([qini_coef()]), uplift at k ([uplift_at_k()]), or the
#' R-loss ([r_loss()]), and returns each difference with a paired standard
#' error and confidence interval.
#'
#' @inheritParams qini_coef
#' @param data The models' scored test sets, stacked and grouped by one column
#'   that names the models: for example, each model's [augment()] output
#'   combined with `dplyr::bind_rows(.id = "model")`, then
#'   `dplyr::group_by(model)`. Every model must be scored on the same units, in
#'   the same order.
#' @param truth The observed outcome column, unquoted: numeric, or a factor
#'   with two levels for a binary outcome.
#' @param estimate The estimated effect column, unquoted, such as `.pred_cate`.
#' @param treatment The treatment column, unquoted (e.g., `treatment =
#'   emailed`), coded as in [fit()][fit.s_learner()]: numeric 0/1, logical, or a
#'   factor or character column with exactly two values.
#' @param metrics The metrics to compare, one or more of `"qini_coef"`,
#'   `"uplift_at_k"`, and `"r_loss"`.
#' @param baseline The name of the model the others are compared with, one of
#'   the values of the grouping column.
#' @param outcome_pred For the R-loss, the column of each unit's predicted
#'   outcome from a model that leaves out the treatment, unquoted, the same for
#'   every model. See [r_loss()].
#' @param propensity For the R-loss, the chance each unit had of being treated
#'   in the experiment, a single number between 0 and 1, such as `0.5`.
#' @param k For uplift at k, the share of units at the top of the ranking, a
#'   number above 0 and at most 1 (default `0.3`, the top 30%).
#' @param na_rm If `TRUE` (default), a unit with a missing value for any model
#'   is dropped for every model, so the comparison stays paired. If `FALSE`,
#'   missing values make the results `NA`.
#' @param level The confidence intervals' level, a number between 0 and 1
#'   (default `0.95`).
#' @param times The number of bootstrap half-samples for the Qini coefficient's
#'   and uplift at k's standard errors, a whole number, at least 2 (default
#'   `200`).
#'
#' @details
#' Each model's own standard error (from `std_error = TRUE` in the metrics)
#' can't answer whether one model beats another. Models scored on the same test
#' set share its noise: a lucky test set flatters every model, so their scores
#' move together, and the difference between two scores is usually much less
#' uncertain than either standard error suggests. A paired standard error
#' measures the noise of the difference itself.
#'
#' * **Qini coefficient and uplift at k:** the half-sample bootstrap, as in
#'   [qini_coef()]. `times` times, half of the units are drawn without
#'   replacement, every model is scored on them, and each model's score minus
#'   the baseline's is recorded. The standard error is the standard deviation
#'   of those differences. The bootstrap draws R's random numbers, so call
#'   [set.seed()] right before `compare_metrics()` to get the same standard
#'   errors every time. A half-sample whose top group lacks treated or control
#'   units has no uplift at k, so it is skipped.
#' * **R-loss:** a formula. A difference in R-loss is the mean of each unit's
#'   difference in loss, so its standard error is the standard deviation of
#'   those differences divided by the square root of their number.
#'
#' Each interval is the difference plus or minus z standard errors, where z is
#' the normal quantile for `level` (1.96 for 95%). An interval that excludes 0
#' means the test set can tell the two models apart.
#'
#' A positive Qini or uplift difference means the model beat the baseline. For
#' the R-loss, lower is better, so a negative difference does. The R-loss can
#' tell models apart when the Qini coefficient can't, since it checks the size
#' of the estimates as well as their order; see [r_loss()] for what it needs.
#'
#' When two models rank units almost the same way, such as two linear models
#' whose estimates differ only slightly, their Qini and uplift differences
#' are tiny, and the half-sample standard errors tend to be larger than they
#' should be, so the intervals are wider than needed. The R-loss's standard
#' errors aren't affected.
#'
#' Every model must be scored on the same units, in the same order: each model
#' must have the same number of rows as the baseline, and the same outcome and
#' treatment values (and, for the R-loss, the same `outcome_pred`), row by row.
#' Stacked [augment()] output on one test set passes, since `augment()` keeps
#' the test set's order. Like the metrics, the comparison assumes a completely
#' randomized experiment in which every unit had the same chance of being
#' treated, and units the models weren't fit on.
#'
#' The intervals cover the sampling noise of the units scored, not the noise
#' of fitting the models: models refit on new training data would score
#' somewhat differently.
#'
#' @return A tibble with one row per metric and model other than the baseline,
#'   ordered by metric, then by model. Its columns:
#'   * The grouping column, naming the model.
#'   * `.metric`: the metric.
#'   * `.baseline`: the baseline model.
#'   * `.estimate`: the model's score minus the baseline's.
#'   * `.std_error`: the paired standard error of that difference.
#'   * `.lower`, `.upper`: the confidence interval.
#'
#' @references
#' Nie, X., & Wager, S. (2021). Quasi-oracle estimation of heterogeneous
#' treatment effects. *Biometrika*, 108(2), 299-319.
#' \doi{10.1093/biomet/asaa076}
#'
#' Yadlowsky, S., Fleming, S., Shah, N., Brunskill, E., & Wager, S. (2025).
#' Evaluating treatment prioritization rules via rank-weighted average
#' treatment effects. *Journal of the American Statistical Association*,
#' 120(549), 38-51. \doi{10.1080/01621459.2024.2393466}
#'
#' @seealso [qini_coef()], [uplift_at_k()], and [r_loss()] for one model's
#'   scores.
#' @examples
#' # A randomized email campaign: the email raises spending more for customers
#' # who bought recently
#' set.seed(1)
#' n <- 2000
#' recency <- sample(1:12, n, replace = TRUE)
#' emailed <- rbinom(n, size = 1, prob = 0.5)
#' spend <- 20 - recency + emailed * (10 - 0.75 * recency) + rnorm(n, sd = 5)
#' emails <- data.frame(recency, emailed, spend)
#' train <- emails[1:1000, ]
#' test <- emails[1001:2000, ]
#'
#' # Two learners: a T-learner, whose effects vary with recency, and an
#' # S-learner whose linear model gives every customer the same effect
#' varying <- t_learner(workflows::workflow(spend ~ recency, parsnip::linear_reg())) |>
#'   fit(data = train, treatment = emailed)
#' constant <- s_learner(workflows::workflow(spend ~ recency + emailed,
#'                                           parsnip::linear_reg())) |>
#'   fit(data = train, treatment = emailed)
#'
#' # For the R-loss: each customer's predicted spending from a model without
#' # the treatment, fit on the training data (added to the test set as m_hat)
#' outcome_fit <- fit(workflows::workflow(spend ~ recency, parsnip::linear_reg()),
#'                    data = train)
#' test$m_hat <- predict(outcome_fit, new_data = test)$.pred
#'
#' # Both learners' estimates on the same test set, stacked and grouped
#' scored <- dplyr::bind_rows(
#'   varying  = augment(varying, new_data = test),
#'   constant = augment(constant, new_data = test),
#'   .id = "model"
#' ) |>
#'   dplyr::group_by(model)
#'
#' set.seed(2)
#' compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
#'                 metrics = c("qini_coef", "uplift_at_k", "r_loss"),
#'                 baseline = "constant", outcome_pred = m_hat, propensity = 0.5)
#' @export
compare_metrics <- function(data, truth, estimate, treatment, metrics, baseline,
                            outcome_pred = NULL, propensity = NULL, k = 0.3,
                            treated_level = NULL, event_level = "first", na_rm = TRUE,
                            level = 0.95, times = 200) {
  # The arguments
  if (missing(metrics)) {
    cli::cli_abort("{.arg metrics} is required: one or more of {.val {compare_metric_names}}.")
  }
  metrics <- unique(arg_match(metrics, compare_metric_names, multiple = TRUE))
  if (missing(baseline)) {
    cli::cli_abort("{.arg baseline} is required: the name of the model to compare the others with.")
  }
  if ("uplift_at_k" %in% metrics) {
    check_k(k)
  }
  check_std_error_args(TRUE, level, times)

  # The models: one group each
  models <- comparison_models(data, baseline)
  base <- which(models$names == baseline)

  # The columns, found and checked once, on all the data
  prepared <- prepare_columns(data, {{ truth }}, {{ estimate }}, {{ treatment }},
                              treated_level, event_level, na_rm,
                              case_weights_given = FALSE)
  names <- prepared$names
  same_columns <- names[c("truth", "treatment")]
  use_r_loss <- "r_loss" %in% metrics
  if (use_r_loss) {
    if (quo_is_null(enquo(outcome_pred))) {
      cli::cli_abort("{.arg outcome_pred} is required for the R-loss.")
    }
    if (is.null(propensity)) {
      cli::cli_abort("{.arg propensity} is required for the R-loss.")
    }
    check_known_propensity(propensity)
    outcome_name <- select_one(data, {{ outcome_pred }}, "outcome_pred")
    check_outcome_pred(data[[outcome_name]], outcome_name)
    same_columns <- c(same_columns, outcome_pred = outcome_name)
  }
  rows <- dplyr::group_rows(data)
  check_same_units(data, rows, models$names, baseline, same_columns)

  # One row per unit and one column of estimates per model
  estimates <- do.call(cbind, lapply(rows, function(model_rows) {
    data[[names[["estimate"]]]][model_rows]
  }))
  colnames(estimates) <- models$names
  base_rows <- rows[[base]]
  inputs <- paired_inputs(
    truth        = data[[names[["truth"]]]][base_rows],
    estimates    = estimates,
    treatment    = data[[names[["treatment"]]]][base_rows],
    outcome_pred = if (use_r_loss) data[[outcome_name]][base_rows],
    checked      = prepared$checked,
    na_rm        = na_rm
  )

  others <- setdiff(models$names, baseline)
  differences <- comparison_differences(inputs, metrics, baseline, others, propensity,
                                        k, times)

  # One row per metric and model, metric first, as metric_set() orders them
  z <- stats::qnorm((1 + level) / 2)
  results <- lapply(metrics, function(metric) {
    estimate <- unname(differences[[metric]]$estimate)
    std_error <- unname(differences[[metric]]$std_error)
    tibble::tibble(
      !!models$column := models$keys[match(others, models$names)],
      .metric    = metric,
      .baseline  = baseline,
      .estimate  = estimate,
      .std_error = std_error,
      .lower     = estimate - z * std_error,
      .upper     = estimate + z * std_error
    )
  })
  dplyr::bind_rows(results)
}

compare_metric_names <- c("qini_coef", "uplift_at_k", "r_loss")

# Checking the inputs --------------------------------------------------------

# The grouping column, its values (`keys`, in their own type), and their names
# as text. There must be one grouping column, at least two models, and a
# baseline among them.
comparison_models <- function(data, baseline, call = caller_env()) {
  column <- dplyr::group_vars(data)
  if (length(column) != 1) {
    cli::cli_abort(
      c(
        "{.arg data} must be grouped by one column that names the models.",
        "i" = "Stack each model's {.fn augment} output with {.code dplyr::bind_rows(.id = \"model\")}, then {.code dplyr::group_by(model)}."
      ),
      call = call
    )
  }
  keys <- dplyr::group_keys(data)[[column]]
  names <- as.character(keys)
  if (length(names) < 2) {
    cli::cli_abort(
      "Comparing needs at least two models, but {.field {column}} has {length(names)}.",
      call = call
    )
  }
  if (!is_string(baseline) || !baseline %in% names) {
    cli::cli_abort(
      "{.arg baseline} must be one of the models in {.field {column}}: {.val {names}}.",
      call = call
    )
  }
  list(column = column, keys = keys, names = names)
}

# Every model must be scored on the same units, in the same order: the same
# number of rows, and the same values in `columns` (outcome, treatment, and
# for the R-loss the predicted outcome) as the baseline's, row by row
check_same_units <- function(data, rows, models, baseline, columns, call = caller_env()) {
  sizes <- lengths(rows)
  base <- which(models == baseline)
  different_size <- which(sizes != sizes[base])
  if (length(different_size) > 0) {
    first <- different_size[1]
    cli::cli_abort(
      c(
        "Every model must be scored on the same units.",
        "x" = "Model {.val {models[first]}} has {sizes[first]} row{?s}, but the baseline, {.val {baseline}}, has {sizes[base]}."
      ),
      call = call
    )
  }

  for (role in names(columns)) {
    name <- columns[[role]]
    base_values <- data[[name]][rows[[base]]]
    for (i in seq_along(models)) {
      if (identical(data[[name]][rows[[i]]], base_values)) {
        next
      }
      tip <- if (role == "outcome_pred") {
        "Give every model the same {.arg outcome_pred} column: the R-loss compares models fairly only when they share it."
      } else {
        "Keep each model's rows in the test set's order, as {.fn augment} returns them."
      }
      cli::cli_abort(
        c(
          "Every model must be scored on the same units, in the same order.",
          "x" = "Column {.field {name}} differs between model {.val {models[i]}} and the baseline, {.val {baseline}}.",
          "i" = tip
        ),
        call = call
      )
    }
  }
}

# The calculations -----------------------------------------------------------

# The paired numbers: the outcome as numbers, the treatment as TRUE/FALSE,
# the estimates as a matrix (a column per model), and for the R-loss the
# predicted outcome. A unit missing a value for any model is dropped for every
# model (na_rm = TRUE); with na_rm = FALSE, missing values give NULL, so the
# results are NA.
paired_inputs <- function(truth, estimates, treatment, outcome_pred, checked, na_rm) {
  missing <- is.na(truth) | is.na(treatment) | rowSums(is.na(estimates)) > 0
  if (!is.null(outcome_pred)) {
    missing <- missing | is.na(outcome_pred)
  }
  if (any(missing)) {
    if (!na_rm) {
      return(NULL)
    }
    truth        <- truth[!missing]
    estimates    <- estimates[!missing, , drop = FALSE]
    treatment    <- treatment[!missing]
    outcome_pred <- outcome_pred[!missing]
  }
  inputs <- convert_inputs(truth, estimates[, 1], treatment, checked, na_rm)
  inputs$estimate <- estimates
  inputs$outcome_pred <- outcome_pred
  inputs
}

# For each metric, every other model's difference from the baseline and its
# standard error (named vectors, NA when there is nothing to compare)
comparison_differences <- function(inputs, metrics, baseline, others, propensity, k, times) {
  empty <- stats::setNames(rep(NA_real_, length(others)), others)
  differences <- stats::setNames(
    lapply(metrics, function(metric) list(estimate = empty, std_error = empty)),
    metrics
  )
  if (is.null(inputs) || !has_both_groups(inputs, "Comparing models")) {
    return(differences)
  }

  bootstrap_metrics <- intersect(metrics, c("qini_coef", "uplift_at_k"))
  if (length(bootstrap_metrics) > 0) {
    replicates <- half_sample_differences(inputs, bootstrap_metrics, baseline, k, times)
  }
  for (metric in metrics) {
    if (metric == "r_loss") {
      losses <- r_losses(inputs$y, inputs$treated, inputs$outcome_pred, inputs$estimate,
                         propensity)
      by_unit <- losses[, others, drop = FALSE] - losses[, baseline]
      differences$r_loss$estimate <- colMeans(by_unit)
      differences$r_loss$std_error <- apply(by_unit, 2, stats::sd) / sqrt(nrow(by_unit))
      next
    }
    # The scores on all the units, with the metrics' own warnings (e.g., a
    # top group without treated units)
    scores <- vapply(colnames(inputs$estimate), function(model) {
      model_inputs <- list(y = inputs$y, treated = inputs$treated,
                           estimate = inputs$estimate[, model])
      if (metric == "qini_coef") {
        qini_coef_value(model_inputs)
      } else {
        uplift_at_k_value(model_inputs, k)
      }
    }, numeric(1))
    estimate <- scores[others] - scores[[baseline]]
    std_error <- apply(replicates[[metric]][, others, drop = FALSE], 2, stats::sd,
                       na.rm = TRUE)
    std_error[is.na(estimate)] <- NA_real_
    differences[[metric]] <- list(estimate = estimate, std_error = std_error)
  }
  differences
}

# The half-sample bootstrap, paired: `times` times, draw half of the units
# without replacement and score every model on them. Returns, for each metric,
# a matrix of each model's score minus the baseline's (a row per half-sample,
# a column per model). A half-sample without treated or control units (possible
# only with a handful of units) is skipped, as is uplift at k when the top
# group lacks one of them.
half_sample_differences <- function(inputs, metrics, baseline, k, times) {
  n <- length(inputs$y)
  models <- colnames(inputs$estimate)
  scores <- lapply(metrics, function(metric) {
    matrix(NA_real_, nrow = times, ncol = length(models),
           dimnames = list(NULL, models))
  })
  names(scores) <- metrics
  for (i in seq_len(times)) {
    rows <- sample.int(n, floor(n / 2))
    y <- inputs$y[rows]
    treated <- inputs$treated[rows]
    if (!any(treated) || all(treated)) {
      next
    }
    for (model in models) {
      half <- list(y = y, treated = treated, estimate = inputs$estimate[rows, model])
      if ("qini_coef" %in% metrics) {
        scores$qini_coef[i, model] <- qini_area(half)
      }
      if ("uplift_at_k" %in% metrics) {
        scores$uplift_at_k[i, model] <- top_difference(half, k)
      }
    }
  }
  lapply(scores, function(values) values - values[, baseline])
}

# Uplift at k without the warning: NA when the top group lacks treated or
# control units
top_difference <- function(inputs, k) {
  top <- top_group(inputs$estimate, k)
  treated_top <- top & inputs$treated
  control_top <- top & !inputs$treated
  if (!any(treated_top) || !any(control_top)) {
    return(NA_real_)
  }
  mean(inputs$y[treated_top]) - mean(inputs$y[control_top])
}

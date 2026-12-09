# A small version of the thesis toy data: a randomized email campaign where
# the true effect of the email on spending shrinks with recency
# (tau = 10 - 0.75 * recency).
sim_toy_data <- function(n = 400, seed = 1) {
  set.seed(seed)
  recency <- sample(1:12, n, replace = TRUE)
  history <- stats::runif(n, min = 0, max = 500)
  newbie <- stats::rbinom(n, size = 1, prob = 0.3)
  emailed <- stats::rbinom(n, size = 1, prob = 0.5)
  tau <- 10 - 0.75 * recency
  baseline <- 20 + 0.1 * history - recency + 5 * newbie
  spend <- baseline + emailed * tau + stats::rnorm(n, mean = 0, sd = 5)
  tibble::tibble(recency, history, newbie, emailed, tau, spend)
}

# Linear workflow that lets the email effect vary with every feature
interaction_wf <- function() {
  workflows::workflow(
    spend ~ (recency + history + newbie) * emailed,
    parsnip::linear_reg()
  )
}

# Linear workflow for a T-learner: the treatment is left out, since each
# group's model only sees one treatment value
per_arm_wf <- function() {
  workflows::workflow(spend ~ recency + history + newbie, parsnip::linear_reg())
}

# Regression tree workflow for per-group outcome models: deterministic, and
# different from the linear effect models it is paired with in X-learner tests
per_arm_tree_wf <- function() {
  workflows::workflow(
    spend ~ recency + history + newbie,
    parsnip::decision_tree(mode = "regression")
  )
}

# Logistic regression workflow that predicts the treatment, for learners
# that estimate the propensity
propensity_wf <- function() {
  workflows::workflow(emailed ~ recency + history + newbie, parsnip::logistic_reg())
}

# Five fixed cross-fitting folds, for learners that cross-fit
toy_folds <- function(data) {
  set.seed(1)
  rsample::vfold_cv(data, v = 5)
}

# Eight customers with estimated effects 8 down to 1, alternating emailed and
# not emailed. The metric tests work out their scores by hand.
hand_scored <- function() {
  tibble::tibble(
    .pred_cate = c(8, 7, 6, 5, 4, 3, 2, 1),
    emailed    = c(1, 0, 1, 0, 1, 0, 1, 0),
    spend      = c(10, 2, 6, 4, 3, 5, 1, 3)
  )
}

# A linear model that errors if it is ever fit. Its engine argument is only
# evaluated when the model is fit, so an error from fit()'s own checks means
# the check came before any model fit.
unfittable_spec <- function() {
  parsnip::linear_reg() |>
    parsnip::set_engine("lm", model = stop("The model was fit."))
}

# Two rankings of the same 400 toy customers, grouped by model, for the plot
# tests: "true" ranks them by their true effect, "noisy" by the true effect
# plus noise. No model is fit, so the plots are quick and always the same.
scored_models <- function() {
  toy <- sim_toy_data()
  set.seed(2)
  noisy <- toy$tau + stats::rnorm(nrow(toy), sd = 3)
  dplyr::bind_rows(
    dplyr::mutate(toy, model = "true", .pred_cate = tau),
    dplyr::mutate(toy, model = "noisy", .pred_cate = noisy)
  ) |>
    dplyr::group_by(model)
}

# The geoms of a plot's layers, in order (e.g., "GeomLine")
layer_geoms <- function(plot) {
  unname(vapply(plot$layers, function(layer) class(layer$geom)[1], character(1)))
}

# Draw a plot's grobs on a null device (no Rplots.pdf), where ggplot warns
# about rows it removes
draw_plot <- function(plot) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  ggplot2::ggplot_gtable(ggplot2::ggplot_build(plot))
}

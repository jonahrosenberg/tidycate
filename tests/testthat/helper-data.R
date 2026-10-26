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

# A linear model that errors if it is ever fit. Its engine argument is only
# evaluated when the model is fit, so an error from fit()'s own checks means
# the check came before any model fit.
unfittable_spec <- function() {
  parsnip::linear_reg() |>
    parsnip::set_engine("lm", model = stop("The model was fit."))
}

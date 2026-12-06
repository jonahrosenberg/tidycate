#' Plot propensity overlap
#'
#' Plots each unit's estimated propensity (its chance of being treated) as a
#' histogram for each treatment group. The learners assume every unit could
#' have landed in either group (overlap); propensities near 0 or 1 break that.
#' The dashed lines are at 0.01 and 0.99, where the R- and DR-learners warn.
#'
#' @param object One of:
#'   * A fitted R- or DR-learner whose propensity was a workflow: plots the
#'     cross-fitted propensities of its training data, which the fit keeps.
#'   * A fitted X-learner whose propensity was a workflow: plots its
#'     propensity model's predictions for `new_data`.
#'   * A data frame with a column of propensities and the treatment, for
#'     propensities estimated any other way.
#' @param new_data For an X-learner fit, held-out data (e.g., a test set) with
#'   the propensity model's predictors and the treatment column. The X-learner
#'   fits its propensity model on all of its training data, so its
#'   predictions for those same units would be overconfident. Not used for
#'   other fits.
#' @param propensity For a data frame, the propensity column, unquoted.
#' @param treatment For a data frame, the treatment column, unquoted.
#' @param bins The number of histogram bins, a whole number (default `50`).
#' @param ... Not currently used.
#'
#' @details
#' In a randomized experiment, every unit has the same chance of treatment,
#' so estimated propensities pile up around it (e.g., near 0.5), with both
#' groups' histograms on top of each other. When treatment wasn't randomized,
#' the histograms can drift apart: units with propensities near 0 or 1 have
#' few or no comparable units in the other group, so their effects rest on
#' extrapolation.
#'
#' A learner fit with a known propensity (a number) has nothing to plot,
#' since every unit has the same chance; neither do the S- and T-learners,
#' which don't use a propensity.
#'
#' The plot is a ggplot object, so it can be changed with ggplot code.
#'
#' @return A ggplot object.
#'
#' @family plots
#' @examples
#' set.seed(1)
#' n <- 2000
#' recency <- sample(1:12, n, replace = TRUE)
#' # Recent customers were emailed more often, so treatment isn't randomized
#' emailed <- rbinom(n, size = 1, prob = plogis(2 - 0.4 * recency))
#' spend <- 20 - recency + emailed * (10 - 0.75 * recency) + rnorm(n, sd = 5)
#' emails <- data.frame(recency, emailed, spend)
#'
#' wf <- workflows::workflow(spend ~ recency, parsnip::linear_reg())
#' propensity_wf <- workflows::workflow(emailed ~ recency, parsnip::logistic_reg())
#' fitted <- dr_learner(wf, effect_model = parsnip::linear_reg(),
#'                      propensity = propensity_wf) |>
#'   fit(data = emails, treatment = emailed)
#'
#' plot_overlap(fitted)
#' @export
plot_overlap <- function(object, ...) {
  UseMethod("plot_overlap")
}

#' @rdname plot_overlap
#' @export
plot_overlap.data.frame <- function(object, propensity, treatment, bins = 50, ...) {
  check_dots_empty()
  propensity_name <- select_one(object, {{ propensity }}, "propensity")
  treatment_name <- select_one(object, {{ treatment }}, "treatment")
  overlap_plot(object[[propensity_name]], object[[treatment_name]], treatment_name, bins)
}

#' @rdname plot_overlap
#' @export
plot_overlap.r_learner_fit <- function(object, new_data = NULL, bins = 50, ...) {
  check_dots_empty()
  plot_stored_overlap(object, new_data, bins)
}

#' @rdname plot_overlap
#' @export
plot_overlap.dr_learner_fit <- function(object, new_data = NULL, bins = 50, ...) {
  check_dots_empty()
  plot_stored_overlap(object, new_data, bins)
}

#' @rdname plot_overlap
#' @export
plot_overlap.x_learner_fit <- function(object, new_data, bins = 50, ...) {
  check_dots_empty()
  check_estimated_propensity(object)
  if (missing(new_data)) {
    cli::cli_abort(c(
      "An X-learner fit needs {.arg new_data} to plot propensities.",
      "i" = "Its propensity model was fit on all of its training data, so give it held-out data with the treatment column, such as a test set."
    ))
  }
  if (!has_name(new_data, object$treatment)) {
    cli::cli_abort(
      "{.arg new_data} needs the treatment column, {.field {object$treatment}}, to split the units by group."
    )
  }
  propensity <- predict_propensity(object$propensity, new_data, object$treated_value)
  overlap_plot(propensity, new_data[[object$treatment]], object$treatment, bins)
}

#' @rdname plot_overlap
#' @export
plot_overlap.cate_fit <- function(object, ...) {
  cli::cli_abort(
    "The {learner_type(object)}-learner doesn't use a propensity, so there's no overlap to plot."
  )
}

# The R- and DR-learners keep their cross-fitted training propensities when
# the propensity was a workflow
plot_stored_overlap <- function(object, new_data, bins, call = caller_env()) {
  check_estimated_propensity(object, call)
  if (!is.null(new_data)) {
    cli::cli_abort(
      c(
        "This {learner_type(object)}-learner fit doesn't use {.arg new_data}.",
        "i" = "It plots the cross-fitted propensities of its training data, which the fit keeps."
      ),
      call = call
    )
  }
  propensities <- object$propensities
  overlap_plot(propensities$.propensity, propensities[[object$treatment]],
               object$treatment, bins, call)
}

check_estimated_propensity <- function(object, call = caller_env()) {
  known <- object$models$propensity$known
  if (!is.null(known)) {
    cli::cli_abort(
      c(
        "This {learner_type(object)}-learner was fit with a known propensity ({known}), so there's no overlap to plot.",
        "i" = "Every unit had the same chance of being treated."
      ),
      call = call
    )
  }
}

overlap_plot <- function(propensity, treatment, treatment_name, bins, call = caller_env()) {
  check_bins(bins, call)
  if (!is.numeric(propensity)) {
    cli::cli_abort(
      "The propensities must be numeric, not {.obj_type_friendly {propensity}}.",
      call = call
    )
  }
  data <- tibble::tibble(.propensity = propensity, .treatment = factor(treatment))
  ggplot2::ggplot(data, ggplot2::aes(x = .data$.propensity, fill = .data$.treatment)) +
    ggplot2::geom_histogram(bins = bins, position = "identity", alpha = 0.5) +
    ggplot2::geom_vline(xintercept = c(0.01, 0.99), linetype = "dashed", colour = "grey50") +
    ggplot2::coord_cartesian(xlim = c(0, 1)) +
    ggplot2::labs(x = "Estimated propensity (chance of treatment)", y = "Units",
                  fill = treatment_name)
}

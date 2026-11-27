# Stop unless `x` is an unfitted workflow, as every learner's constructor
# requires
check_unfitted_workflow <- function(x, arg = caller_arg(x), call = caller_env()) {
  if (!inherits(x, "workflow")) {
    cli::cli_abort(
      "{.arg {arg}} must be a workflow, not {.obj_type_friendly {x}}.",
      call = call
    )
  }
  if (workflows::is_trained_workflow(x)) {
    cli::cli_abort("{.arg {arg}} must be an unfitted workflow.", call = call)
  }
  invisible(x)
}

# Names of the input columns a workflow uses as predictors. Works once the
# workflow's preprocessing has been run.
predictor_names <- function(wf) {
  hardhat::extract_mold(wf) |>
    purrr::pluck("blueprint", "ptypes", "predictors") |>
    names()
}

# What kind of outcome the workflow models, read once its preprocessing has
# been run (before any model is fit): the outcome column's name, the model's
# mode and, for a binary outcome, the event level and its
# predicted-probability column
outcome_info <- function(wf_pre, event_level, call = caller_env()) {
  name <- names(hardhat::extract_mold(wf_pre)$blueprint$ptypes$outcomes)
  mode <- hardhat::extract_spec_parsnip(wf_pre)$mode
  event <- NULL
  event_column <- NULL
  if (mode == "classification") {
    outcome_levels <- hardhat::extract_mold(wf_pre) |>
      purrr::pluck("blueprint", "ptypes", "outcomes", 1) |>
      levels()
    if (length(outcome_levels) != 2) {
      cli::cli_abort(
        "Classification outcomes must have exactly two levels, not {length(outcome_levels)}.",
        call = call
      )
    }
    event <- if (event_level == "first") outcome_levels[1] else outcome_levels[2]
    event_column <- paste0(".pred_", event)
  }
  list(name = name, mode = mode, event = event, event_column = event_column)
}

# Each unit's observed outcome as a number, as a workflow saw it after
# preprocessing (`wf` is fitted, or has had its preprocessing run): the value
# itself for a numeric outcome, or 1/0 for the event level of a binary
# outcome. Reading it from the processed data keeps it on the same scale as
# the predictions (e.g., after a recipe step on the outcome).
observed_outcome <- function(wf, outcome) {
  y <- hardhat::extract_mold(wf)$outcomes[[1]]
  if (outcome$mode == "regression") y else as.numeric(y == outcome$event)
}

# Predicted outcome for every row from one fitted workflow: the mean for a
# numeric outcome, or the probability of the event level for a binary outcome
predict_outcome <- function(wf_fit, data, mode, event_column) {
  if (mode == "regression") {
    predict(wf_fit, data)[[".pred"]]
  } else {
    predict(wf_fit, data, type = "prob")[[event_column]]
  }
}

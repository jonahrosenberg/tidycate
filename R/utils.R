# Names of the input columns a workflow uses as predictors. Works once the
# workflow's preprocessing has been run.
predictor_names <- function(wf) {
  hardhat::extract_mold(wf) |>
    purrr::pluck("blueprint", "ptypes", "predictors") |>
    names()
}

# Names of the predictor columns after preprocessing, e.g. "recency:emailed"
# from a formula interaction or "emailed_email" from a dummy-variable step
processed_predictor_names <- function(wf) {
  hardhat::extract_mold(wf) |>
    purrr::pluck("predictors") |>
    names()
}

# Predicted outcome for every row: the mean for a numeric outcome, or the
# probability of the event level for a binary outcome
predict_outcome <- function(object, data) {
  if (object$mode == "regression") {
    predict(object$fit, data)[[".pred"]]
  } else {
    predict(object$fit, data, type = "prob")[[object$event_column]]
  }
}

# Predict every row twice, once as treated and once as control
predict_both_arms <- function(object, new_data) {
  as_treated <- dplyr::mutate(new_data, !!object$treatment := object$treated_value)
  as_control <- dplyr::mutate(new_data, !!object$treatment := object$control_value)

  tibble::tibble(
    .pred_control = predict_outcome(object, as_control),
    .pred_treated = predict_outcome(object, as_treated)
  )
}

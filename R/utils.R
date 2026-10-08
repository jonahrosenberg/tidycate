# Names of the input columns a fitted workflow uses as predictors
predictor_names <- function(wf_fit) {
  hardhat::extract_mold(wf_fit) |>
    purrr::pluck("blueprint", "ptypes", "predictors") |>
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

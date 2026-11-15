# Cross-fitting, for learners whose later steps use predictions from earlier
# models (the R- and DR-learners). Each unit's prediction
# comes from a model fit without it, so the later steps don't inherit the
# earlier models' overfitting.

# Turn `folds` into an rsample object (design decision D8). A number makes
# that many folds with rsample::vfold_cv(), stratified by the treatment so
# every fold has a similar share of treated units. An rsample object is used
# as given, if it holds out every row of `data` exactly once.
make_folds <- function(folds, data, treatment, call = caller_env()) {
  if (inherits(folds, "rset")) {
    held_out <- unlist(lapply(folds$splits, as.integer, data = "assessment"))
    if (!identical(sort(held_out), seq_len(nrow(data)))) {
      cli::cli_abort(
        c(
          "{.arg folds} must hold out every row of {.arg data} exactly once.",
          "i" = "Build it from {.arg data} with {.fn rsample::vfold_cv} or {.fn rsample::group_vfold_cv}; bootstraps and validation splits don't qualify."
        ),
        call = call
      )
    }
    return(folds)
  }

  if (!is.numeric(folds) || length(folds) != 1 || is.na(folds) ||
      folds != round(folds) || folds < 2) {
    cli::cli_abort(
      "{.arg folds} must be a whole number of at least 2, or an rsample object such as {.code rsample::vfold_cv(data)}.",
      call = call
    )
  }
  if (folds > nrow(data)) {
    cli::cli_abort(
      "{.arg folds} can't be more than the number of rows in {.arg data} ({nrow(data)}).",
      call = call
    )
  }
  rsample::vfold_cv(data, v = folds, strata = dplyr::all_of(treatment))
}

# Stop unless every fold's training rows (the other folds) include both
# treated and control units, for learners that fit a model in each group
# within each fold. Folds made from a number are stratified by the
# treatment, so only an rsample object given by the user can fail this.
check_folds_have_both_groups <- function(folds, treated, treatment, call = caller_env()) {
  for (split in folds$splits) {
    analysis_treated <- treated[as.integer(split, data = "analysis")]
    if (all(analysis_treated) || !any(analysis_treated)) {
      cli::cli_abort(
        c(
          "Each fold's models need treated and control units to train on, but at least one fold's training rows have only one group.",
          "i" = "Use more rows per fold or fewer folds, or stratify {.arg folds} by {.field {treatment}}, e.g. {.code rsample::vfold_cv(data, strata = {treatment})}."
        ),
        call = call
      )
    }
  }
  invisible(folds)
}

# For each fold, fit the workflow on the other folds and predict the held-out
# rows: the mean for a numeric outcome, or the probability of `event_column`
# for a binary one. Only the folds' row numbers are used, and the rows come
# from `data`, which can differ from the data the folds were built on (e.g.,
# with the treatment converted to a factor for a propensity model).
# `fit_rows`, a logical vector with one value per row of `data`, restricts
# each fold's training rows to those where it is TRUE (e.g., only treated
# units); the model still predicts every held-out row.
cross_fit <- function(wf, data, folds, mode, event_column, fit_rows = NULL) {
  held_out_preds <- rep(NA_real_, nrow(data))
  for (split in folds$splits) {
    analysis_rows <- as.integer(split, data = "analysis")
    held_out_rows <- as.integer(split, data = "assessment")
    if (!is.null(fit_rows)) {
      analysis_rows <- analysis_rows[fit_rows[analysis_rows]]
    }
    fold_fit <- fit(wf, data = data[analysis_rows, , drop = FALSE])
    held_out_preds[held_out_rows] <- predict_outcome(
      fold_fit, data[held_out_rows, , drop = FALSE], mode, event_column
    )
  }
  held_out_preds
}

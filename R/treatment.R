# Check the treatment coding (design decision D2) and return the values that
# mean "treated" and "control", in the same type as the treatment column.
treatment_values <- function(x, name, treated_level, call = caller_env()) {
  if (anyNA(x)) {
    cli::cli_abort("Treatment column {.field {name}} has missing values.", call = call)
  }

  if (is.numeric(x) || is.logical(x)) {
    if (!is.null(treated_level)) {
      cli::cli_abort(
        c(
          "{.arg treated_level} is only used for factor or character treatments.",
          "i" = "For a 0/1 or TRUE/FALSE treatment, 1 or TRUE means treated."
        ),
        call = call
      )
    }
    if (is.numeric(x) && !all(x %in% c(0, 1))) {
      cli::cli_abort(
        "Numeric treatment column {.field {name}} must contain only 0 and 1.",
        call = call
      )
    }
    values <- if (is.numeric(x)) {
      list(treated = 1, control = 0)
    } else {
      list(treated = TRUE, control = FALSE)
    }
  } else if (is.factor(x) || is.character(x)) {
    levels_seen <- if (is.factor(x)) levels(droplevels(x)) else sort(unique(x))
    if (length(levels_seen) != 2) {
      cli::cli_abort(
        "Treatment column {.field {name}} must have exactly two values, not {length(levels_seen)}.",
        call = call
      )
    }
    if (is.null(treated_level)) {
      cli::cli_abort(
        c(
          "{.arg treated_level} is required for a factor or character treatment.",
          "i" = "Which value of {.field {name}} means treated: {.or {.val {levels_seen}}}?"
        ),
        call = call
      )
    }
    if (!treated_level %in% levels_seen) {
      cli::cli_abort(
        "{.arg treated_level} must be one of {.or {.val {levels_seen}}}, not {.val {treated_level}}.",
        call = call
      )
    }
    control_level <- setdiff(levels_seen, treated_level)
    values <- if (is.factor(x)) {
      list(
        treated = factor(treated_level, levels = levels(x)),
        control = factor(control_level, levels = levels(x))
      )
    } else {
      list(treated = treated_level, control = control_level)
    }
  } else {
    cli::cli_abort(
      "Treatment column {.field {name}} must be 0/1, TRUE/FALSE, a factor, or character, not {.obj_type_friendly {x}}.",
      call = call
    )
  }

  if (!all(c(values$treated, values$control) %in% x)) {
    cli::cli_abort(
      "Treatment column {.field {name}} must contain both treated and control units.",
      call = call
    )
  }
  values
}

# The name of the one column that `treatment` selects (design decision D1)
select_treatment <- function(data, treatment, call = caller_env()) {
  name <- names(dplyr::select(data, {{ treatment }}))
  if (length(name) != 1) {
    cli::cli_abort("{.arg treatment} must select exactly one column.", call = call)
  }
  name
}

# Does the treatment reach the model? Runs the workflow's preprocessing (its
# formula or recipe, already prepared in `wf_pre`) on the first 1,000 rows
# twice, once with everyone treated and once with everyone in control. If the
# processed predictors differ, the treatment gets through. Unlike matching
# column names, this works however preprocessing renames columns (dummy
# variables, interactions, PCA), and the fixed number of rows keeps it cheap
# on large data. No model is fit.
treatment_reaches_model <- function(wf_pre, data, treatment, values) {
  blueprint <- hardhat::extract_mold(wf_pre)$blueprint
  rows <- dplyr::slice_head(data, n = 1000)

  as_treated <- dplyr::mutate(rows, !!treatment := values$treated)
  as_control <- dplyr::mutate(rows, !!treatment := values$control)

  !identical(
    hardhat::forge(as_treated, blueprint)$predictors,
    hardhat::forge(as_control, blueprint)$predictors
  )
}

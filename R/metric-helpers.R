# Shared by the uplift metrics (qini_coef(), uplift_at_k()), qini_curve(),
# and cate_cal_table(). Each takes three columns: the observed outcome
# (`truth`), the estimated effect (`estimate`), and the treatment
# (`treatment`). All three are found and checked once, on all of the data,
# before any grouping; then each group's rows are converted to numbers.

# Checking the inputs ------------------------------------------------------

# The name of the one column that a tidy-select argument picks. ungroup()
# first, because select() on grouped data adds the grouping columns.
# select()'s own error (e.g., a column that doesn't exist) is passed on,
# under an error that names the user's function.
select_one <- function(data, column, arg, call = caller_env()) {
  if (quo_is_missing(enquo(column))) {
    cli::cli_abort("{.arg {arg}} is required.", call = call)
  }
  name <- try_fetch(
    names(dplyr::select(dplyr::ungroup(data), {{ column }})),
    error = function(cnd) {
      cli::cli_abort("Can't select the {.arg {arg}} column.", parent = cnd, call = call)
    }
  )
  if (length(name) != 1) {
    cli::cli_abort("{.arg {arg}} must select exactly one column.", call = call)
  }
  name
}

# The outcome's event level: NULL for a numeric outcome; for a two-level
# factor, its first or second level (`event_level`, as in yardstick). A
# binary outcome's effects are then differences in event rates.
outcome_event <- function(truth, name, event_level, call = caller_env()) {
  event_level <- arg_match0(event_level, c("first", "second"),
                            arg_nm = "event_level", error_call = call)
  if (is.numeric(truth)) {
    return(NULL)
  }
  if (is.factor(truth)) {
    if (length(levels(truth)) != 2) {
      cli::cli_abort(
        "A factor outcome must have exactly two levels, but {.field {name}} has {length(levels(truth))}.",
        call = call
      )
    }
    return(levels(truth)[if (event_level == "first") 1 else 2])
  }
  cli::cli_abort(
    c(
      "Outcome column {.field {name}} must be numeric or a two-level factor, not {.obj_type_friendly {truth}}.",
      "i" = "Convert it with {.code factor()} (and choose the event with {.arg event_level}) or with {.code as.numeric()}."
    ),
    call = call
  )
}

check_na_rm <- function(na_rm, call = caller_env()) {
  if (!is_bool(na_rm)) {
    cli::cli_abort(
      "{.arg na_rm} must be {.code TRUE} or {.code FALSE}, not {.obj_type_friendly {na_rm}}.",
      call = call
    )
  }
}

# Check the three columns' values (on all the data, before any grouping) and
# return what convert_inputs() needs: the treated value and the event level.
# A treatment with only one group (all treated or all control) is an error
# here. The treatment coding follows fit() (D2).
check_inputs <- function(truth, estimate, treatment, names, treated_level,
                         event_level, na_rm, case_weights_given, call = caller_env()) {
  if (case_weights_given) {
    cli::cli_abort("{.arg case_weights} isn't supported yet.", call = call)
  }
  check_na_rm(na_rm, call)
  if (!is.numeric(estimate)) {
    cli::cli_abort(
      "Estimate column {.field {names[['estimate']]}} must be numeric, not {.obj_type_friendly {estimate}}.",
      call = call
    )
  }
  event <- outcome_event(truth, names[["truth"]], event_level, call)
  values <- treatment_values(treatment[!is.na(treatment)], names[["treatment"]],
                             treated_level, call)
  list(treated = values$treated, event = event)
}

# The vector versions check that the three vectors have the same length,
# then run the same checks
check_vec_inputs <- function(truth, estimate, treatment, treated_level, event_level,
                             na_rm, case_weights_given, call = caller_env()) {
  lengths <- c(length(truth), length(estimate), length(treatment))
  if (length(unique(lengths)) != 1) {
    cli::cli_abort(
      "{.arg truth}, {.arg estimate}, and {.arg treatment} must have the same length, not {lengths}.",
      call = call
    )
  }
  check_inputs(truth, estimate, treatment,
               names = c(truth = "truth", estimate = "estimate", treatment = "treatment"),
               treated_level, event_level, na_rm, case_weights_given, call)
}

# Shared start of every data-frame version: find the three columns, check
# them, and return their names (`names`, by role; `columns`, unnamed, for
# pick(), since all_of() would rename the columns to a vector's names) plus
# the checks' results
prepare_columns <- function(data, truth, estimate, treatment, treated_level,
                            event_level, na_rm, case_weights_given,
                            call = caller_env()) {
  names <- c(
    truth     = select_one(data, {{ truth }}, "truth", call),
    estimate  = select_one(data, {{ estimate }}, "estimate", call),
    treatment = select_one(data, {{ treatment }}, "treatment", call)
  )
  checked <- check_inputs(data[[names[["truth"]]]], data[[names[["estimate"]]]],
                          data[[names[["treatment"]]]], names, treated_level,
                          event_level, na_rm, case_weights_given, call)
  list(names = names, columns = unname(names), checked = checked)
}

# The curve and the table can't be NA, so with `na_rm = FALSE` missing values
# are an error (the metrics return NA instead, as in yardstick)
check_no_missing <- function(data, names, na_rm, call = caller_env()) {
  has_missing <- vapply(names, function(name) anyNA(data[[name]]), logical(1))
  with_missing <- unique(names[has_missing])
  if (!na_rm && length(with_missing) > 0) {
    cli::cli_abort(
      c(
        "{.field {with_missing}} {?has/have} missing values.",
        "i" = "Use {.code na_rm = TRUE} to drop those rows."
      ),
      call = call
    )
  }
}

check_k <- function(k, call = caller_env()) {
  if (!is.numeric(k) || length(k) != 1 || is.na(k) || k <= 0 || k > 1) {
    cli::cli_abort(
      "{.arg k} must be a single number above 0 and at most 1, not {.val {k}}.",
      call = call
    )
  }
}

check_bins <- function(bins, call = caller_env()) {
  if (!is.numeric(bins) || length(bins) != 1 || is.na(bins) || bins < 1 ||
      bins != round(bins)) {
    cli::cli_abort(
      "{.arg bins} must be a single whole number, at least 1, not {.val {bins}}.",
      call = call
    )
  }
}

# Converting the inputs ----------------------------------------------------

# For one group of rows: drop rows with missing values (`na_rm = TRUE`) and
# return the outcome as numbers (1/0 for the event of a binary outcome), the
# treatment as TRUE/FALSE, and the estimates. With `na_rm = FALSE`, missing
# values give NULL, so the score is NA (yardstick's rule).
convert_inputs <- function(truth, estimate, treatment, checked, na_rm) {
  missing <- is.na(truth) | is.na(estimate) | is.na(treatment)
  if (any(missing)) {
    if (!na_rm) {
      return(NULL)
    }
    truth     <- truth[!missing]
    estimate  <- estimate[!missing]
    treatment <- treatment[!missing]
  }
  list(
    y        = if (is.null(checked$event)) truth else as.numeric(truth == checked$event),
    treated  = treatment == checked$treated,
    estimate = estimate
  )
}

# The same, for the current group inside summarize() or reframe(), where
# pick() gets that group's columns
group_inputs <- function(columns, prepared, na_rm) {
  names <- prepared$names
  convert_inputs(columns[[names[["truth"]]]], columns[[names[["estimate"]]]],
                 columns[[names[["treatment"]]]], prepared$checked, na_rm)
}

# Every score needs both treated and control units. All of the data having
# only one group is an error (check_inputs()), but one group of grouped data,
# or what's left of it after dropping missing values, can still lack one:
# then the score is NA, with a warning.
has_both_groups <- function(inputs, what) {
  ok <- any(inputs$treated) && any(!inputs$treated)
  if (!ok) {
    cli::cli_warn("{what} needs both treated and control units, so it is NA.")
  }
  ok
}

# Sum `x` within each group of `index` (whole numbers 1 to `n`), with 0 for
# groups with no rows
sum_by <- function(x, index, n) {
  out <- numeric(n)
  if (length(x) > 0) {
    sums <- rowsum(x, index)
    out[as.integer(rownames(sums))] <- sums[, 1]
  }
  out
}

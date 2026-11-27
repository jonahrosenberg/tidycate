# print() methods for every learner, before and after fitting: one for the
# unfitted learners (parent class "cate_learner") and one for the fitted ones
# ("cate_fit"). print() only formats what the objects already store, so it
# takes no time however large the data. fit() stores what it needs: short
# descriptions of the models, the outcome's name, the group sizes, and, for
# the R- and DR-learners, the folds and the range of any estimated
# propensities, all from values fit() has already computed (a few KB).

#' @export
print.cate_learner <- function(x, ...) {
  type <- learner_type(x)
  cli::cat_line(cli::rule(left = paste0(type, "-learner [not fitted]"), line = 2))
  cat_fields(model_fields(describe_models(x), type))
  invisible(x)
}

#' @export
print.cate_fit <- function(x, ...) {
  type <- learner_type(x)
  cli::cat_line(cli::rule(left = paste0(type, "-learner [fitted]"), line = 2))
  cat_fields(data_fields(x))
  cli::cat_line()
  cli::cat_line(cli::rule(left = "Models"))
  cat_fields(model_fields(
    x$models, type,
    treatment = x$treatment,
    folds = x$folds,
    propensity_estimates = x$propensity_estimates
  ))
  invisible(x)
}

# What fit() stores ----------------------------------------------------------

# Short descriptions of a learner's models, as text. Fits store these rather
# than the unfitted workflows, since a recipe keeps a copy of the data it was
# created from.
describe_models <- function(learner) {
  outcome_wf <- learner$outcome_model
  models <- list(
    outcome = list(
      model = model_label(hardhat::extract_spec_parsnip(outcome_wf)),
      preprocessor = preprocessor_label(outcome_wf),
      kind = preprocessor_kind(outcome_wf)
    )
  )
  if (!is.null(learner$effect_model)) {
    models$effect <- list(model = model_label(learner$effect_model))
  }
  if (!is.null(learner$propensity)) {
    models$propensity <- if (is.numeric(learner$propensity)) {
      list(known = learner$propensity)
    } else {
      list(
        model = model_label(hardhat::extract_spec_parsnip(learner$propensity)),
        preprocessor = preprocessor_label(learner$propensity)
      )
    }
  }
  models
}

# The number of treated and control units, from a logical (or 0/1) vector
group_counts <- function(treated) {
  treated <- as.logical(treated)
  c(treated = sum(treated), control = sum(!treated))
}

# How the folds were made: how many, which rsample function made them, and
# the stratifying or grouping column, if any. Not the folds themselves, which
# hold a copy of the data.
describe_folds <- function(folds) {
  list(
    n = nrow(folds),
    type = class(folds)[1],
    strata = attr(folds, "strata"),
    group = attr(folds, "group")
  )
}

# The range of the estimated propensities, and how many are below 0.01 or
# above 0.99 (those warn_extreme_propensity() warns about)
summarize_propensity <- function(propensity) {
  list(
    range = range(propensity),
    n_extreme = sum(propensity < 0.01 | propensity > 0.99)
  )
}

# Text for the printed lines --------------------------------------------------

# "S", "T", "X", "R", or "DR", from the object's class (e.g., "dr_learner_fit")
learner_type <- function(x) {
  toupper(sub("_learner(_fit)?$", "", class(x)[1]))
}

# A parsnip model as "rand_forest (ranger)": the model and its engine.
# Settings such as `trees = 500` are left out.
model_label <- function(spec) {
  if (is.null(spec$engine)) {
    class(spec)[1]
  } else {
    paste0(class(spec)[1], " (", spec$engine, ")")
  }
}

# How a workflow chooses its columns: "formula", "recipe", or "variables"
# (workflows::add_variables())
preprocessor_kind <- function(wf) {
  preprocessor <- hardhat::extract_preprocessor(wf)
  if (inherits(preprocessor, "formula")) {
    "formula"
  } else if (inherits(preprocessor, "recipe")) {
    "recipe"
  } else {
    "variables"
  }
}

# A workflow's preprocessing as one line: the formula itself; a recipe's
# steps (the first 5, then how many more); or the columns given to
# add_variables(), as workflows prints them
preprocessor_label <- function(wf) {
  preprocessor <- hardhat::extract_preprocessor(wf)
  kind <- preprocessor_kind(wf)
  if (kind == "formula") {
    return(expr_text(preprocessor))
  }
  if (kind == "recipe") {
    steps <- vapply(
      preprocessor$steps,
      function(step) paste0(class(step)[1], "()"),
      character(1)
    )
    if (length(steps) == 0) {
      return("recipe with no steps")
    }
    if (length(steps) > 5) {
      steps <- c(steps[1:5], paste0("and ", length(steps) - 5, " more"))
    }
    return(paste0("recipe: ", paste(steps, collapse = ", ")))
  }
  paste0(
    "outcomes ", expr_text(quo_get_expr(preprocessor$outcomes)),
    "; predictors ", expr_text(quo_get_expr(preprocessor$predictors))
  )
}

# A propensity to two significant digits, counted from whichever end (0 or
# 1) is closer, so values near 1 don't round up to 1: 0.587 gives "0.59",
# 0.9951 gives "0.9951", and 0.0043 gives "0.0043". At least two decimals,
# so 0.598 gives "0.60", not "0.6". Within 0.001 of either end, just
# "<0.001" or ">0.999".
format_propensity <- function(p) {
  if (p < 0.001) {
    return("<0.001")
  }
  if (p > 0.999) {
    return(">0.999")
  }
  rounded <- if (p < 0.5) signif(p, 2) else 1 - signif(1 - p, 2)
  format(rounded, nsmall = 2)
}

# The folds as "5 from vfold_cv(), stratified by emailed"
folds_label <- function(folds) {
  how <- if (is.character(folds$strata)) {
    paste0(", stratified by ", folds$strata)
  } else if (!is.null(folds$group)) {
    paste0(", grouped by ", unname(folds$group))
  } else {
    ""
  }
  paste0(folds$n, " from ", folds$type, "()", how)
}

# The "Models" lines, for unfitted and fitted learners. Each element is one
# field: its first line follows the label, and later lines are indented under
# it. A fit adds the treatment's name, the folds (R and DR), and the range of
# the estimated propensities (R and DR, when estimated).
model_fields <- function(models, type, treatment = NULL, folds = NULL,
                         propensity_estimates = NULL) {
  outcome_note <- switch(type,
    S  = paste0("with ", treatment %||% "the treatment", " as a predictor"),
    T  = "one per group",
    X  = "one per group",
    R  = "cross-fitted",
    DR = "one per group, cross-fitted"
  )
  fields <- list(
    "Outcome model" = c(
      paste0(models$outcome$model, ", ", outcome_note),
      models$outcome$preprocessor
    )
  )

  if (!is.null(models$effect)) {
    # The R-learner weights its effect model unless the propensity is a known
    # 0.5, when every weight is the same
    weighted <- type == "R" && !identical(models$propensity$known, 0.5)
    effect_note <- if (type == "X") {
      ", one per group"
    } else if (weighted) {
      ", weighted by (treatment - propensity)^2"
    } else {
      ""
    }
    fields[["Effect model"]] <- c(
      paste0(models$effect$model, effect_note),
      paste0("same ", models$outcome$kind, " as the outcome model")
    )
  }

  if (!is.null(models$propensity)) {
    fields[["Propensity"]] <- if (!is.null(models$propensity$known)) {
      paste0(models$propensity$known, " (known)")
    } else {
      how <- if (type == "X") "fit on all rows" else "cross-fitted"
      c(
        paste0(models$propensity$model, ", ", how),
        models$propensity$preprocessor,
        propensity_label(propensity_estimates)
      )
    }
  }

  if (!is.null(folds)) {
    fields[["Folds"]] <- folds_label(folds)
  }
  fields
}

# The estimated propensities as "estimates 0.41 to 0.60", plus how many are
# below 0.01 or above 0.99, if any. NULL if there are none to describe.
propensity_label <- function(propensity_estimates) {
  if (is.null(propensity_estimates)) {
    return(NULL)
  }
  label <- paste0(
    "estimates ", format_propensity(propensity_estimates$range[1]),
    " to ", format_propensity(propensity_estimates$range[2])
  )
  if (propensity_estimates$n_extreme > 0) {
    label <- paste0(
      label, "; ", format(propensity_estimates$n_extreme, big.mark = ","),
      " below 0.01 or above 0.99"
    )
  }
  label
}

# A treatment value as it should read: 1, TRUE, or "email" (in quotes)
value_label <- function(value) {
  if (is.character(value) || is.factor(value)) {
    paste0('"', value, '"')
  } else {
    as.character(value)
  }
}

# A fit's outcome, treatment, and training rows
data_fields <- function(x) {
  outcome <- if (x$mode == "regression") {
    paste0(x$outcome_name, " (numeric)")
  } else {
    paste0(
      x$outcome_name, ' (binary; effects are differences in the probability of "',
      x$event, '")'
    )
  }
  count <- function(n) format(n, big.mark = ",")
  list(
    "Outcome" = outcome,
    "Treatment" = paste0(
      x$treatment, " (treated = ", value_label(x$treated_value),
      ", control = ", value_label(x$control_value), ")"
    ),
    "Training" = paste0(
      count(sum(x$n)), " rows (", count(x$n[["treated"]]), " treated, ",
      count(x$n[["control"]]), " control)"
    )
  )
}

# Print fields with their labels lined up
cat_fields <- function(fields) {
  width <- max(nchar(names(fields))) + 2
  for (label in names(fields)) {
    lines <- fields[[label]]
    cli::cat_line(format(paste0(label, ":"), width = width), lines[1])
    for (line in lines[-1]) {
      cli::cat_line(strrep(" ", width), line)
    }
  }
}

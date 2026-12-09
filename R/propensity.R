# Check a learner's `propensity` argument (design decision D6): either a
# known chance of treatment strictly between 0 and 1, or an unfitted
# classification workflow that predicts the treatment
check_propensity <- function(propensity, call = caller_env()) {
  if (is.numeric(propensity)) {
    if (length(propensity) != 1 || is.na(propensity) || propensity <= 0 || propensity >= 1) {
      cli::cli_abort(
        c(
          "A numeric {.arg propensity} must be a single number strictly between 0 and 1.",
          "i" = "It is each unit's chance of being treated, so 0 or 1 would leave one group empty."
        ),
        call = call
      )
    }
  } else if (inherits(propensity, "workflow")) {
    if (workflows::is_trained_workflow(propensity)) {
      cli::cli_abort("The {.arg propensity} workflow must be unfitted.", call = call)
    }
    mode <- hardhat::extract_spec_parsnip(propensity)$mode
    if (mode != "classification") {
      cli::cli_abort(
        c(
          "The {.arg propensity} workflow must be a classification model, not {.val {mode}}.",
          "i" = "It predicts each unit's chance of being treated, e.g. with {.code logistic_reg()}."
        ),
        call = call
      )
    }
  } else {
    cli::cli_abort(
      "{.arg propensity} must be a number or a workflow, not {.obj_type_friendly {propensity}}.",
      call = call
    )
  }
  invisible(propensity)
}

# The treatment column as a factor, since a classification workflow needs a
# factor outcome. Factor treatments are left as they are; other codings
# become a factor exactly as factor() makes one, so a recipe created from
# data with factor(<treatment>) has matching levels. The propensity is read
# from the treated value's probability column by name, so the level order
# doesn't matter.
treatment_as_factor <- function(x) {
  if (is.factor(x)) x else factor(x)
}

# Get ready to fit a propensity workflow, before any model is fit: convert
# the treatment to a factor, run only the workflow's preprocessing, and
# check that its outcome is the treatment. Returns the data to fit it on.
prepare_propensity <- function(propensity, data, treatment, call = caller_env()) {
  data[[treatment]] <- treatment_as_factor(data[[treatment]])

  # A recipe created from data where the treatment wasn't a factor fails
  # here, so explain the fix along with recipes' own error
  wf_pre <- tryCatch(
    workflows::.fit_pre(propensity, data),
    error = function(e) {
      cli::cli_abort(
        c(
          "Couldn't prepare the {.arg propensity} workflow with {.field {treatment}} as a factor.",
          "i" = "The propensity model is a classification model, which needs a factor outcome, so {.fn fit} converts {.field {treatment}} to a factor first.",
          "i" = "If the workflow uses a recipe, create the recipe from data where {.field {treatment}} is already a factor, e.g. {.code recipe({treatment} ~ ..., data = mutate(train, {treatment} = factor({treatment})))}."
        ),
        parent = e,
        call = call
      )
    }
  )

  outcome <- names(hardhat::extract_mold(wf_pre)$blueprint$ptypes$outcomes)
  if (!identical(outcome, treatment)) {
    cli::cli_abort(
      c(
        "The {.arg propensity} workflow must predict {.field {treatment}}, not {.field {outcome}}.",
        "i" = "It estimates each unit's chance of being treated, e.g. {.code workflow({treatment} ~ <features>, logistic_reg())}."
      ),
      call = call
    )
  }
  data
}

# Warn when any propensity is below 0.01 or above 0.99. Such units are
# almost certain to be in one group (weak overlap), and learners that divide
# by the propensity give them extreme pseudo-outcomes. A warning, not an
# error: these units are part of the data, but the user should know.
warn_extreme_propensity <- function(propensity) {
  n_extreme <- sum(propensity < 0.01 | propensity > 0.99)
  if (n_extreme > 0) {
    cli::cli_warn(c(
      "{n_extreme} of {length(propensity)} propensities {cli::qty(n_extreme)}{?is/are} below 0.01 or above 0.99.",
      "i" = "These units are almost certain to be in one group, so the data say little about the other group, and their pseudo-outcomes, which divide by a number close to 0, can be extreme.",
      "i" = "Check that the treated and control groups overlap on the features."
    ))
  }
  invisible(propensity)
}

# Stop if any propensity is exactly 0 or 1 (decided 2026-11-15, shared by the
# R- and DR-learners). Such a unit has no chance of being in one group, and
# the learners' pseudo-outcomes divide by the propensity, by 1 minus it, or
# by the treatment minus it, so they can't be computed. Values merely near 0
# or 1 get warn_extreme_propensity()'s warning instead; nothing is clipped.
check_propensity_bounds <- function(propensity, call = caller_env()) {
  if (any(propensity == 0 | propensity == 1)) {
    cli::cli_abort(
      c(
        "Some estimated propensities are exactly 0 or 1, so their pseudo-outcomes can't be computed.",
        "i" = "Every unit needs some chance of being in either group (overlap)."
      ),
      call = call
    )
  }
  invisible(propensity)
}

# What the R- and DR-learners keep for plot_overlap(): each training unit's
# cross-fitted propensity, next to its treatment as coded in `data`
stored_propensities <- function(propensity, data, treatment) {
  stored <- tibble::tibble(.propensity = propensity)
  stored[[treatment]] <- data[[treatment]]
  stored
}

# Each row's propensity: the known number, or the fitted workflow's predicted
# probability of the treated value
predict_propensity <- function(propensity, new_data, treated_value) {
  if (is.numeric(propensity)) {
    propensity
  } else {
    predict(propensity, new_data, type = "prob")[[paste0(".pred_", treated_value)]]
  }
}

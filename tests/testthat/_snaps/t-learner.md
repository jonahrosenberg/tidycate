# t_learner() rejects non-workflows and fitted workflows

    Code
      t_learner(parsnip::linear_reg())
    Condition
      Error in `t_learner()`:
      ! `outcome_model` must be a workflow, not a <linear_reg> object.

---

    Code
      t_learner(fit(per_arm_wf(), data = toy))
    Condition
      Error in `t_learner()`:
      ! `outcome_model` must be an unfitted workflow.

# predict() validates `type`

    Code
      predict(fitted, new_data = toy, type = "probability")
    Condition
      Error in `predict()`:
      ! `type` must be one of "cate" or "potential_outcomes", not "probability".

# fit() errors on badly specified treatments

    Code
      fit(learner, data = toy)
    Condition
      Error in `fit()`:
      ! `treatment` is required, e.g. `treatment = emailed`.

---

    Code
      fit(learner, data = toy, treatment = c(emailed, newbie))
    Condition
      Error in `fit()`:
      ! `treatment` must select exactly one column.

---

    Code
      fit(learner, data = dplyr::filter(toy, emailed == 1), treatment = emailed)
    Condition
      Error in `fit()`:
      ! Treatment column emailed must contain both treated and control units.

# fit() errors before fitting if the workflow uses the treatment

    Code
      fit(t_learner(all_columns), data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The T-learner's outcome model can't use emailed as a predictor.
      i The T-learner fits a separate model in each treatment group, where emailed is the same for every row.
      i Leave it out of the formula (e.g., `spend ~ . - emailed`) or the recipe (e.g., `step_rm(emailed)`).

---

    Code
      fit(t_learner(interaction), data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The T-learner's outcome model can't use emailed as a predictor.
      i The T-learner fits a separate model in each treatment group, where emailed is the same for every row.
      i Leave it out of the formula (e.g., `spend ~ . - emailed`) or the recipe (e.g., `step_rm(emailed)`).

---

    Code
      fit(t_learner(dummies), data = toy_factor, treatment = emailed, treated_level = "email")
    Condition
      Error in `fit()`:
      ! The T-learner's outcome model can't use emailed as a predictor.
      i The T-learner fits a separate model in each treatment group, where emailed is the same for every row.
      i Leave it out of the formula (e.g., `spend ~ . - emailed`) or the recipe (e.g., `step_rm(emailed)`).

# fit() errors on outcomes with more than two classes

    Code
      fit(t_learner(wf), data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! Classification outcomes must have exactly two levels, not 3.


# s_learner() rejects non-workflows and fitted workflows

    Code
      s_learner(parsnip::linear_reg())
    Condition
      Error in `s_learner()`:
      ! `outcome_model` must be a workflow, not a <linear_reg> object.

---

    Code
      s_learner(fit(interaction_wf(), data = toy))
    Condition
      Error in `s_learner()`:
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
      fit(learner, data = toy, treatment = emailed, treated_level = "1")
    Condition
      Error in `fit()`:
      ! `treated_level` is only used for factor or character treatments.
      i For a 0/1 or TRUE/FALSE treatment, 1 or TRUE means treated.

---

    Code
      fit(learner, data = dplyr::mutate(toy, emailed = emailed * 2), treatment = emailed)
    Condition
      Error in `fit()`:
      ! Numeric treatment column emailed must contain only 0 and 1.

---

    Code
      fit(learner, data = dplyr::mutate(toy, emailed = dplyr::if_else(dplyr::row_number() ==
        1, NA, emailed)), treatment = emailed)
    Condition
      Error in `fit()`:
      ! Treatment column emailed has missing values.

---

    Code
      fit(learner, data = dplyr::filter(toy, emailed == 1), treatment = emailed)
    Condition
      Error in `fit()`:
      ! Treatment column emailed must contain both treated and control units.

---

    Code
      fit(learner, data = toy_factor, treatment = emailed)
    Condition
      Error in `fit()`:
      ! `treated_level` is required for a factor or character treatment.
      i Which value of emailed means treated: "email" or "no_email"?

---

    Code
      fit(learner, data = toy_factor, treatment = emailed, treated_level = "yes")
    Condition
      Error in `fit()`:
      ! `treated_level` must be one of "email" or "no_email", not "yes".

# fit() errors if the workflow doesn't use the treatment

    Code
      fit(s_learner(no_treatment), data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The S-learner's outcome model must use emailed as a predictor.
      i Add it to the workflow's formula or recipe.

# fit() errors before fitting if preprocessing removes the treatment

    Code
      fit(s_learner(removed), data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! Preprocessing removed emailed, so the outcome model can't use it as a predictor.
      i Check the workflow's formula or recipe for a term or step that drops it, such as `- emailed` or `step_rm(emailed)`.

---

    Code
      fit(s_learner(subtracted), data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! Preprocessing removed emailed, so the outcome model can't use it as a predictor.
      i Check the workflow's formula or recipe for a term or step that drops it, such as `- emailed` or `step_rm(emailed)`.

# a short treatment name is checked by its values, not its name

    Code
      fit(s_learner(removed), data = toy, treatment = w)
    Condition
      Error in `fit()`:
      ! Preprocessing removed w, so the outcome model can't use it as a predictor.
      i Check the workflow's formula or recipe for a term or step that drops it, such as `- w` or `step_rm(w)`.

# fit() warns if the model ignores the treatment

    Code
      fitted <- fit(s_learner(no_split), data = toy, treatment = emailed)
    Condition
      Warning:
      The outcome model's predictions don't change with emailed.
      i Every estimated effect will be zero: the model isn't using the treatment (for example, a tree that never splits on it).

# fit() errors on outcomes with more than two classes

    Code
      fit(s_learner(wf), data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! Classification outcomes must have exactly two levels, not 3.


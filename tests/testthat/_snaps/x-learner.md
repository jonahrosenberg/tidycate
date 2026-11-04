# x_learner() rejects non-workflows and fitted workflows

    Code
      x_learner(parsnip::linear_reg(), propensity = 0.5)
    Condition
      Error in `x_learner()`:
      ! `outcome_model` must be a workflow, not a <linear_reg> object.

---

    Code
      x_learner(fit(per_arm_wf(), data = toy), propensity = 0.5)
    Condition
      Error in `x_learner()`:
      ! `outcome_model` must be an unfitted workflow.

# x_learner() checks `effect_model`

    Code
      x_learner(per_arm_wf(), effect_model = per_arm_wf(), propensity = 0.5)
    Condition
      Error in `x_learner()`:
      ! `effect_model` must be a model specification, not a workflow.
      i The effect models reuse `outcome_model`'s preprocessing, so give only the model, e.g. `rand_forest()`.

---

    Code
      x_learner(per_arm_wf(), effect_model = "lm", propensity = 0.5)
    Condition
      Error in `x_learner()`:
      ! `effect_model` must be a model specification, such as `linear_reg()`, not a string.

---

    Code
      x_learner(per_arm_wf(), effect_model = parsnip::logistic_reg(), propensity = 0.5)
    Condition
      Error in `x_learner()`:
      ! `effect_model` must be a regression model, not "classification".
      i The effect models predict estimated effects, which are numbers even when the outcome is binary.

# an effect model with no mode is set to regression, with a warning

    Code
      learner <- x_learner(per_arm_wf(), effect_model = parsnip::decision_tree(),
      propensity = 0.5)
    Condition
      Warning:
      `effect_model` had no mode, so it was set to "regression".
      i Effect models are always regressions: they predict estimated effects, which are numbers.

# with no effect model, the outcome model's is reused, with a warning

    Code
      learner <- x_learner(per_arm_tree_wf(), propensity = 0.5)
    Condition
      Warning:
      No `effect_model` was given, so the effect models reuse `outcome_model`'s model (`decision_tree()`).
      i Set `effect_model` to choose it yourself, e.g. `effect_model = linear_reg()`.

# a binary outcome needs an effect model

    Code
      x_learner(wf, propensity = 0.5)
    Condition
      Error in `x_learner()`:
      ! `effect_model` is required when `outcome_model` is a classification model.
      i The effect models predict estimated effects (differences in predicted probability), which are numbers, so they need a regression model.
      i For example: `effect_model = linear_reg()`.

# x_learner() checks `propensity`

    Code
      x_learner(per_arm_wf())
    Condition
      Error in `x_learner()`:
      ! `propensity` is required.
      i Use a number when the chance of treatment is known (e.g., `propensity = 0.5` for a 50/50 experiment), or a workflow that predicts the treatment.

---

    Code
      x_learner(per_arm_wf(), propensity = 0)
    Condition
      Error in `x_learner()`:
      ! A numeric `propensity` must be a single number strictly between 0 and 1.
      i It is each unit's chance of being treated, so 0 or 1 would leave one group empty.

---

    Code
      x_learner(per_arm_wf(), propensity = 1)
    Condition
      Error in `x_learner()`:
      ! A numeric `propensity` must be a single number strictly between 0 and 1.
      i It is each unit's chance of being treated, so 0 or 1 would leave one group empty.

---

    Code
      x_learner(per_arm_wf(), propensity = c(0.4, 0.6))
    Condition
      Error in `x_learner()`:
      ! A numeric `propensity` must be a single number strictly between 0 and 1.
      i It is each unit's chance of being treated, so 0 or 1 would leave one group empty.

---

    Code
      x_learner(per_arm_wf(), propensity = "0.5")
    Condition
      Error in `x_learner()`:
      ! `propensity` must be a number or a workflow, not a string.

---

    Code
      x_learner(per_arm_wf(), propensity = fitted_wf)
    Condition
      Error in `x_learner()`:
      ! The `propensity` workflow must be unfitted.

---

    Code
      x_learner(per_arm_wf(), propensity = regression_wf)
    Condition
      Error in `x_learner()`:
      ! The `propensity` workflow must be a classification model, not "regression".
      i It predicts each unit's chance of being treated, e.g. with `logistic_reg()`.

# predict() has no potential outcomes and validates `type`

    Code
      predict(fitted, new_data = toy, type = "potential_outcomes")
    Condition
      Error in `predict()`:
      ! The X-learner doesn't predict potential outcomes.
      i Its estimate combines two effect models instead of subtracting two outcome predictions, so there are no matching `.pred_control` and `.pred_treated`.
      i Use `type = "cate"`, or a T-learner if you need potential outcomes.

---

    Code
      predict(fitted, new_data = toy, type = "probability")
    Condition
      Error in `predict()`:
      ! `type` must be one of "cate", not "probability".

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

# fit() errors before fitting if the outcome model uses the treatment

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The X-learner's outcome model can't use emailed as a predictor.
      i The X-learner fits a separate outcome model in each treatment group, where emailed is the same for every row.
      i Leave it out of the formula (e.g., `spend ~ . - emailed`) or the recipe (e.g., `step_rm(emailed)`).

# fit() errors before fitting if the propensity workflow doesn't predict the treatment

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The `propensity` workflow must predict emailed, not newbie.
      i It estimates each unit's chance of being treated, e.g. `workflow(emailed ~ <features>, logistic_reg())`.

# fit() errors if preprocessing removes rows

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The X-learner can't use preprocessing that removes rows (e.g., `step_naomit()`).
      i Remove those rows from `data` before calling `fit()`.

# fit() errors on outcomes with more than two classes

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! Classification outcomes must have exactly two levels, not 3.


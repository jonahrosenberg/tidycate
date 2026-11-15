# r_learner() rejects non-workflows

    Code
      r_learner(parsnip::linear_reg(), propensity = 0.5)
    Condition
      Error in `r_learner()`:
      ! `outcome_model` must be a workflow, not a <linear_reg> object.

# r_learner() checks `effect_model`

    Code
      r_learner(per_arm_wf(), effect_model = per_arm_wf(), propensity = 0.5)
    Condition
      Error in `r_learner()`:
      ! `effect_model` must be a model specification, not a workflow.
      i The effect model reuses `outcome_model`'s preprocessing, so give only the model, e.g. `rand_forest()`.

---

    Code
      r_learner(per_arm_wf(), effect_model = "lm", propensity = 0.5)
    Condition
      Error in `r_learner()`:
      ! `effect_model` must be a model specification, such as `linear_reg()`, not a string.

---

    Code
      r_learner(per_arm_wf(), effect_model = parsnip::logistic_reg(), propensity = 0.5)
    Condition
      Error in `r_learner()`:
      ! `effect_model` must be a regression model, not "classification".
      i The effect model predicts estimated effects, which are numbers even when the outcome is binary.

# an effect model with no mode is set to regression, with a warning

    Code
      learner <- r_learner(per_arm_wf(), effect_model = parsnip::decision_tree(),
      propensity = 0.5)
    Condition
      Warning:
      `effect_model` had no mode, so it was set to "regression".
      i Effect models are always regressions: they predict estimated effects, which are numbers.

# with no effect model, the outcome model's is reused, with a warning

    Code
      learner <- r_learner(per_arm_tree_wf(), propensity = 0.5)
    Condition
      Warning:
      No `effect_model` was given, so the effect model reuses `outcome_model`'s model (`decision_tree()`).
      i Set `effect_model` to choose it yourself, e.g. `effect_model = linear_reg()`.

# a binary outcome needs an effect model

    Code
      r_learner(wf, propensity = 0.5)
    Condition
      Error in `r_learner()`:
      ! `effect_model` is required when `outcome_model` is a classification model.
      i The effect model predicts estimated effects (differences in predicted probability), which are numbers, so it needs a regression model.
      i For example: `effect_model = linear_reg()`.

# r_learner() checks `propensity`

    Code
      r_learner(per_arm_wf(), effect_model = parsnip::linear_reg())
    Condition
      Error in `r_learner()`:
      ! `propensity` is required.
      i Use a number when the chance of treatment is known (e.g., `propensity = 0.5` for a 50/50 experiment), or a workflow that predicts the treatment.

---

    Code
      linear_r(propensity = 0)
    Condition
      Error in `r_learner()`:
      ! A numeric `propensity` must be a single number strictly between 0 and 1.
      i It is each unit's chance of being treated, so 0 or 1 would leave one group empty.

---

    Code
      linear_r(propensity = regression_wf)
    Condition
      Error in `r_learner()`:
      ! The `propensity` workflow must be a classification model, not "regression".
      i It predicts each unit's chance of being treated, e.g. with `logistic_reg()`.

# predict() has no potential outcomes and validates `type`

    Code
      predict(fitted, new_data = toy, type = "potential_outcomes")
    Condition
      Error in `predict()`:
      ! The R-learner doesn't predict potential outcomes.
      i Its effect model is fit directly to pseudo-outcomes, so there are no matching `.pred_control` and `.pred_treated`.
      i Use `type = "cate"`, or a T-learner if you need potential outcomes.

---

    Code
      predict(fitted, new_data = toy, type = "probability")
    Condition
      Error in `predict()`:
      ! `type` must be one of "cate", not "probability".

# fit() errors before fitting on invalid folds

    Code
      fit(learner, data = toy, treatment = emailed, folds = 1)
    Condition
      Error in `fit()`:
      ! `folds` must be a whole number of at least 2, or an rsample object such as `rsample::vfold_cv(data)`.

---

    Code
      fit(learner, data = toy, treatment = emailed, folds = 2.5)
    Condition
      Error in `fit()`:
      ! `folds` must be a whole number of at least 2, or an rsample object such as `rsample::vfold_cv(data)`.

---

    Code
      fit(learner, data = toy, treatment = emailed, folds = "five")
    Condition
      Error in `fit()`:
      ! `folds` must be a whole number of at least 2, or an rsample object such as `rsample::vfold_cv(data)`.

---

    Code
      fit(learner, data = toy, treatment = emailed, folds = 401)
    Condition
      Error in `fit()`:
      ! `folds` can't be more than the number of rows in `data` (400).

---

    Code
      fit(learner, data = toy, treatment = emailed, folds = bootstrapped)
    Condition
      Error in `fit()`:
      ! `folds` must hold out every row of `data` exactly once.
      i Build it from `data` with `rsample::vfold_cv()` or `rsample::group_vfold_cv()`; bootstraps and validation splits don't qualify.

---

    Code
      fit(learner, data = toy, treatment = emailed, folds = other_data)
    Condition
      Error in `fit()`:
      ! `folds` must hold out every row of `data` exactly once.
      i Build it from `data` with `rsample::vfold_cv()` or `rsample::group_vfold_cv()`; bootstraps and validation splits don't qualify.

# fit() errors on badly specified treatments

    Code
      fit(linear_r(), data = toy)
    Condition
      Error in `fit()`:
      ! `treatment` is required, e.g. `treatment = emailed`.

---

    Code
      fit(linear_r(), data = dplyr::filter(toy, emailed == 1), treatment = emailed)
    Condition
      Error in `fit()`:
      ! Treatment column emailed must contain both treated and control units.

# fit() errors before fitting if the outcome model uses the treatment

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The R-learner's outcome model can't use emailed as a predictor.
      i It predicts the outcome from the features alone, so that the treatment's effect is left in the residuals.
      i Leave it out of the formula (e.g., `spend ~ . - emailed`) or the recipe (e.g., `step_rm(emailed)`).

# fit() errors before fitting if the propensity workflow doesn't predict the treatment

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The `propensity` workflow must predict emailed, not newbie.
      i It estimates each unit's chance of being treated, e.g. `workflow(emailed ~ <features>, logistic_reg())`.

# fit() errors before fitting if the effect model's engine can't use case weights

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The effect model's engine ("kernlab") can't use case weights, which the R-learner needs here.
      i Each unit's weight is (treatment - propensity)^2, so the weights differ unless the propensity is exactly 0.5.
      i Choose an effect model whose engine supports case weights, e.g. `linear_reg()` or `rand_forest()`.

# fit() errors if preprocessing removes rows

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The R-learner can't use preprocessing that removes rows (e.g., `step_naomit()`).
      i Remove those rows from `data` before calling `fit()`.

# fit() warns when propensities are below 0.01 or above 0.99

    Code
      fitted <- fit(linear_r(propensity = 0.995), data = toy, treatment = emailed,
      folds = folds)
    Condition
      Warning:
      400 of 400 propensities are below 0.01 or above 0.99.
      i These units are almost certain to be in one group, so the data say little about the other group, and their pseudo-outcomes, which divide by a number close to 0, can be extreme.
      i Check that the treated and control groups overlap on the features.

# fit() errors if any propensity is exactly 0 or 1

    Code
      fit(linear_r(certain), data = toy, treatment = emailed, folds = folds)
    Condition
      Warning:
      400 of 400 propensities are below 0.01 or above 0.99.
      i These units are almost certain to be in one group, so the data say little about the other group, and their pseudo-outcomes, which divide by a number close to 0, can be extreme.
      i Check that the treated and control groups overlap on the features.
      Error in `fit()`:
      ! Some estimated propensities are exactly 0 or 1, so their pseudo-outcomes can't be computed.
      i Every unit needs some chance of being in either group (overlap).


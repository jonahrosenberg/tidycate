# dr_learner() rejects non-workflows

    Code
      dr_learner(parsnip::linear_reg(), propensity = 0.5)
    Condition
      Error in `dr_learner()`:
      ! `outcome_model` must be a workflow, not a <linear_reg> object.

# dr_learner() checks `effect_model`

    Code
      dr_learner(per_arm_wf(), effect_model = per_arm_wf(), propensity = 0.5)
    Condition
      Error in `dr_learner()`:
      ! `effect_model` must be a model specification, not a workflow.
      i The effect model reuses `outcome_model`'s preprocessing, so give only the model, e.g. `rand_forest()`.

---

    Code
      dr_learner(per_arm_wf(), effect_model = "lm", propensity = 0.5)
    Condition
      Error in `dr_learner()`:
      ! `effect_model` must be a model specification, such as `linear_reg()`, not a string.

---

    Code
      dr_learner(per_arm_wf(), effect_model = parsnip::logistic_reg(), propensity = 0.5)
    Condition
      Error in `dr_learner()`:
      ! `effect_model` must be a regression model, not "classification".
      i The effect model predicts estimated effects, which are numbers even when the outcome is binary.

# an effect model with no mode is set to regression, with a warning

    Code
      learner <- dr_learner(per_arm_wf(), effect_model = parsnip::decision_tree(),
      propensity = 0.5)
    Condition
      Warning:
      `effect_model` had no mode, so it was set to "regression".
      i Effect models are always regressions: they predict estimated effects, which are numbers.

# with no effect model, the outcome model's is reused, with a warning

    Code
      learner <- dr_learner(per_arm_tree_wf(), propensity = 0.5)
    Condition
      Warning:
      No `effect_model` was given, so the effect model reuses `outcome_model`'s model (`decision_tree()`).
      i Set `effect_model` to choose it yourself, e.g. `effect_model = linear_reg()`.

# a binary outcome needs an effect model

    Code
      dr_learner(wf, propensity = 0.5)
    Condition
      Error in `dr_learner()`:
      ! `effect_model` is required when `outcome_model` is a classification model.
      i The effect model predicts estimated effects (differences in predicted probability), which are numbers, so it needs a regression model.
      i For example: `effect_model = linear_reg()`.

# dr_learner() checks `propensity`

    Code
      dr_learner(per_arm_wf(), effect_model = parsnip::linear_reg())
    Condition
      Error in `dr_learner()`:
      ! `propensity` is required.
      i Use a number when the chance of treatment is known (e.g., `propensity = 0.5` for a 50/50 experiment), or a workflow that predicts the treatment.

---

    Code
      linear_dr(propensity = 0)
    Condition
      Error in `dr_learner()`:
      ! A numeric `propensity` must be a single number strictly between 0 and 1.
      i It is each unit's chance of being treated, so 0 or 1 would leave one group empty.

---

    Code
      linear_dr(propensity = regression_wf)
    Condition
      Error in `dr_learner()`:
      ! The `propensity` workflow must be a classification model, not "regression".
      i It predicts each unit's chance of being treated, e.g. with `logistic_reg()`.

# predict() has no potential outcomes and validates `type`

    Code
      predict(fitted, new_data = toy, type = "potential_outcomes")
    Condition
      Error in `predict()`:
      ! The DR-learner doesn't predict potential outcomes.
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
      fit(learner, data = toy, treatment = emailed, folds = bootstrapped)
    Condition
      Error in `fit()`:
      ! `folds` must hold out every row of `data` exactly once.
      i Build it from `data` with `rsample::vfold_cv()` or `rsample::group_vfold_cv()`; bootstraps and validation splits don't qualify.

# fit() errors before fitting if a fold's training rows have only one group

    Code
      fit(learner, data = toy, treatment = emailed, folds = one_group)
    Condition
      Error in `fit()`:
      ! Each fold's models need treated and control units to train on, but at least one fold's training rows have only one group.
      i Use more rows per fold or fewer folds, or stratify `folds` by emailed, e.g. `rsample::vfold_cv(data, strata = emailed)`.

# fit() errors on badly specified treatments

    Code
      fit(linear_dr(), data = toy)
    Condition
      Error in `fit()`:
      ! `treatment` is required, e.g. `treatment = emailed`.

---

    Code
      fit(linear_dr(), data = dplyr::filter(toy, emailed == 1), treatment = emailed)
    Condition
      Error in `fit()`:
      ! Treatment column emailed must contain both treated and control units.

# fit() errors before fitting if the outcome model uses the treatment

    Code
      fit(learner, data = toy, treatment = emailed)
    Condition
      Error in `fit()`:
      ! The DR-learner's outcome model can't use emailed as a predictor.
      i The DR-learner fits a separate outcome model in each treatment group, where emailed is the same for every row.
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
      ! The DR-learner can't use preprocessing that removes rows (e.g., `step_naomit()`).
      i Remove those rows from `data` before calling `fit()`.

# fit() warns when propensities are below 0.01 or above 0.99

    Code
      fitted <- fit(linear_dr(propensity = 0.995), data = toy, treatment = emailed,
      folds = folds)
    Condition
      Warning:
      400 of 400 propensities are below 0.01 or above 0.99.
      i These units are almost certain to be in one group, so the data say little about the other group, and their pseudo-outcomes, which divide by a number close to 0, can be extreme.
      i Check that the treated and control groups overlap on the features.

# fit() errors if any propensity is exactly 0 or 1

    Code
      fit(linear_dr(certain), data = toy, treatment = emailed, folds = folds)
    Condition
      Warning:
      400 of 400 propensities are below 0.01 or above 0.99.
      i These units are almost certain to be in one group, so the data say little about the other group, and their pseudo-outcomes, which divide by a number close to 0, can be extreme.
      i Check that the treated and control groups overlap on the features.
      Error in `fit()`:
      ! Some estimated propensities are exactly 0 or 1, so their pseudo-outcomes can't be computed.
      i Every unit needs some chance of being in either group (overlap).


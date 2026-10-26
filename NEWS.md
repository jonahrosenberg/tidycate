# tidycate (development version)

* Added the T-learner. `t_learner()` creates a learner from any tidymodels
  workflow that leaves out the treatment, `fit()` fits it separately on the
  treated and control units, and `predict()` returns the estimated effect
  (`.pred_cate`) or the potential outcomes (`.pred_control`, `.pred_treated`).
  Numeric and binary outcomes are supported.

* Added the S-learner. `s_learner()` creates a learner from any tidymodels
  workflow, `fit()` checks the treatment and fits the workflow, and `predict()`
  returns the estimated effect (`.pred_cate`) or the potential outcomes
  (`.pred_control`, `.pred_treated`). Numeric and binary outcomes are supported.

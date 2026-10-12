# tidycate (development version)

* Added the S-learner. `s_learner()` creates a learner from any tidymodels
  workflow, `fit()` checks the treatment and fits the workflow, and `predict()`
  returns the estimated effect (`.pred_cate`) or the potential outcomes
  (`.pred_control`, `.pred_treated`). Numeric and binary outcomes are supported.

# Package index

## Create a learner

Each learner takes tidymodels workflows as its base models.

- [`s_learner()`](https://jonahrosenberg.github.io/tidycate/reference/s_learner.md)
  : Create an S-learner
- [`t_learner()`](https://jonahrosenberg.github.io/tidycate/reference/t_learner.md)
  : Create a T-learner
- [`x_learner()`](https://jonahrosenberg.github.io/tidycate/reference/x_learner.md)
  : Create an X-learner
- [`r_learner()`](https://jonahrosenberg.github.io/tidycate/reference/r_learner.md)
  : Create an R-learner
- [`dr_learner()`](https://jonahrosenberg.github.io/tidycate/reference/dr_learner.md)
  : Create a DR-learner

## Fit a learner

- [`fit(`*`<s_learner>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/fit.s_learner.md)
  : Fit an S-learner
- [`fit(`*`<t_learner>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/fit.t_learner.md)
  : Fit a T-learner
- [`fit(`*`<x_learner>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/fit.x_learner.md)
  : Fit an X-learner
- [`fit(`*`<r_learner>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/fit.r_learner.md)
  : Fit an R-learner
- [`fit(`*`<dr_learner>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/fit.dr_learner.md)
  : Fit a DR-learner

## Estimate effects

- [`predict(`*`<s_learner_fit>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/predict.s_learner_fit.md)
  : Predict effects from a fitted S-learner
- [`predict(`*`<t_learner_fit>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/predict.t_learner_fit.md)
  : Predict effects from a fitted T-learner
- [`predict(`*`<x_learner_fit>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/predict.x_learner_fit.md)
  : Predict effects from a fitted X-learner
- [`predict(`*`<r_learner_fit>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/predict.r_learner_fit.md)
  : Predict effects from a fitted R-learner
- [`predict(`*`<dr_learner_fit>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/predict.dr_learner_fit.md)
  : Predict effects from a fitted DR-learner
- [`augment(`*`<cate_fit>`*`)`](https://jonahrosenberg.github.io/tidycate/reference/augment.cate_fit.md)
  : Add estimated effects to data

## Evaluate the estimates

Uplift metrics for held-out data from a randomized experiment.

- [`qini_coef()`](https://jonahrosenberg.github.io/tidycate/reference/qini_coef.md)
  [`qini_coef_vec()`](https://jonahrosenberg.github.io/tidycate/reference/qini_coef.md)
  : Qini coefficient
- [`uplift_at_k()`](https://jonahrosenberg.github.io/tidycate/reference/uplift_at_k.md)
  [`uplift_at_k_vec()`](https://jonahrosenberg.github.io/tidycate/reference/uplift_at_k.md)
  : Uplift at k
- [`qini_curve()`](https://jonahrosenberg.github.io/tidycate/reference/qini_curve.md)
  : Qini curve
- [`cate_cal_table()`](https://jonahrosenberg.github.io/tidycate/reference/cate_cal_table.md)
  : Calibration table for estimated effects

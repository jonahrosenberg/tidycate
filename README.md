
<!-- README.md is generated from README.Rmd. Please edit that file -->

# tidycate

<!-- badges: start -->

[![R-CMD-check](https://github.com/jonahrosenberg/tidycate/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/jonahrosenberg/tidycate/actions/workflows/R-CMD-check.yaml)
[![Lifecycle:
experimental](https://img.shields.io/badge/lifecycle-experimental-orange.svg)](https://lifecycle.r-lib.org/articles/stages.html#experimental)
<!-- badges: end -->

tidycate builds causal meta-learners from
[tidymodels](https://www.tidymodels.org) workflows. Instead of
predicting an outcome, a meta-learner estimates how the effect of a
binary treatment varies across individuals: the conditional average
treatment effect (CATE). If you can fit a model with a workflow, such as
a boosted tree or a random forest, you can use it as a base learner.

> **Status:** tidycate is in early development. The S-, T-, X-, R-, and
> DR-learners and uplift metrics are available; overlap diagnostics are
> next, and the interface may still change.

## Why meta-learners?

For each individual, we only ever observe one outcome: the one under
treatment or the one under control, never both. That means the treatment
effect can’t be used directly as a prediction target. Meta-learners get
around this by breaking CATE estimation into ordinary supervised
learning problems, such as one outcome model per treatment group, and
then combining those models’ predictions into an effect estimate.

Building a meta-learner by hand in tidymodels means splitting the data
by treatment group, fitting several workflows, and combining their
predictions, and some learners also need cross-fitting to avoid
overfitting. tidycate aims to handle those steps for you.

As with any causal method, the estimates rely on the study design: they
assume there are no unmeasured confounders and that every kind of
individual could have received either treatment. A randomized experiment
guarantees both.

“Meta-learner” here is meant in the causal-inference sense. It is
unrelated to the meta-learner that blends models in
[stacks](https://stacks.tidymodels.org).

## Features

Available now:

- The S-, T-, and X-learners ([Künzel et al.,
  2019](https://doi.org/10.1073/pnas.1804597116)), `s_learner()`,
  `t_learner()`, and `x_learner()`, for numeric and binary outcomes,
  with `fit()` and `predict()` methods that return a tibble with one
  effect estimate per row
- The R-learner ([Nie and Wager,
  2021](https://doi.org/10.1093/biomet/asaa076)), `r_learner()`, which
  cross-fits its outcome and propensity models automatically
- The DR-learner ([Kennedy, 2023](https://doi.org/10.1214/23-EJS2157)),
  `dr_learner()`, which cross-fits its outcome models (one per treatment
  group) and propensity model automatically
- Uplift metrics for checking estimated effects on held-out data from a
  randomized experiment: `qini_coef()` and `uplift_at_k()`, which work
  like yardstick metrics, plus `qini_curve()` and the calibration table
  `cate_cal_table()`; `augment()` adds the estimated effects to the data

Planned:

- Diagnostics for propensity score overlap
- Standard errors for the uplift metrics

## Installation

You can install the development version of tidycate from
[GitHub](https://github.com/) with:

``` r
# install.packages("pak")
pak::pak("jonahrosenberg/tidycate")
```

## Related packages

- [grf](https://grf-labs.github.io/grf/) estimates heterogeneous
  treatment effects with causal forests.
- [tidyhte](https://ddimmery.github.io/tidyhte/) implements the doubly
  robust learner, with base learners from SuperLearner.

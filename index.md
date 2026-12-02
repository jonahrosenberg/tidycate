# tidycate

tidycate builds causal meta-learners from
[tidymodels](https://www.tidymodels.org) workflows. Instead of
predicting an outcome, a meta-learner estimates how the effect of a
binary treatment varies across individuals: the conditional average
treatment effect (CATE). If you can fit a model with a workflow, such as
a boosted tree or a random forest, you can use it as a base learner.

The [package website](https://jonahrosenberg.github.io/tidycate/) has
[an
introduction](https://jonahrosenberg.github.io/tidycate/articles/tidycate.html)
to the methods, with worked examples, and a [reference
page](https://jonahrosenberg.github.io/tidycate/reference/) for every
function.

> **Status:** tidycate is in early development. The S-, T-, X-, R-, and
> DR-learners and uplift metrics are available, and the interface may
> still change.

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
  2019](https://doi.org/10.1073/pnas.1804597116)),
  [`s_learner()`](https://jonahrosenberg.github.io/tidycate/reference/s_learner.md),
  [`t_learner()`](https://jonahrosenberg.github.io/tidycate/reference/t_learner.md),
  and
  [`x_learner()`](https://jonahrosenberg.github.io/tidycate/reference/x_learner.md),
  for numeric and binary outcomes, with
  [`fit()`](https://generics.r-lib.org/reference/fit.html) and
  [`predict()`](https://rdrr.io/r/stats/predict.html) methods that
  return a tibble with one effect estimate per row
- The R-learner ([Nie and Wager,
  2021](https://doi.org/10.1093/biomet/asaa076)),
  [`r_learner()`](https://jonahrosenberg.github.io/tidycate/reference/r_learner.md),
  which cross-fits its outcome and propensity models automatically
- The DR-learner ([Kennedy, 2023](https://doi.org/10.1214/23-EJS2157)),
  [`dr_learner()`](https://jonahrosenberg.github.io/tidycate/reference/dr_learner.md),
  which cross-fits its outcome models (one per treatment group) and
  propensity model automatically
- Uplift metrics for checking estimated effects on held-out data from a
  randomized experiment:
  [`qini_coef()`](https://jonahrosenberg.github.io/tidycate/reference/qini_coef.md)
  and
  [`uplift_at_k()`](https://jonahrosenberg.github.io/tidycate/reference/uplift_at_k.md),
  which work like yardstick metrics, plus
  [`qini_curve()`](https://jonahrosenberg.github.io/tidycate/reference/qini_curve.md)
  and the calibration table
  [`cate_cal_table()`](https://jonahrosenberg.github.io/tidycate/reference/cate_cal_table.md);
  [`augment()`](https://generics.r-lib.org/reference/augment.html) adds
  the estimated effects to the data
- A short printed summary of each learner and fitted learner: its models
  and their formulas or recipes, and once fitted, the outcome, the
  treatment, and the training rows

Planned:

- Plots, such as the Qini curve
- Diagnostics for propensity score overlap
- Standard errors for the uplift metrics

## Installation

You can install tidycate from CRAN with:

``` r

install.packages("tidycate")
```

And the development version from [GitHub](https://github.com/) with:

``` r

# install.packages("pak")
pak::pak("jonahrosenberg/tidycate")
```

## Example

A randomized email campaign, simulated so that the email raises spending
more for customers who bought recently:

``` r

library(tidycate)
library(tidymodels)

set.seed(1)
n <- 10000
emails <- tibble(
  recency = sample(1:12, n, replace = TRUE), # months since last purchase
  history = runif(n, 0, 500),                # past-year spending
  emailed = rbinom(n, 1, 0.5),               # the treatment: a coin flip
  spend   = 20 + 0.1 * history - recency +
    emailed * (10 - 0.75 * recency) + rnorm(n, sd = 5)
)

set.seed(2)
split <- initial_split(emails, strata = emailed)
train <- training(split)
test  <- testing(split)
```

Define the base models first. The outcome model can be any workflow,
here a random forest, and it leaves out the treatment, since the
X-learner fits it separately for the emailed and not-emailed customers.
The effect model is a model specification that reuses the outcome
model’s formula.

``` r

outcome_model <- workflow(spend ~ recency + history, rand_forest(mode = "regression"))
effect_model  <- linear_reg()
```

Then build the X-learner and fit it, naming the treatment column. The
email was a 50/50 coin flip, so the propensity (each customer’s chance
of being emailed) is known:

``` r

set.seed(3)
x_fit <- x_learner(outcome_model, effect_model = effect_model, propensity = 0.5) |>
  fit(data = train, treatment = emailed)
x_fit
#> ══ X-learner [fitted] ══════════════════════════════════════════════════════════
#> Outcome:   spend (numeric)
#> Treatment: emailed (treated = 1, control = 0)
#> Training:  7,499 rows (3,727 treated, 3,772 control)
#> 
#> ── Models ──────────────────────────────────────────────────────────────────────
#> Outcome model: rand_forest (ranger), one per group
#>                spend ~ recency + history
#> Effect model:  linear_reg (lm), one per group
#>                same formula as the outcome model
#> Propensity:    0.5 (known)
```

[`predict()`](https://rdrr.io/r/stats/predict.html) returns one
estimated effect per customer:

``` r

predict(x_fit, new_data = test)
#> # A tibble: 2,501 × 1
#>    .pred_cate
#>         <dbl>
#>  1       8.20
#>  2       2.10
#>  3       7.60
#>  4       4.87
#>  5       5.47
#>  6       4.87
#>  7       3.33
#>  8       5.42
#>  9       8.32
#> 10       5.57
#> # ℹ 2,491 more rows
```

The uplift metrics check how well the estimates rank held-out customers,
using only their observed spending. The Qini coefficient is the area
between the Qini curve and the line a random ranking would give:

``` r

augment(x_fit, new_data = test) |>
  qini_coef(truth = spend, estimate = .pred_cate, treatment = emailed)
#> # A tibble: 1 × 3
#>   .metric   .estimator .estimate
#>   <chr>     <chr>          <dbl>
#> 1 qini_coef standard       0.588
```

The Qini coefficient is noisy on small test sets, so use as much
held-out data as you can.

## Related packages

- [grf](https://grf-labs.github.io/grf/) estimates heterogeneous
  treatment effects with causal forests.
- [tidyhte](https://ddimmery.github.io/tidyhte/) implements the doubly
  robust learner, with base learners from SuperLearner.

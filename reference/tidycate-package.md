# tidycate: Causal Meta-Learners for 'tidymodels'

Builds causal meta-learners from any 'tidymodels' workflow, so a model
you would normally use for prediction, such as a boosted tree or random
forest, can instead estimate how the effect of a binary treatment varies
across individuals: the conditional average treatment effect (CATE).
Implements the S-, T-, and X-learners described by Künzel et al. (2019)
[doi:10.1073/pnas.1804597116](https://doi.org/10.1073/pnas.1804597116) ,
the R-learner of Nie and Wager (2021)
[doi:10.1093/biomet/asaa076](https://doi.org/10.1093/biomet/asaa076) ,
and the doubly robust learner (DR-learner) of Kennedy (2023)
[doi:10.1214/23-EJS2157](https://doi.org/10.1214/23-EJS2157) , for
numeric and binary outcomes. The R- and DR-learners cross-fit their
models automatically. Uplift metrics in the style of 'yardstick', such
as the Qini coefficient described by Gutierrez and Gérardy (2017)
<https://proceedings.mlr.press/v67/gutierrez17a.html>, check how well
the estimated effects rank units on held-out data from a randomized
experiment.

## See also

Useful links:

- <https://github.com/jonahrosenberg/tidycate>

- <https://jonahrosenberg.github.io/tidycate/>

- Report bugs at <https://github.com/jonahrosenberg/tidycate/issues>

## Author

**Maintainer**: Jonah Rosenberg <jonahrosenberg2004@gmail.com>
\[copyright holder\]

Authors:

- Jonah Rosenberg <jonahrosenberg2004@gmail.com> \[copyright holder\]

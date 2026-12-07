# models must be scored on the same customers, in the same order

    Code
      compare(dplyr::filter(scored, !(model == "noisy" & dplyr::row_number() == 1)))
    Condition
      Error in `compare_metrics()`:
      ! Every model must be scored on the same units.
      x Model "noisy" has 399 rows, but the baseline, "true", has 400.

---

    Code
      compare(reordered)
    Condition
      Error in `compare_metrics()`:
      ! Every model must be scored on the same units, in the same order.
      x Column spend differs between model "noisy" and the baseline, "true".
      i Keep each model's rows in the test set's order, as `augment()` returns them.

---

    Code
      compare(different_m)
    Condition
      Error in `compare_metrics()`:
      ! Every model must be scored on the same units, in the same order.
      x Column m_hat differs between model "noisy" and the baseline, "true".
      i Give every model the same `outcome_pred` column: the R-loss compares models fairly only when they share it.

# the models are checked

    Code
      compare(dplyr::ungroup(scored))
    Condition
      Error in `compare_metrics()`:
      ! `data` must be grouped by one column that names the models.
      i Stack each model's `augment()` output with `dplyr::bind_rows(.id = "model")`, then `dplyr::group_by(model)`.

---

    Code
      compare(dplyr::group_by(scored, model, newbie))
    Condition
      Error in `compare_metrics()`:
      ! `data` must be grouped by one column that names the models.
      i Stack each model's `augment()` output with `dplyr::bind_rows(.id = "model")`, then `dplyr::group_by(model)`.

---

    Code
      compare(dplyr::filter(scored, model == "true"))
    Condition
      Error in `compare_metrics()`:
      ! Comparing needs at least two models, but model has 1.

---

    Code
      compare(scored, baseline = "best")
    Condition
      Error in `compare_metrics()`:
      ! `baseline` must be one of the models in model: "noisy" and "true".

---

    Code
      compare(scored, baseline = c("true", "noisy"))
    Condition
      Error in `compare_metrics()`:
      ! `baseline` must be one of the models in model: "noisy" and "true".

# compare_metrics()'s arguments are checked

    Code
      compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        baseline = "true")
    Condition
      Error in `compare_metrics()`:
      ! `metrics` is required: one or more of "qini_coef", "uplift_at_k", and "r_loss".

---

    Code
      compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        metrics = "rmse", baseline = "true")
    Condition
      Error in `compare_metrics()`:
      ! `metrics` must be one of "qini_coef", "uplift_at_k", or "r_loss", not "rmse".

---

    Code
      compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        metrics = "qini_coef")
    Condition
      Error in `compare_metrics()`:
      ! `baseline` is required: the name of the model to compare the others with.

---

    Code
      compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        metrics = "r_loss", baseline = "true", propensity = 0.5)
    Condition
      Error in `compare_metrics()`:
      ! `outcome_pred` is required for the R-loss.

---

    Code
      compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        metrics = "r_loss", baseline = "true", outcome_pred = m_hat)
    Condition
      Error in `compare_metrics()`:
      ! `propensity` is required for the R-loss.

---

    Code
      compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        metrics = "uplift_at_k", baseline = "true", k = 0)
    Condition
      Error in `compare_metrics()`:
      ! `k` must be a single number above 0 and at most 1, not 0.

---

    Code
      compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        metrics = "qini_coef", baseline = "true", times = 1)
    Condition
      Error in `compare_metrics()`:
      ! `times` must be a single whole number, at least 2, not 1.

---

    Code
      compare_metrics(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        metrics = "qini_coef", baseline = "true", level = 0)
    Condition
      Error in `compare_metrics()`:
      ! `level` must be a single number between 0 and 1, such as 0.95, not 0.


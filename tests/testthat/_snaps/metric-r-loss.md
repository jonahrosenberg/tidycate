# a group without both treatment groups gets NA, with a warning

    Code
      loss <- r_loss(dplyr::group_by(scored, learner), truth = spend, estimate = .pred_cate,
      treatment = emailed, outcome_pred = m_hat, propensity = 0.5, std_error = TRUE)
    Condition
      Warning:
      There was 1 warning in `dplyr::summarize()`.
      i In argument: `r_loss_result(...)`.
      i In group 2: `learner = "b"`.
      Caused by warning:
      ! The R-loss needs both treated and control units, so it is NA.

# r_loss()'s arguments are checked

    Code
      r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        outcome_pred = m_hat)
    Condition
      Error in `r_loss()`:
      ! `propensity` is required.

---

    Code
      r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        outcome_pred = m_hat, propensity = 1)
    Condition
      Error in `r_loss()`:
      ! `propensity` must be a single number between 0 and 1, not 1.
      i It's the chance each unit had of being treated, such as 0.5 for a coin flip.

---

    Code
      r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        outcome_pred = m_hat, propensity = c(0.4, 0.6))
    Condition
      Error in `r_loss()`:
      ! `propensity` must be a single number between 0 and 1, not 0.4 and 0.6.
      i It's the chance each unit had of being treated, such as 0.5 for a coin flip.

---

    Code
      r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        propensity = 0.5)
    Condition
      Error in `r_loss()`:
      ! `outcome_pred` is required.

---

    Code
      r_loss(dplyr::mutate(scored, m_hat = "four"), truth = spend, estimate = .pred_cate,
      treatment = emailed, outcome_pred = m_hat, propensity = 0.5)
    Condition
      Error in `r_loss()`:
      ! The `outcome_pred` column m_hat must be numeric, not a character vector.

---

    Code
      r_loss(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        outcome_pred = m_hat, propensity = 0.5, std_error = TRUE, level = 95)
    Condition
      Error in `r_loss()`:
      ! `level` must be a single number between 0 and 1, such as 0.95, not 95.

# r_loss_vec()'s arguments are checked

    Code
      r_loss_vec(scored$spend, scored$.pred_cate, scored$emailed, scored$m_hat)
    Condition
      Error in `r_loss_vec()`:
      ! `propensity` is required.

---

    Code
      r_loss_vec(scored$spend, scored$.pred_cate, scored$emailed, 1:3, propensity = 0.5)
    Condition
      Error in `r_loss_vec()`:
      ! `outcome_pred` must have the same length as `truth` (8), not 3.

---

    Code
      r_loss_vec(scored$spend, scored$.pred_cate, scored$emailed, scored$m_hat,
      propensity = 0.5, std_error = TRUE)
    Condition
      Error in `r_loss_vec()`:
      ! `r_loss_vec()` returns a single number, so it has no standard error.
      i Use `r_loss()` with `std_error = TRUE`, which returns a tibble.


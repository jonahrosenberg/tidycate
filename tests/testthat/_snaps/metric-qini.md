# no estimate means no standard error

    Code
      qini <- qini_coef(dplyr::group_by(scored, learner), truth = spend, estimate = .pred_cate,
      treatment = emailed, std_error = TRUE)
    Condition
      Warning:
      There was 1 warning in `dplyr::summarize()`.
      i In argument: `qini_coef_result(...)`.
      i In group 2: `learner = "b"`.
      Caused by warning:
      ! The Qini coefficient needs both treated and control units, so it is NA.

# the standard-error arguments are checked

    Code
      qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        std_error = 1)
    Condition
      Error in `qini_coef()`:
      ! `std_error` must be `TRUE` or `FALSE`, not a number.

---

    Code
      qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        std_error = TRUE, level = 95)
    Condition
      Error in `qini_coef()`:
      ! `level` must be a single number between 0 and 1, such as 0.95, not 95.

---

    Code
      qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        std_error = TRUE, times = 2.5)
    Condition
      Error in `qini_coef()`:
      ! `times` must be a single whole number, at least 2, not 2.5.

---

    Code
      qini_coef_vec(scored$spend, scored$.pred_cate, scored$emailed, std_error = TRUE)
    Condition
      Error in `qini_coef_vec()`:
      ! `qini_coef_vec()` returns a single number, so it has no standard error.
      i Use `qini_coef()` with `std_error = TRUE`, which returns a tibble.


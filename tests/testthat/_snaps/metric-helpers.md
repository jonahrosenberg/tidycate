# with `na_rm = FALSE`, missing values are an error for the curve and table

    Code
      qini_curve(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        na_rm = FALSE)
    Condition
      Error in `qini_curve()`:
      ! spend and .pred_cate have missing values.
      i Use `na_rm = TRUE` to drop those rows.

---

    Code
      cate_cal_table(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        na_rm = FALSE)
    Condition
      Error in `cate_cal_table()`:
      ! spend and .pred_cate have missing values.
      i Use `na_rm = TRUE` to drop those rows.

# a group without both treatment groups gets NA, with a warning

    Code
      qini <- qini_coef(grouped, truth = spend, estimate = .pred_cate, treatment = emailed)
    Condition
      Warning:
      There was 1 warning in `dplyr::summarize()`.
      i In argument: `.estimate = qini_coef_value(...)`.
      i In group 2: `learner = "b"`.
      Caused by warning:
      ! The Qini coefficient needs both treated and control units, so it is NA.

# the columns are checked

    Code
      qini_coef(scored, truth = spend, estimate = .pred_cate)
    Condition
      Error in `qini_coef()`:
      ! `treatment` is required.

---

    Code
      qini_coef(scored, truth = spent, estimate = .pred_cate, treatment = emailed)
    Condition
      Error in `qini_coef()`:
      ! Can't select the `truth` column.
      Caused by error in `dplyr::select()`:
      ! Can't select columns that don't exist.
      x Column `spent` doesn't exist.

---

    Code
      qini_coef(scored, truth = c(spend, emailed), estimate = .pred_cate, treatment = emailed)
    Condition
      Error in `qini_coef()`:
      ! `truth` must select exactly one column.

---

    Code
      words <- dplyr::mutate(scored, .pred_cate = as.character(.pred_cate))
      qini_coef(words, truth = spend, estimate = .pred_cate, treatment = emailed)
    Condition
      Error in `qini_coef()`:
      ! Estimate column .pred_cate must be numeric, not a character vector.

# the outcome is checked

    Code
      logical_outcome <- dplyr::mutate(scored, spend = spend > 4)
      qini_coef(logical_outcome, truth = spend, estimate = .pred_cate, treatment = emailed)
    Condition
      Error in `qini_coef()`:
      ! Outcome column spend must be numeric or a two-level factor, not a logical vector.
      i Convert it with `factor()` (and choose the event with `event_level`) or with `as.numeric()`.

---

    Code
      four_levels <- dplyr::mutate(scored, spend = factor(rep(c("a", "b", "c", "d"),
      2)))
      qini_coef(four_levels, truth = spend, estimate = .pred_cate, treatment = emailed)
    Condition
      Error in `qini_coef()`:
      ! A factor outcome must have exactly two levels, but spend has 4.

---

    Code
      qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        event_level = "third")
    Condition
      Error in `qini_coef()`:
      ! `event_level` must be one of "first" or "second", not "third".

# the treatment is checked as in fit()

    Code
      zero_two <- dplyr::mutate(scored, emailed = 2 * emailed)
      qini_coef(zero_two, truth = spend, estimate = .pred_cate, treatment = emailed)
    Condition
      Error in `qini_coef()`:
      ! Numeric treatment column emailed must contain only 0 and 1.

---

    Code
      yes_no <- dplyr::mutate(scored, emailed = ifelse(emailed == 1, "yes", "no"))
      qini_coef(yes_no, truth = spend, estimate = .pred_cate, treatment = emailed)
    Condition
      Error in `qini_coef()`:
      ! `treated_level` is required for a factor or character treatment.
      i Which value of emailed means treated: "no" or "yes"?

---

    Code
      qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        treated_level = 1)
    Condition
      Error in `qini_coef()`:
      ! `treated_level` is only used for factor or character treatments.
      i For a 0/1 or TRUE/FALSE treatment, 1 or TRUE means treated.

---

    Code
      all_emailed <- dplyr::mutate(scored, emailed = 1)
      qini_coef(all_emailed, truth = spend, estimate = .pred_cate, treatment = emailed)
    Condition
      Error in `qini_coef()`:
      ! Treatment column emailed must contain both treated and control units.

# `case_weights` and `na_rm` are checked

    Code
      qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        case_weights = weight)
    Condition
      Error in `qini_coef()`:
      ! `case_weights` isn't supported yet.

---

    Code
      qini_coef_vec(scored$spend, scored$.pred_cate, scored$emailed, case_weights = rep(
        1, 8))
    Condition
      Error in `qini_coef_vec()`:
      ! `case_weights` isn't supported yet.

---

    Code
      qini_coef(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        na_rm = "yes")
    Condition
      Error in `qini_coef()`:
      ! `na_rm` must be `TRUE` or `FALSE`, not a string.

# the vector versions check that the lengths match

    Code
      qini_coef_vec(scored$spend, scored$.pred_cate[-1], scored$emailed)
    Condition
      Error in `qini_coef_vec()`:
      ! `truth`, `estimate`, and `treatment` must have the same length, not 8, 7, and 8.


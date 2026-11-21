# `bins` is checked

    Code
      cate_cal_table(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        bins = 0)
    Condition
      Error in `cate_cal_table()`:
      ! `bins` must be a single whole number, at least 1, not 0.

---

    Code
      cate_cal_table(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        bins = 2.5)
    Condition
      Error in `cate_cal_table()`:
      ! `bins` must be a single whole number, at least 1, not 2.5.


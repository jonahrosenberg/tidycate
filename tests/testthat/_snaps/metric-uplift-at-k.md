# a top group without both treatment groups gives NA, with a warning

    Code
      uplift <- uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        k = 0.1)
    Condition
      Warning:
      There was 1 warning in `dplyr::summarize()`.
      i In argument: `uplift_at_k_result(...)`.
      Caused by warning:
      ! The top 10% of units has no control units, so uplift at k is NA.
      i Try a larger `k`.

# `k` is checked

    Code
      uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        k = 0)
    Condition
      Error in `uplift_at_k()`:
      ! `k` must be a single number above 0 and at most 1, not 0.

---

    Code
      uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        k = 30)
    Condition
      Error in `uplift_at_k()`:
      ! `k` must be a single number above 0 and at most 1, not 30.

---

    Code
      uplift_at_k_vec(scored$spend, scored$.pred_cate, scored$emailed, k = "top")
    Condition
      Error in `uplift_at_k_vec()`:
      ! `k` must be a single number above 0 and at most 1, not "top".

# uplift_at_k()'s standard-error arguments are checked

    Code
      uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        std_error = "yes")
    Condition
      Error in `uplift_at_k()`:
      ! `std_error` must be `TRUE` or `FALSE`, not a string.

---

    Code
      uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        std_error = TRUE, level = 1)
    Condition
      Error in `uplift_at_k()`:
      ! `level` must be a single number between 0 and 1, such as 0.95, not 1.

---

    Code
      uplift_at_k_vec(scored$spend, scored$.pred_cate, scored$emailed, std_error = TRUE)
    Condition
      Error in `uplift_at_k_vec()`:
      ! `uplift_at_k_vec()` returns a single number, so it has no standard error.
      i Use `uplift_at_k()` with `std_error = TRUE`, which returns a tibble.


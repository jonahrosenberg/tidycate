# a top group without both treatment groups gives NA, with a warning

    Code
      uplift <- uplift_at_k(scored, truth = spend, estimate = .pred_cate, treatment = emailed,
        k = 0.1)
    Condition
      Warning:
      There was 1 warning in `dplyr::summarize()`.
      i In argument: `.estimate = uplift_at_k_value(...)`.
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


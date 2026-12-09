# the effect plots' inputs are checked

    Code
      plot_effect_hist(scored, estimate = model)
    Condition
      Error in `plot_effect_hist()`:
      ! Estimate column model must be numeric, not a character vector.

---

    Code
      plot_effect_hist(scored, bins = 0)
    Condition
      Error in `plot_effect_hist()`:
      ! `bins` must be a single whole number, at least 1, not 0.

---

    Code
      plot_effect_by(scored)
    Condition
      Error in `plot_effect_by()`:
      ! `feature` is required.

---

    Code
      dated <- dplyr::mutate(scored, day = as.Date("2026-12-01") + recency)
      plot_effect_by(dated, day)
    Condition
      Error in `plot_effect_by()`:
      ! `feature` must be numeric, a factor, character, or logical, not a <Date> object.


# autoplot()'s arguments are checked

    Code
      autoplot(curve, type = "lift")
    Condition
      Error in `autoplot()`:
      ! `type` must be one of "qini" or "average", not "lift".

---

    Code
      autoplot(curve, ntiles = 0)
    Condition
      Error in `autoplot()`:
      ! `ntiles` must be `NULL` or a whole number, at least 1.

---

    Code
      autoplot(curve, points = "yes")
    Condition
      Error in `autoplot()`:
      ! `points` must be `TRUE` or `FALSE`, not a string.

---

    Code
      autoplot(curve, k = 2)
    Condition
      Error in `autoplot()`:
      ! `k` must be `NULL` or a number above 0 and at most 1.

---

    Code
      autoplot(curve, shares = c(0.5, 0.1))
    Condition
      Error in `autoplot()`:
      ! `shares` must be two increasing numbers from 0 to 1, such as `c(0, 0.1)`.

---

    Code
      autoplot(curve, colour = "red")
    Condition
      Error in `autoplot()`:
      ! `...` must be empty.
      x Problematic argument:
      * colour = "red"

---

    Code
      autoplot(curve, band = 1)
    Condition
      Error in `autoplot()`:
      ! `band` must be `TRUE` or `FALSE`, not a number.


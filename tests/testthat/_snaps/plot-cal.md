# bins without both groups are left out

    Code
      autoplot(single)
    Condition
      Error in `autoplot()`:
      ! No bin has both treated and control units, so there is nothing to plot.
      i Try fewer bins in `cate_cal_table()`.

# autoplot()'s arguments are checked

    Code
      autoplot(table, std_error = "yes")
    Condition
      Error in `autoplot()`:
      ! `std_error` must be `TRUE` or `FALSE`, not a string.

---

    Code
      autoplot(table, diagonal = NA)
    Condition
      Error in `autoplot()`:
      ! `diagonal` must be `TRUE` or `FALSE`, not `NA`.

---

    Code
      autoplot(table, band = "yes")
    Condition
      Error in `autoplot()`:
      ! `band` must be `TRUE` or `FALSE`, not a string.


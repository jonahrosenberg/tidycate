# plot_net_gain()'s inputs are checked

    Code
      plot_net_gain(scored, cost = 4)
    Condition
      Error in `plot_net_gain()`:
      ! `curve` must be a Qini curve, not a <grouped_df> object.
      i Make one with `qini_curve()`.

---

    Code
      plot_net_gain(curve)
    Condition
      Error in `plot_net_gain()`:
      ! `cost` must be a single number, at least 0: the cost of treating one unit.

---

    Code
      plot_net_gain(curve, cost = -1)
    Condition
      Error in `plot_net_gain()`:
      ! `cost` must be a single number, at least 0: the cost of treating one unit.


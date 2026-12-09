# plot_overlap() plots an X-learner's propensities for new data

    Code
      plot_overlap(fitted)
    Condition
      Error in `plot_overlap()`:
      ! An X-learner fit needs `new_data` to plot propensities.
      i Its propensity model was fit on all of its training data, so give it held-out data with the treatment column, such as a test set.

---

    Code
      plot_overlap(fitted, new_data = dplyr::select(test, -emailed))
    Condition
      Error in `plot_overlap()`:
      ! `new_data` needs the treatment column, emailed, to split the units by group.

# plot_overlap() explains when there's nothing to plot

    Code
      plot_overlap(known)
    Condition
      Error in `plot_overlap()`:
      ! This R-learner was fit with a known propensity (0.5), so there's no overlap to plot.
      i Every unit had the same chance of being treated.

---

    Code
      plot_overlap(x_known, new_data = toy)
    Condition
      Error in `plot_overlap()`:
      ! This X-learner was fit with a known propensity (0.5), so there's no overlap to plot.
      i Every unit had the same chance of being treated.

---

    Code
      plot_overlap(s_fit)
    Condition
      Error in `plot_overlap()`:
      ! The S-learner doesn't use a propensity, so there's no overlap to plot.

---

    Code
      plot_overlap(estimated, new_data = toy)
    Condition
      Error in `plot_overlap()`:
      ! This R-learner fit doesn't use `new_data`.
      i It plots the cross-fitted propensities of its training data, which the fit keeps.


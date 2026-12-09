# Shared by the plots. Every plot is a ggplot object, so users can change it
# with ggplot code (+ labs(), + theme_minimal(), + scale_colour_manual(), ...).
# With several models (data grouped by a model column), each model gets its
# own line, colored by default. The model is mapped for the whole plot, not
# inside each layer, so users can restyle it too, e.g.
# + aes(linetype = model, colour = NULL) for line types instead of colors.

# The data as a plain tibble, and the column that tells models apart: none
# for ungrouped data, the grouping column, or for several grouping columns, a
# new column joining their values with "_" (as yardstick's plots do)
model_column <- function(object) {
  groups <- dplyr::group_vars(object)
  data <- tibble::as_tibble(as.data.frame(object))
  if (length(groups) == 0) {
    return(list(data = data, name = NULL))
  }
  if (length(groups) == 1) {
    return(list(data = data, name = groups))
  }
  name <- paste(groups, collapse = "_")
  data[[name]] <- do.call(paste, c(unname(as.list(data[groups])), sep = "_"))
  list(data = data, name = name)
}

# x and y (column names), plus color and grouping by model when there are
# models, and the fill too for plots with a shaded band
plot_mapping <- function(x, y, model, colour = TRUE, fill = FALSE) {
  if (is.null(model)) {
    ggplot2::aes(x = .data[[x]], y = .data[[y]])
  } else if (!colour) {
    ggplot2::aes(x = .data[[x]], y = .data[[y]], group = .data[[model]])
  } else if (fill) {
    ggplot2::aes(x = .data[[x]], y = .data[[y]], colour = .data[[model]],
                 fill = .data[[model]], group = .data[[model]])
  } else {
    ggplot2::aes(x = .data[[x]], y = .data[[y]], colour = .data[[model]],
                 group = .data[[model]])
  }
}

# A shaded 95% band (1.96 standard errors) around `.y`, from a data frame
# with `.y` and its standard error `.se`. The band takes the plot's x, color
# (unused: no outline), fill, and grouping. Rows without a standard error are
# left out, so ggplot doesn't warn about them.
band_layer <- function(data) {
  ggplot2::geom_ribbon(
    data = data[!is.na(data$.se), ],
    mapping = ggplot2::aes(ymin = .data$.y - 1.96 * .data$.se,
                           ymax = .data$.y + 1.96 * .data$.se),
    alpha = 0.2, colour = NA
  )
}

# Run `f` on each model's rows (or on all rows, without models) and bind the
# results
by_model <- function(data, model, f) {
  if (is.null(model)) {
    return(f(data))
  }
  pieces <- split(data, data[[model]])
  dplyr::bind_rows(lapply(pieces, f))
}

percent_labels <- function(x) paste0(100 * x, "%")

# The curve's points at every 1/ntiles of the units: for each n-tile, the
# first point at or past it (the same top group uplift_at_k() uses for k =
# that share, ties included), so a point's share can be slightly above its
# n-tile (e.g., 0.10009 for 10% of 10,001 units). Each point keeps its n-tile
# (.ntile_share), so a range of shares such as c(0, 0.1) keeps the 10% point.
# The tolerance absorbs rounding in seq() (0.1 * 3 isn't exactly 0.3).
ntile_points <- function(curve, ntiles, model) {
  targets <- seq(0, 1, length.out = ntiles + 1)
  by_model(curve, model, function(points) {
    first_past <- vapply(targets, function(target) {
      which(points$.share >= target - 1e-9)[1]
    }, integer(1))
    found <- !is.na(first_past) & !duplicated(first_past)
    out <- points[first_past[found], ]
    out$.ntile_share <- targets[found]
    out
  })
}

check_flag <- function(x, arg, call = caller_env()) {
  if (!is_bool(x)) {
    cli::cli_abort(
      "{.arg {arg}} must be {.code TRUE} or {.code FALSE}, not {.obj_type_friendly {x}}.",
      call = call
    )
  }
}

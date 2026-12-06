#' @keywords internal
"_PACKAGE"

## usethis namespace: start
#' @import rlang
#' @importFrom stats predict
#' @importFrom utils globalVariables
#' @importFrom yardstick new_numeric_metric
## usethis namespace: end
NULL

# The plots' default `estimate = .pred_cate` is a column name, not a variable
utils::globalVariables(".pred_cate")

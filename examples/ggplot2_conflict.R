# run in a fresh session with rscript --vanilla examples/ggplot2_conflict.r
cat("R:", as.character(getRversion()), "\n")
for (pkg in c("animint2", "ggplot2")) {
  if (!requireNamespace(pkg, quietly = TRUE)) stop("Install ", pkg, " first.")
  cat(pkg, as.character(packageVersion(pkg)), "\n")
}
suppressPackageStartupMessages(library(animint2))
suppressPackageStartupMessages(library(ggplot2))
cat("Attached in order: animint2, ggplot2\n")
cat("ggplot found in:", paste(find("ggplot"), collapse = ", "), "\n")

points <- data.frame(x = 1:2, y = 1:2)
# ggplot2 masks the unqualified animint2 functions and ignores clickselects
plot <- withCallingHandlers(
  ggplot(points, aes(x, y)) + geom_point(clickSelects = "x"),
  warning = function(w) {
    cat("Warning:", conditionMessage(w), "\n")
    invokeRestart("muffleWarning")
  }
)

# the ggplot2 4.0.5 plot and animint2 layer use incompatible plot internals
# the observed error can change with package versions
tryCatch({
  ggplot2::ggplot(points, ggplot2::aes(x, y)) + animint2::geom_point(clickSelects = "x")
  cat("Mixed plot was accepted by these package versions.\n")
}, error = function(e) cat("Error:", conditionMessage(e), "\n"))
cat("Restart R and attach only animint2 for interactive plots.\n")

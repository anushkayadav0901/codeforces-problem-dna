# minimal animint2 selector compilation experiment. run with rscript.
# each build uses a fresh temporary directory and opens no browser.
suppressPackageStartupMessages(library(animint2))
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("Install jsonlite.")
d <- data.frame(topic = c("dp", "greedy"), rating = c(1600, 900))
d$topic_rating <- paste(d$topic, d$rating, sep = " | ")
base <- ggplot(d, aes(x = rating, y = topic))
plots <- list(
  vector = base + geom_tile(clickSelects = c("topic", "rating")),
  named = base + geom_tile(clickSelects = c(topic = "topic", rating = "rating")),
  composite = base + geom_tile(clickSelects = "topic_rating")
)
for (name in names(plots)) {
  path <- tempfile(paste0("selector-", name, "-"))
  animint2::animint2dir(animint(plot = plots[[name]]), out.dir = path, open.browser = FALSE)
  spec <- jsonlite::fromJSON(file.path(path, "plot.json"), simplifyVector = FALSE)
  cat("\n", name, "with animint2", as.character(packageVersion("animint2")), "\n")
  cat("Selector names:", paste(names(spec$selectors), collapse = ", "), "\n")
  cat("Geom clickSelects aesthetic:", spec$geoms[[1]]$aes$clickSelects, "\n")
  cat("Temporary output:", path, "\n")
}

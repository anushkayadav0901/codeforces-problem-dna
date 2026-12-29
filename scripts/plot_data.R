# read and check the tables shared by the static and interactive plots
load_plot_data <- function() {
  for (pkg in c("animint2", "data.table")) {
    if (!requireNamespace(pkg, quietly = TRUE)) stop("Install ", pkg, " first.", call. = FALSE)
  }
  if ("package:ggplot2" %in% search()) {
    stop("Use a fresh R session without attaching ggplot2.", call. = FALSE)
  }
  suppressPackageStartupMessages(library(animint2))
  suppressPackageStartupMessages(library(data.table))

  fields <- list(
    problems_clean = c("problem_id", "name", "rating", "solver_count", "original_tags", "n_tags", "problem_url"),
    problem_tags = c("problem_id", "rating", "tag"),
    topic_prevalence = c("rating", "tag", "n_problems", "total_rated_problems", "percentage"),
    topic_cooccurrence = c("rating", "focal_topic", "secondary_topic", "n_both", "n_focal", "conditional_pct")
  )
  tables <- lapply(names(fields), function(name) {
    path <- file.path("data", "processed", paste0(name, ".rds"))
    if (!file.exists(path)) stop("Missing ", path, ". Run main.R first.", call. = FALSE)
    table <- as.data.table(readRDS(path))
    missing <- setdiff(fields[[name]], names(table))
    if (length(missing)) stop(name, " lacks: ", paste(missing, collapse = ", "), call. = FALSE)
    table
  })
  names(tables) <- names(fields)
  master <- tables$problems_clean
  tags <- tables$problem_tags
  prevalence <- tables$topic_prevalence
  co <- tables$topic_cooccurrence
  if (anyDuplicated(master$problem_id) || anyDuplicated(tags[, .(problem_id, tag)]) ||
      anyDuplicated(prevalence[, .(rating, tag)]) ||
      anyDuplicated(co[, .(rating, focal_topic, secondary_topic)])) {
    stop("Duplicate input keys. Rebuild the processed data.", call. = FALSE)
  }
  if (!nrow(prevalence) || any(!is.finite(prevalence$percentage) |
      prevalence$percentage < 0 | prevalence$percentage > 100 |
      prevalence$total_rated_problems <= 0) ||
      !isTRUE(all.equal(prevalence$percentage,
                        100 * prevalence$n_problems / prevalence$total_rated_problems))) {
    stop("Invalid prevalence values. Rebuild the processed data.", call. = FALSE)
  }
  positive <- co$n_focal > 0
  if (any(is.na(co$conditional_pct) != !positive) ||
      any(co$n_both < 0 | co$n_both > co$n_focal) ||
      !isTRUE(all.equal(co$conditional_pct[positive],
                        100 * co$n_both[positive] / co$n_focal[positive]))) {
    stop("Invalid conditional values. Rebuild the processed data.", call. = FALSE)
  }
  tables
}

# prefer the familiar example, or choose the largest available cell
choose_plot_selection <- function(prevalence, selected_topic = NULL, selected_rating = NULL) {
  if (xor(is.null(selected_topic), is.null(selected_rating))) stop("Provide both topic and rating.", call. = FALSE)
  if (is.null(selected_topic)) {
    preferred <- prevalence[tag == "dp" & rating == 1600 & n_problems > 0]
    if (nrow(preferred)) return(list(topic = "dp", rating = 1600))
    available <- copy(prevalence[n_problems > 0])
    if (!nrow(available)) stop("No positive prevalence cells available.", call. = FALSE)
    setorder(available, -n_problems, rating, tag)
    return(list(topic = available$tag[1L], rating = available$rating[1L]))
  }
  if (!nrow(prevalence[tag == selected_topic & rating == selected_rating & n_problems > 0])) {
    stop("The requested topic and rating have no focal problems.", call. = FALSE)
  }
  list(topic = selected_topic, rating = selected_rating)
}

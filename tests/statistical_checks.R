# compare the processed tables with the original snapshot
source(file.path("scripts", "plot_data.R"))
tables <- load_plot_data()
raw <- jsonlite::fromJSON(file.path("data", "raw", "problemset.json"), simplifyVector = FALSE)
stopifnot(identical(raw$status, "OK"))
problems <- raw$result$problems
stats <- raw$result$problemStatistics
key <- function(row) paste(row$contestId, row$index, sep = ":")
ids <- vapply(problems, key, character(1))
stat_ids <- vapply(stats, key, character(1))
master <- tables$problems_clean
stopifnot(!anyDuplicated(ids), !anyDuplicated(stat_ids), setequal(ids, stat_ids),
          setequal(ids, master$problem_id))
rows <- match(master$problem_id, ids)
stat_rows <- match(master$problem_id, stat_ids)
ratings <- vapply(problems, function(p) if (is.null(p$rating)) NA_real_ else p$rating, numeric(1))
solvers <- vapply(stats, function(p) if (is.null(p$solvedCount)) NA_real_ else p$solvedCount, numeric(1))
stopifnot(isTRUE(all.equal(master$rating, ratings[rows])),
          isTRUE(all.equal(master$solver_count, solvers[stat_rows])))

# count distinct tags directly from each raw problem
raw_tags <- lapply(problems, function(p) unique(as.character(unlist(p$tags, use.names = FALSE))))
stopifnot(all(master$n_tags == lengths(raw_tags)[rows]))
topics <- sort(unique(unlist(raw_tags, use.names = FALSE)))
ratings_present <- sort(unique(ratings[!is.na(ratings)]))
prevalence <- tables$topic_prevalence
co <- tables$topic_cooccurrence
stopifnot(nrow(prevalence) == length(topics) * length(ratings_present),
          nrow(co) == length(topics) * (length(topics) - 1) * length(ratings_present))
for (r in ratings_present) {
  at_rating <- which(!is.na(ratings) & ratings == r)
  incidence <- matrix(0L, nrow = length(at_rating), ncol = length(topics))
  for (i in seq_along(at_rating)) {
    incidence[i, match(raw_tags[[at_rating[i]]], topics)] <- 1L
  }
  counts <- colSums(incidence)
  joints <- crossprod(incidence)
  pv <- prevalence[rating == r]
  pairs <- co[rating == r]
  stopifnot(all(pv$total_rated_problems == length(at_rating)),
            all(pv$n_problems == counts[match(pv$tag, topics)]),
            all(pairs$n_focal == counts[match(pairs$focal_topic, topics)]),
            all(pairs$n_both == joints[cbind(match(pairs$focal_topic, topics),
                                              match(pairs$secondary_topic, topics))]))
}

# check the fallback without changing the saved tables
fallback <- choose_plot_selection(prevalence[tag != "dp"])
stopifnot(fallback$topic != "dp", nrow(prevalence[tag == fallback$topic &
                                                rating == fallback$rating & n_problems > 0]) == 1L)
cat("Raw snapshot, aggregate and fallback checks passed.\n")

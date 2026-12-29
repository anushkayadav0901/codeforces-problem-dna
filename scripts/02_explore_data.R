## inspect the saved snapshot without making network requests.
## outputs are written to data/derived/ for later preparation work.

explore_data <- function() {
  for (pkg in c("jsonlite", "data.table")) {
    if (!requireNamespace(pkg, quietly = TRUE)) stop("Install ", pkg, " first.", call. = FALSE)
  }
  path <- file.path("data", "raw", "problemset.json")
  if (!file.exists(path)) stop("Snapshot missing. Run scripts/01_collect_data.R first.", call. = FALSE)
  x <- tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE),
                error = function(e) stop("Cannot read snapshot: ", conditionMessage(e), call. = FALSE))
  if (!is.list(x) || !identical(x$status, "OK") || !is.list(x$result) ||
      !is.list(x$result$problems) || !length(x$result$problems) ||
      !is.list(x$result$problemStatistics)) {
    stop("Snapshot does not contain a valid Codeforces problemset response.", call. = FALSE)
  }
  problems <- x$result$problems
  stats <- x$result$problemStatistics
  is_record <- function(v) is.list(v) && !is.null(names(v))
  if (!is.null(names(problems)) || !is.null(names(stats)) ||
      !all(vapply(problems, is_record, logical(1))) ||
      !all(vapply(stats, is_record, logical(1)))) stop("Invalid record structure.", call. = FALSE)

  # extract only scalar values of the expected type; count malformed values below.
  number <- function(z, field) {
    v <- z[[field]]
    if (is.numeric(v) && length(v) == 1L && is.finite(v)) as.numeric(v) else NA_real_
  }
  string <- function(z, field) {
    v <- z[[field]]
    if (is.character(v) && length(v) == 1L && !is.na(v)) v else NA_character_
  }
  nums <- function(records, field) vapply(records, number, numeric(1), field = field)
  strs <- function(records, field) vapply(records, string, character(1), field = field)
  contest <- nums(problems, "contestId")
  index <- strs(problems, "index")
  rating <- nums(problems, "rating")
  stat_contest <- nums(stats, "contestId")
  stat_index <- strs(stats, "index")
  key <- function(contest_id, problem_index) {
    out <- rep(NA_character_, length(contest_id))
    valid <- !is.na(contest_id) & !is.na(problem_index) & nzchar(problem_index)
    out[valid] <- paste(contest_id[valid], problem_index[valid], sep = ":")
    out
  }
  problem_key <- key(contest, index)
  stat_key <- key(stat_contest, stat_index)
  # match() selects the first statistics row if a key is duplicated. report duplicates.
  matched <- match(problem_key, stat_key)
  matched[is.na(problem_key)] <- NA_integer_
  solved <- nums(stats, "solvedCount")[matched]

  # tags are json arrays. preserve repeated tags when counting occurrences.
  malformed_tags <- vapply(problems, function(p) {
    t <- p$tags
    !is.null(t) && (!is.list(t) || !is.null(names(t)) || !all(vapply(t, function(v)
      is.character(v) && length(v) == 1L && !is.na(v), logical(1))))
  }, logical(1))
  tags <- lapply(problems, function(p) {
    t <- p$tags
    if (!is.list(t) || !is.null(names(t))) return(character())
    valid <- vapply(t, function(v) is.character(v) && length(v) == 1L && !is.na(v), logical(1))
    unlist(t[valid], use.names = FALSE)
  })
  tag_counts <- lengths(tags)
  all_tags <- unlist(tags, use.names = FALSE)
  tag_freq <- sort(table(all_tags), decreasing = TRUE)
  rating_freq <- table(rating, useNA = "ifany")
  ratings_out <- data.table::data.table(rating = names(rating_freq), count = as.integer(rating_freq))
  tags_out <- data.table::data.table(tag = as.character(names(tag_freq)), count = as.integer(tag_freq))

  # json field types describe observed values, including null and absent fields.
  json_type <- function(v) {
    if (is.null(v)) return("null")
    if (is.list(v)) return(if (is.null(names(v))) "array" else "object")
    if (is.character(v)) return("string")
    if (is.logical(v)) return("boolean")
    if (is.numeric(v)) return("number")
    typeof(v)
  }
  field_summary <- function(records) {
    fields <- sort(unique(unlist(lapply(records, names), use.names = FALSE)))
    lapply(fields, function(f) {
      types <- vapply(records, function(r) {
        if (!f %in% names(r)) "absent" else json_type(r[[f]])
      }, character(1))
      paste0("  ", f, " [", paste(names(table(types)), as.integer(table(types)),
                                  sep = "=", collapse = ", "), "]")
    })
  }
  duplicate_rows <- function(k) sum(duplicated(k[!is.na(k)]))
  malformed_ratings <- sum(vapply(problems, function(p) {
    !is.null(p$rating) && is.na(number(p, "rating"))
  }, logical(1)))
  metadata <- file.path("data", "raw", "collection.json")
  collected <- "Unknown (metadata unavailable)"
  if (file.exists(metadata)) {
    m <- tryCatch(jsonlite::fromJSON(metadata), error = function(e) {
      warning("Cannot read collection metadata: ", conditionMessage(e))
      NULL
    })
    if (is.list(m) && is.character(m$collected_at_utc) &&
        length(m$collected_at_utc) == 1L) collected <- m$collected_at_utc
  }
  report <- capture.output({
    cat("Codeforces Problem DNA - snapshot inspection\n")
    cat("Collection time (UTC):", collected, "\n")
    cat("Problem rows:", length(problems), "\n")
    cat("Problem fields:", length(unique(unlist(lapply(problems, names), use.names = FALSE))), "\n")
    cat("Problem dimensions (rows x observed fields):", length(problems), "x",
        length(unique(unlist(lapply(problems, names), use.names = FALSE))), "\n")
    cat("\nProblem field types and record counts\n")
    cat(unlist(field_summary(problems)), sep = "\n")
    cat("\n\nMissing ratings:", sum(is.na(rating)), "\n")
    cat("Unique ratings:", paste(sort(unique(rating[!is.na(rating)])), collapse = ", "), "\n")
    cat("\nRating frequency (NA includes missing or malformed)\n")
    print(ratings_out)
    cat("\nUnique tags:", length(tag_freq), "\n")
    cat("Tag frequency (occurrences)\n")
    print(tags_out, nrows = nrow(tags_out))
    cat("\nProblems with multiple tags:", sum(tag_counts > 1L), "\n")
    cat("Problems with no observed tags:", sum(tag_counts == 0L), "\n")
    cat("\nProblemStatistics rows:", length(stats), "\n")
    cat("ProblemStatistics field types and record counts\n")
    cat(unlist(field_summary(stats)), sep = "\n")
    cat("\nProblems with matched statistics:", sum(!is.na(matched)), "\n")
    cat("Problems with available solver counts:", sum(!is.na(solved)), "\n")
    cat("Problems without available solver counts:", sum(is.na(solved)), "\n")
    cat("\nData quality checks\n")
    cat("Problems missing contestId/index:", sum(is.na(problem_key)), "\n")
    cat("Duplicate problem identifier rows:", duplicate_rows(problem_key), "\n")
    cat("Statistics missing contestId/index:", sum(is.na(stat_key)), "\n")
    cat("Duplicate statistics identifier rows:", duplicate_rows(stat_key), "\n")
    cat("Statistics with no matching problem:", sum(!is.na(stat_key) & !stat_key %in% problem_key), "\n")
    cat("Malformed ratings:", malformed_ratings, "\n")
    cat("Malformed tag arrays or entries:", sum(malformed_tags), "\n")
    cat("Negative solver counts:", sum(solved < 0, na.rm = TRUE), "\n")
  })
  out_dir <- file.path("data", "derived")
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(out_dir)) stop("Cannot create derived data directory.", call. = FALSE)
  writeLines(report, file.path(out_dir, "exploration_report.txt"), useBytes = TRUE)
  data.table::fwrite(ratings_out, file.path(out_dir, "rating_frequency.csv"))
  data.table::fwrite(tags_out, file.path(out_dir, "tag_frequency.csv"))
  cat(report, sep = "\n")
  cat("\nReports saved in", out_dir, "\n")
  invisible(list(ratings = ratings_out, tags = tags_out, report = report))
}

if (sys.nframe() == 0L) explore_data()

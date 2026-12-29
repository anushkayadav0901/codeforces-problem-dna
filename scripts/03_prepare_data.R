# prepare phase 2 datasets from the saved snapshot. no network access is used.
prepare_data <- function() {
  for (pkg in c("jsonlite", "data.table")) {
    if (!requireNamespace(pkg, quietly = TRUE)) stop("Install ", pkg, " first.", call. = FALSE)
  }
  # data.table's grouping and assignment syntax is used throughout this function.
  suppressPackageStartupMessages(library(data.table))
  path <- file.path("data", "raw", "problemset.json")
  if (!file.exists(path)) stop("Run the collector first. Snapshot missing: ", path, call. = FALSE)
  x <- tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE),
                error = function(e) stop("Cannot read snapshot: ", conditionMessage(e), call. = FALSE))
  if (!is.list(x) || !identical(x$status, "OK") || !is.list(x$result)) {
    stop("Invalid Codeforces response envelope.", call. = FALSE)
  }
  problems <- x$result$problems
  statistics <- x$result$problemStatistics
  records <- function(v) {
    is.list(v) && is.null(names(v)) &&
      all(vapply(v, function(z) is.list(z) && !is.null(names(z)), logical(1)))
  }
  if (!records(problems) || !length(problems) || !records(statistics)) {
    stop("Expected nonempty problems and an array of statistics records.", call. = FALSE)
  }

  # reject malformed scalar values instead of silently coercing them.
  num <- function(record, field, optional = FALSE) {
    v <- record[[field]]
    if (is.null(v) && optional) return(NA_real_)
    if (!is.numeric(v) || length(v) != 1L || !is.finite(v)) {
      stop("Invalid numeric field: ", field, call. = FALSE)
    }
    as.numeric(v)
  }
  str <- function(record, field) {
    v <- record[[field]]
    if (!is.character(v) || length(v) != 1L || is.na(v) || !nzchar(v)) {
      stop("Invalid string field: ", field, call. = FALSE)
    }
    v
  }
  nums <- function(rows, field, optional = FALSE) {
    vapply(rows, num, numeric(1), field = field, optional = optional)
  }
  strs <- function(rows, field) vapply(rows, str, character(1), field = field)
  ids <- function(contest, index) {
    if (any(!is.finite(contest) | contest <= 0 | contest != floor(contest))) {
      stop("contestId must be a positive integer.", call. = FALSE)
    }
    paste(sprintf("%.0f", contest), index, sep = ":")
  }
  contest <- nums(problems, "contestId")
  index <- strs(problems, "index")
  problem_id <- ids(contest, index)
  stat_id <- ids(nums(statistics, "contestId"), strs(statistics, "index"))
  if (anyDuplicated(problem_id) || anyDuplicated(stat_id)) {
    stop("Duplicate problem or statistics identifiers; resolve before joining.", call. = FALSE)
  }
  # match() preserves the problem order and cannot multiply rows.
  matched <- match(problem_id, stat_id)
  if (anyNA(matched) || any(!stat_id %in% problem_id)) {
    stop("Problem/statistics join is incomplete. Inspect the snapshot before proceeding.", call. = FALSE)
  }
  rating <- nums(problems, "rating", optional = TRUE)
  if (any(!is.na(rating) & (rating <= 0 | rating != floor(rating)))) {
    stop("Ratings must be positive whole numbers or missing.", call. = FALSE)
  }
  solver_count <- nums(statistics, "solvedCount", optional = TRUE)[matched]
  if (any(!is.na(solver_count) & (solver_count < 0 | solver_count != floor(solver_count)))) {
    stop("Solver counts must be nonnegative whole numbers or missing.", call. = FALSE)
  }
  original_tags <- lapply(problems, function(p) {
    t <- p$tags
    if (!is.list(t) || !is.null(names(t)) ||
        !all(vapply(t, function(v) is.character(v) && length(v) == 1L &&
                    !is.na(v) && nzchar(v), logical(1)))) {
      stop("Each tags field must be an array of nonempty strings.", call. = FALSE)
    }
    as.character(unlist(t, use.names = FALSE))
  })
  distinct_tags <- lapply(original_tags, unique)
  # codeforces contest urls require a numeric contest id and an alphanumeric index.
  url <- rep(NA_character_, length(index))
  url_ok <- grepl("^[A-Za-z0-9]+$", index)
  url[url_ok] <- paste0("https://codeforces.com/contest/", sprintf("%.0f", contest[url_ok]),
                        "/problem/", index[url_ok])
  problems_clean <- data.table(
    problem_id = problem_id, contestId = contest, index = index,
    name = strs(problems, "name"), rating = rating, solver_count = solver_count,
    original_tags = original_tags, n_tags = lengths(distinct_tags), problem_url = url
  )

  # expand distinct tags only. empty tag arrays contribute no rows.
  tag_rows <- data.table(problem_id = rep(problem_id, lengths(distinct_tags)),
                         tag = as.character(unlist(distinct_tags, use.names = FALSE)))
  problem_tags <- merge(tag_rows, problems_clean[, .(problem_id, name, rating, solver_count, problem_url)],
                        by = "problem_id", sort = FALSE)
  setcolorder(problem_tags, c("problem_id", "name", "rating", "tag", "solver_count", "problem_url"))
  setorder(problem_tags, problem_id, tag)
  topics <- sort(unique(problem_tags$tag), method = "radix")
  ratings <- sort(unique(problems_clean$rating[!is.na(problems_clean$rating)]))
  if (!length(topics) || !length(ratings)) stop("At least one topic and rating are required.", call. = FALSE)

  # denominators come from the master, including rated problems with no tags.
  totals <- problems_clean[!is.na(rating), .(total_rated_problems = uniqueN(problem_id)), by = rating]
  rated_tags <- problem_tags[!is.na(rating)]
  observed <- rated_tags[, .(n_problems = uniqueN(problem_id)), by = .(rating, tag)]
  prevalence <- merge(CJ(rating = ratings, tag = topics), observed,
                      by = c("rating", "tag"), all.x = TRUE)
  prevalence[is.na(n_problems), n_problems := 0L]
  prevalence <- merge(prevalence, totals, by = "rating")
  prevalence[, percentage := 100 * n_problems / total_rated_problems]
  setorder(prevalence, rating, tag)

  # ordered pairs make p(secondary | focal) directly available to a selector.
  left <- rated_tags[, .(problem_id, rating, focal_topic = tag)]
  right <- rated_tags[, .(problem_id, secondary_topic = tag)]
  pairs <- merge(left, right, by = "problem_id", allow.cartesian = TRUE)
  joint <- pairs[focal_topic != secondary_topic,
                 .(n_both = uniqueN(problem_id)), by = .(rating, focal_topic, secondary_topic)]
  grid <- CJ(rating = ratings, focal_topic = topics, secondary_topic = topics)[focal_topic != secondary_topic]
  cooccurrence <- merge(grid, joint, by = c("rating", "focal_topic", "secondary_topic"), all.x = TRUE)
  cooccurrence[is.na(n_both), n_both := 0L]
  marginal <- prevalence[, .(rating, focal_topic = tag, n_focal = n_problems)]
  cooccurrence <- merge(cooccurrence, marginal, by = c("rating", "focal_topic"))
  cooccurrence[, conditional_pct := NA_real_]
  cooccurrence[n_focal > 0L, conditional_pct := 100 * n_both / n_focal]
  setorder(cooccurrence, rating, focal_topic, secondary_topic)

  # validate before writing any outputs. independent binary incidence matrices
  # check the full set of marginal and joint counts against the master.
  checks <- data.table(check = character(), passed = logical())
  check <- function(label, ok) {
    ok <- isTRUE(ok)
    checks <<- rbind(checks, data.table(check = label, passed = ok))
    if (!ok) stop("Phase 2 validation failed: ", label, call. = FALSE)
  }
  check("Master row count equals source", nrow(problems_clean) == length(problems))
  check("Master identifiers unique", !anyDuplicated(problems_clean$problem_id))
  check("Missing ratings preserved", sum(is.na(problems_clean$rating)) ==
          sum(vapply(problems, function(p) is.null(p$rating), logical(1))))
  check("Complete one-to-one statistics join", length(matched) == length(stat_id) &&
          !anyNA(matched) && !anyDuplicated(matched))
  check("Unique problem-tag pairs", !anyDuplicated(problem_tags[, .(problem_id, tag)]))
  check("Tag expansion matches distinct counts", nrow(problem_tags) == sum(problems_clean$n_tags))
  check("Unrated problems excluded from aggregates",
        identical(sort(unique(prevalence$rating)), ratings) &&
          all(cooccurrence$rating %in% ratings))
  check("Prevalence percentages in range", all(is.finite(prevalence$percentage) &
                                                  prevalence$percentage >= 0 & prevalence$percentage <= 100))
  check("Prevalence percentages use rated-problem denominators",
        isTRUE(all.equal(prevalence$percentage,
                         100 * prevalence$n_problems / prevalence$total_rated_problems)))
  check("Conditional percentages defined only for positive marginals",
        all(is.na(cooccurrence$conditional_pct) == (cooccurrence$n_focal == 0L)))
  check("Conditional percentages in range", all(is.na(cooccurrence$conditional_pct) |
          (cooccurrence$conditional_pct >= 0 & cooccurrence$conditional_pct <= 100)))
  positive <- cooccurrence$n_focal > 0L
  check("Conditional percentages use focal counts",
        isTRUE(all.equal(cooccurrence$conditional_pct[positive],
                         100 * cooccurrence$n_both[positive] / cooccurrence$n_focal[positive])))
  check("Joint counts bounded by focal counts",
        all(cooccurrence$n_both >= 0 & cooccurrence$n_both <= cooccurrence$n_focal))
  check("Self-pairs excluded", all(cooccurrence$focal_topic != cooccurrence$secondary_topic))
  check("URL applicability and format",
        all(is.na(problems_clean$problem_url) == !url_ok) &&
          all(problems_clean$problem_url[url_ok] ==
                paste0("https://codeforces.com/contest/", sprintf("%.0f", contest[url_ok]),
                       "/problem/", index[url_ok])))
  counts_ok <- TRUE
  for (r in ratings) {
    ids_at_rating <- problems_clean[rating == r, problem_id]
    rt <- rated_tags[rating == r]
    incidence <- matrix(0L, nrow = length(ids_at_rating), ncol = length(topics))
    if (nrow(rt)) {
      incidence[cbind(match(rt$problem_id, ids_at_rating), match(rt$tag, topics))] <- 1L
    }
    pv <- prevalence[rating == r]
    co <- cooccurrence[rating == r]
    joint_matrix <- crossprod(incidence)
    counts_ok <- counts_ok &&
      nrow(pv) == length(topics) &&
      all(pv$total_rated_problems == length(ids_at_rating)) &&
      all(pv$n_problems == colSums(incidence)[match(pv$tag, topics)]) &&
      nrow(co) == length(topics) * (length(topics) - 1L) &&
      all(co$n_focal == colSums(incidence)[match(co$focal_topic, topics)]) &&
      all(co$n_both == joint_matrix[cbind(match(co$focal_topic, topics),
                                          match(co$secondary_topic, topics))])
  }
  check("Denominators, marginals and joints match independent incidence counts", counts_ok)

  out <- file.path("data", "processed")
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(out)) stop("Cannot create processed directory.", call. = FALSE)
  datasets <- list(problems_clean = problems_clean, problem_tags = problem_tags,
                   topic_prevalence = prevalence, topic_cooccurrence = cooccurrence)
  for (nm in names(datasets)) {
    saveRDS(datasets[[nm]], file.path(out, paste0(nm, ".rds")), version = 3)
    csv <- copy(datasets[[nm]])
    if (nm == "problems_clean") {
      csv[, original_tags_json := vapply(original_tags, function(t)
        as.character(jsonlite::toJSON(t, auto_unbox = FALSE)), character(1))]
      csv[, original_tags := NULL]
    }
    fwrite(csv, file.path(out, paste0(nm, ".csv")), na = "")
  }
  writeLines(capture.output(print(checks)), file.path(out, "validation.txt"))
  cat("Phase 2 validated and saved to", out, "\n")
  for (nm in names(datasets)) {
    cat(nm, nrow(datasets[[nm]]), "rows x", ncol(datasets[[nm]]), "columns\n")
  }
  invisible(datasets)
}

if (sys.nframe() == 0L) prepare_data()

## run from the project root, or source through main.r.
## a validated local snapshot is reused unless --refresh is supplied.

collect_data <- function(refresh = FALSE) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("Install jsonlite before collecting data.", call. = FALSE)
  }
  url <- "https://codeforces.com/api/problemset.problems"
  raw_dir <- file.path("data", "raw")
  dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(raw_dir)) stop("Cannot create raw data directory.", call. = FALSE)
  snapshot <- file.path(raw_dir, "problemset.json")
  metadata <- file.path(raw_dir, "collection.json")

  # validate both the api envelope and the arrays needed by the explorer.
  validate <- function(path) {
    x <- tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE),
                  error = function(e) stop("Invalid JSON: ", conditionMessage(e), call. = FALSE))
    if (!is.list(x) || !identical(x$status, "OK")) {
      detail <- if (is.list(x) && is.character(x$comment)) x$comment else "missing or non-OK status"
      stop("Codeforces API response: ", detail, call. = FALSE)
    }
    is_array <- function(v) is.list(v) && is.null(names(v))
    is_record <- function(v) is.list(v) && !is.null(names(v))
    if (!is.list(x$result) || !is_array(x$result$problems) ||
        !is_array(x$result$problemStatistics) || !length(x$result$problems)) {
      stop("Response lacks a nonempty problems array or problemStatistics array.", call. = FALSE)
    }
    if (!all(vapply(x$result$problems, is_record, logical(1))) ||
        !all(vapply(x$result$problemStatistics, is_record, logical(1)))) {
      stop("Problem and statistics arrays must contain records.", call. = FALSE)
    }
    invisible(TRUE)
  }

  if (file.exists(snapshot) && !refresh) {
    validate(snapshot)
    message("Using cached snapshot: ", snapshot)
    if (!file.exists(metadata)) warning("Collection metadata is missing; original collection date is unknown.")
    return(invisible(snapshot))
  }

  # download to a temporary file so a failed request cannot replace the cache.
  tmp <- tempfile(pattern = "cf-", tmpdir = raw_dir, fileext = ".json")
  on.exit(unlink(tmp), add = TRUE)
  old_timeout <- getOption("timeout")
  options(timeout = max(120, old_timeout))
  on.exit(options(timeout = old_timeout), add = TRUE)
  status <- tryCatch(utils::download.file(url, tmp, method = "libcurl", mode = "wb", quiet = TRUE),
                     error = function(e) stop("Download failed: ", conditionMessage(e), call. = FALSE))
  if (!identical(status, 0L) && !identical(status, 0)) stop("Download failed with status ", status, call. = FALSE)
  validate(tmp)
  collected <- format(Sys.time(), tz = "UTC", format = "%Y-%m-%dT%H:%M:%SZ")
  if (!file.copy(tmp, snapshot, overwrite = TRUE)) stop("Cannot save snapshot.", call. = FALSE)
  # the timestamp describes the successful download, in utc.
  jsonlite::write_json(list(source = url, collected_at_utc = collected), metadata,
                       auto_unbox = TRUE, pretty = TRUE)
  message("Saved ", snapshot, " (", collected, ")")
  invisible(snapshot)
}

# direct rscript execution runs collection; source() only defines the function.
if (sys.nframe() == 0L) collect_data("--refresh" %in% commandArgs(trailingOnly = TRUE))

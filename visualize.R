# compile the interactive visualization from processed data
args <- commandArgs(trailingOnly = TRUE)
file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
if (length(file_arg)) {
  setwd(dirname(normalizePath(sub("^--file=", "", file_arg[[1L]]), mustWork = TRUE)))
}
source_arg <- grep("^--source=", args, value = TRUE)
source_url <- if (length(source_arg)) sub("^--source=", "", source_arg[[1L]]) else
  Sys.getenv("PROBLEM_DNA_SOURCE_URL", unset = "")
if (!nzchar(source_url)) source_url <- NULL
source(file.path("scripts", "05_interactive.R"))
compile_problem_dna(source_url)

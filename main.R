# run with rscript main.r [--refresh], or source from the project root in rstudio.
args <- commandArgs(trailingOnly = TRUE)
file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
if (length(file_arg)) {
  # resolve relative paths from the directory containing this entry point.
  script <- sub("^--file=", "", file_arg[[1L]])
  setwd(dirname(normalizePath(script, mustWork = TRUE)))
}
if (!file.exists(file.path("scripts", "01_collect_data.R"))) {
  stop("Open the project root as the working directory before sourcing main.R.", call. = FALSE)
}
source(file.path("scripts", "01_collect_data.R"))
source(file.path("scripts", "02_explore_data.R"))
source(file.path("scripts", "03_prepare_data.R"))
source(file.path("scripts", "04_static_visualizations.R"))
source(file.path("scripts", "05_interactive.R"))
collect_data(refresh = "--refresh" %in% args)
explore_data()
prepare_data()
make_static_previews()
compile_problem_dna()

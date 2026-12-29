# serve the local animint build. run with rscript preview.r [--rebuild] [--no-browser].
args <- commandArgs(trailingOnly = TRUE)
file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
if (length(file_arg)) {
  setwd(dirname(normalizePath(sub("^--file=", "", file_arg[[1L]]), mustWork = TRUE)))
}
if (!file.exists(file.path("scripts", "05_interactive.R"))) {
  stop("Open the project root before sourcing preview.R.")
}
if (!requireNamespace("servr", quietly = TRUE)) stop("Install servr first.")
directory <- file.path("output", "animint-polished")
port_arg <- grep("^--port=", args, value = TRUE)
port <- if (length(port_arg)) suppressWarnings(as.integer(sub("^--port=", "", port_arg[[1L]]))) else getOption("problem_dna.port", 4321L)
if (is.na(port) || port < 1024L || port > 65535L) stop("Choose a port from 1024 to 65535.")
if ("--rebuild" %in% args || !file.exists(file.path(directory, "index.html"))) {
  source(file.path("scripts", "05_interactive.R"))
  compile_problem_dna()
}
# bind only to the local machine. stop the server with ctrl+c in the terminal
# or escape in the rstudio console.
servr::httd(dir = directory, host = "127.0.0.1", port = port,
            browser = !("--no-browser" %in% args), daemon = FALSE)

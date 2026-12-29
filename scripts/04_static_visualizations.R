# static phase 3 previews. run from the project root with rscript.
# animint2 supplies the plotting functions. do not attach ggplot2 in this session.
make_static_previews <- function(topic = NULL, selected_rating = NULL) {
  source(file.path("scripts", "plot_data.R"), local = TRUE)
  tables <- load_plot_data()
  master <- tables$problems_clean
  tags <- tables$problem_tags
  prevalence <- tables$topic_prevalence
  co <- tables$topic_cooccurrence
  selection <- choose_plot_selection(prevalence, topic, selected_rating)
  topic <- selection$topic
  selected_rating <- selection$rating

  selected <- co[rating == selected_rating & focal_topic == topic]
  if (!nrow(selected) || !any(selected$n_focal > 0)) {
    stop("The requested topic and rating have no focal problems.", call. = FALSE)
  }
  # use unique ids from the tag table as a filter, then take rows from the master.
  ids <- tags[ rating == selected_rating & tag == topic, unique(problem_id)]
  explorer <- copy(master[rating == selected_rating & problem_id %in% ids])
  if (nrow(explorer) != uniqueN(explorer$problem_id) ||
      nrow(explorer) != uniqueN(ids) || nrow(explorer) != unique(selected$n_focal)) {
    stop("Explorer IDs disagree with the co-occurrence denominator.", call. = FALSE)
  }
  if (any(explorer$solver_count < 0, na.rm = TRUE)) stop("Negative solver count.", call. = FALSE)
  # unknown solver counts are omitted from the plot, never converted to zero.
  missing_solvers <- sum(is.na(explorer$solver_count))
  points <- explorer[!is.na(solver_count)]
  if (!nrow(points)) stop("No solver counts available for the explorer.", call. = FALSE)
  points[, log_solvers := log10(1 + solver_count)]

  # rank topics by unique problems across ratings. administrative *special is
  # retained in the source tables and co-occurrence view, but omitted here.
  rank <- prevalence[, .(total = sum(n_problems)), by = tag]
  setorder(rank, -total, tag)
  common <- rank[!grepl("^\\*", tag), head(tag, 15)]
  heat <- copy(prevalence[tag %in% common])
  heat[, topic_axis := factor(tag, levels = rev(common))]
  heat[, rating_axis := factor(rating, levels = sort(unique(prevalence$rating)))]
  bars <- copy(selected[!is.na(conditional_pct)])
  setorder(bars, conditional_pct, secondary_topic)
  bars[, topic_axis := factor(secondary_topic, levels = secondary_topic)]
  bars[, pct_label := sprintf("%.1f%%", conditional_pct)]
  bars[, label_position := conditional_pct + max(0.3, max(conditional_pct) * 0.012)]

  teal <- "#007C78"
  slate <- "#405D78"
  style <- theme_bw(base_size = 12, base_family = "sans") +
    theme(panel.border = element_blank(), panel.grid.minor = element_blank(),
          panel.grid.major = element_line(colour = "#E5EAED", size = 0.35),
          plot.title = element_text(face = "bold", colour = "#243746", size = 16),
          axis.title = element_text(colour = "#243746"),
          axis.text = element_text(colour = "#344A5A"),
          plot.margin = grid::unit(c(12, 18, 12, 12), "pt"))

  heat_plot <- ggplot(heat, aes(x = rating_axis, y = topic_axis, fill = percentage)) +
    geom_tile(colour = "white", size = 0.35) +
    scale_fill_gradient(low = "#EDF6F4", high = "#00645F", na.value = "#9AA5AD",
                        limits = c(0, max(heat$percentage))) +
    labs(title = "Algorithmic difficulty and topic prevalence", x = "Codeforces rating",
         y = "Topic", fill = "% of problems") + style +
    theme(axis.text.x = element_text(angle = 60, hjust = 1))

  bar_max <- max(bars$conditional_pct)
  # use coord_flip() for compatibility with animint2's older bar orientation.
  bar_plot <- ggplot(bars, aes(x = topic_axis, y = conditional_pct)) +
    geom_bar(stat = "identity", fill = teal, width = 0.72) +
    geom_text(aes(y = label_position, label = pct_label), hjust = 0, size = 9, colour = "#243746") +
    scale_y_continuous(limits = c(0, max(5, bar_max * 1.25))) +
    labs(title = paste("Topics alongside", toupper(topic), "at rating", selected_rating),
         y = paste0("% of ", topic, " problems at this rating (n = ", unique(selected$n_focal), ")"),
         x = "Secondary topic") + coord_flip() + style +
    theme(panel.grid.major.y = element_blank())

  # tick positions are transformed, but labels show the original solver counts.
  ticks <- c(0, 10, 100, 1000, 2000, 5000, 10000, 20000, 50000, 100000, 1000000)
  ticks <- ticks[ticks <= max(points$solver_count) * 1.15]
  point_plot <- ggplot(points, aes(x = n_tags, y = log_solvers)) +
    geom_point(colour = slate, alpha = 0.55, size = 2.3) +
    scale_x_continuous(breaks = sort(unique(points$n_tags))) +
    scale_y_continuous(breaks = log10(1 + ticks),
                       labels = format(ticks, big.mark = ",", scientific = FALSE, trim = TRUE)) +
    labs(title = paste("Individual", toupper(topic), "problems at rating", selected_rating),
         x = "Number of distinct tags", y = "Lifetime solvers (log10(1 + count) scale)") + style

  out <- file.path("previews")
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(out)) stop("Cannot create preview directory.", call. = FALSE)
  save_png <- function(plot, filename, width, height) {
    type <- if (capabilities("cairo")) "cairo" else "windows"
    grDevices::png(file.path(out, filename), width = width, height = height,
                   res = 140, type = type)
    on.exit(grDevices::dev.off(), add = TRUE)
    print(plot)
  }
  save_png(heat_plot, "01_difficulty_heatmap.png", 1800, 950)
  save_png(bar_plot, "02_topic_cooccurrence.png", 1550, 1550)
  save_png(point_plot, "03_problem_explorer.png", 1400, 950)
  highest <- heat[which.max(percentage)]
  top_bar <- bars[which.max(conditional_pct)]
  report <- c(
    paste("Animint2 version:", as.character(packageVersion("animint2"))),
    paste("Input rows: master", nrow(master), "tags", nrow(tags), "prevalence",
          nrow(prevalence), "co-occurrence", nrow(co)),
    paste("Heatmap ratings:", uniqueN(heat$rating), "topics:", uniqueN(heat$tag)),
    sprintf("Highest displayed cell: %s at %s, %.2f%% (%s/%s).",
            highest$tag, highest$rating, highest$percentage, highest$n_problems, highest$total_rated_problems),
    paste("Selection:", topic, selected_rating, "focal problems:", unique(selected$n_focal)),
    sprintf("Highest secondary topic: %s, %.2f%% (%s/%s).",
            top_bar$secondary_topic, top_bar$conditional_pct, top_bar$n_both, top_bar$n_focal),
    paste("Explorer unique problems:", nrow(explorer), "plotted:", nrow(points),
          "missing solver counts:", missing_solvers),
    paste("Plotted solver count range:", paste(range(points$solver_count), collapse = " to ")),
    "All input, percentage, selection and uniqueness checks passed.",
    "Heatmap omits *-prefixed administrative tags and shows the 15 most frequent remaining topics.",
    "Bars show conditional association, not causation. Undefined percentages are omitted.",
    "Solver counts depend on age and popularity. Overlapping points are not jittered."
  )
  writeLines(report, file.path(out, "preview_report.txt"))
  cat(paste(report, collapse = "\n"), "\n")
  invisible(list(heatmap = heat_plot, cooccurrence = bar_plot, explorer = point_plot,
                 heat_data = heat, bar_data = bars, explorer_data = explorer))
}

# compile the static previews in a temporary directory
check_preview_compiler <- function(plots) {
  target <- tempfile("animint-preview-")
  on.exit({
    if (dir.exists(target) &&
        identical(normalizePath(dirname(target)), normalizePath(tempdir()))) {
      unlink(target, recursive = TRUE)
    }
  }, add = TRUE)
  animint2::animint2dir(list(heatmap = plots$heatmap, cooccurrence = plots$cooccurrence,
                            explorer = plots$explorer), out.dir = target, open.browser = FALSE)
  if (!file.exists(file.path(target, "index.html"))) stop("Compiler did not produce index.html.")
  message("Animint2 compiler smoke check passed.")
  invisible(TRUE)
}

if (sys.nframe() == 0L) {
  plots <- make_static_previews()
  if ("--check-compiler" %in% commandArgs(trailingOnly = TRUE)) check_preview_compiler(plots)
}

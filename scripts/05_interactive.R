# build the local phase 4 animint from phase 2 outputs.
# run from the project root. no api requests are made here.
build_problem_dna <- function(source_url = getOption("problem_dna.source_url", NULL)) {
  source(file.path("scripts", "plot_data.R"), local = TRUE)
  tables <- load_plot_data()
  master <- tables$problems_clean
  tags <- tables$problem_tags
  prevalence <- tables$topic_prevalence
  co <- tables$topic_cooccurrence
  selection <- choose_plot_selection(prevalence)
  initial_key <- paste(selection$topic, selection$rating, sep = " | ")

  # keep all topics, including administrative tags, in the heatmap.
  totals <- prevalence[, .(total = sum(n_problems)), by = tag]
  setorder(totals, total, tag)
  heat <- copy(prevalence)
  setnames(heat, "tag", "topic")
  # a single native selector represents the pair. in 2025.10.17, passing
  # c("topic", "rating") to clickselects compiles only the last selector.
  cell_key <- function(topic, rating) paste(topic, rating, sep = " | ")
  heat[, topic_rating := cell_key(topic, rating)]
  heat[, topic_axis := factor(topic, levels = totals$tag)]
  heat[, tip := sprintf("%s | rating %s\n%d / %d problems\n%.1f%% prevalence",
                        topic, rating, n_problems, total_rated_problems, percentage)]

  # rank positive intersections within each selection. undefined percentages
  # and true zeros are omitted from this compact top-ten view.
  bars <- copy(co[!is.na(conditional_pct) & n_both > 0])
  setnames(bars, "focal_topic", "topic")
  setorder(bars, topic, rating, -conditional_pct, secondary_topic)
  bars[, rank := seq_len(.N), by = .(topic, rating)]
  bars <- bars[rank <= 10L]
  bars[, topic_rating := cell_key(topic, rating)]
  bars[, ypos := 11 - rank]
  bars[, tip := sprintf("%s and %s | rating %s\n%d / %d focal problems\n%.1f%% conditional",
                        topic, secondary_topic, rating, n_both, n_focal, conditional_pct)]
  bars[, pct_label := sprintf("%.1f%%", conditional_pct)]
  empty <- co[, .(n_focal = n_focal[1L]), by = .(topic = focal_topic, rating)]
  has_bars <- unique(bars[, .(topic, rating)])
  empty <- merge(empty, has_bars[, .(topic, rating, present = TRUE)],
                 by = c("topic", "rating"), all.x = TRUE)[is.na(present)]
  empty[, message := ifelse(n_focal == 0, "No focal problems at this rating",
                            "No co-occurring topics")]
  empty[, topic_rating := cell_key(topic, rating)]
  selection_labels <- heat[, .(topic_rating, label = sprintf("Topic: %s | Rating: %s | n = %d",
                              topic, rating, n_problems))]

  # one row per problem and selectable topic. only one topic is visible at a
  # time, so each visible problem is unique. keep tooltip fields precomputed.
  point_data <- merge(tags[!is.na(rating), .(problem_id, rating, topic = tag)],
                      master[, .(problem_id, name, solver_count, n_tags,
                                 original_tags, problem_url)], by = "problem_id")
  point_data[, tag_text := vapply(original_tags, paste, character(1), collapse = ", ")]
  point_data <- point_data[!is.na(solver_count) & solver_count >= 0]
  point_data[, log_solvers := log10(1 + solver_count)]
  point_data[, tip := sprintf("%s [%s]\nRating %s\nTags: %s\nLifetime solvers: %s",
                             name, problem_id, rating, tag_text,
                             format(solver_count, big.mark = ",", scientific = FALSE, trim = TRUE))]
  point_data[, href := ifelse(is.na(problem_url), "", problem_url)]
  point_data[, topic_rating := cell_key(topic, rating)]
  if (anyDuplicated(point_data[, .(topic, rating, problem_id)])) stop("Duplicate explorer keys.")
  no_points <- merge(prevalence[, .(topic = tag, rating)],
                     unique(point_data[, .(topic, rating, present = TRUE)]),
                     by = c("topic", "rating"), all.x = TRUE)[is.na(present)]
  no_points[, topic_rating := cell_key(topic, rating)]

  style <- theme_bw(base_size = 12, base_family = "sans") +
    theme(panel.border = element_blank(), panel.grid.minor = element_blank(),
          panel.grid.major = element_line(colour = "#E3E9EC", size = 0.35),
          plot.title = element_text(face = "bold", colour = "#243746", size = 16),
          axis.title = element_text(colour = "#243746", size = 13),
          axis.text = element_text(colour = "#344A5A", size = 12))
  # one scale for the whole heatmap. the upper bound is rounded once per
  # build, never recalculated on a click. gray is reserved for missing values.
  fill_max <- max(10, ceiling(max(heat$percentage, na.rm = TRUE) / 10) * 10)
  heatmap_plot <- ggplot(heat, aes(x = rating, y = topic_axis, fill = percentage, tooltip = tip)) +
    geom_tile(width = 100, colour = "#243746", size = 2.2,
              clickSelects = "topic_rating", color_off = "white",
              title = "Select a topic and rating",
              help = "Click a cell to update both panels. The dark border marks the selection. Fill is the percentage of unique problems at that rating with the topic. Gray indicates missing data.") +
    scale_x_continuous(breaks = c(seq(800, 3200, by = 200), 3500)) +
    scale_fill_gradientn(
      colours = c("#F2F7ED", "#C4E3D4", "#79C2AE", "#29978F", "#176A7C", "#173F5A"),
      limits = c(0, fill_max), na.value = "#7C8490") +
    labs(title = "Codeforces Problem DNA | select a cell", x = "Codeforces rating",
         y = "Topic", fill = "% of unique problems") + style +
    theme(axis.text.x = element_text(angle = 45, hjust = 1, colour = "#344A5A", size = 11)) +
    theme_animint(width = 710, height = 740, rowspan = 2)

  # the bar panel uses fixed percentage and rank axes across selections.
  # text labels are drawn in the left margin of the same coordinate system.
  cooccurrence_plot <- ggplot(bars) +
    geom_rect(aes(xmin = 0, xmax = conditional_pct, ymin = ypos - 0.33,
                  ymax = ypos + 0.33, tooltip = tip), fill = "#007C78",
              showSelected = "topic_rating", title = "Conditional co-occurrence",
              help = "The denominator is the number of problems with the selected topic and rating. Bars show the ten most frequent positive intersections. Co-occurrence does not imply causation.") +
    geom_text(aes(x = -2, y = ypos, label = secondary_topic), hjust = 1, size = 15, family = "sans",
              showSelected = "topic_rating") +
    geom_text(aes(x = conditional_pct + 2, y = ypos, label = pct_label), hjust = 0,
              size = 14, family = "sans", showSelected = "topic_rating") +
    geom_text(data = empty, aes(x = 45, y = 5, label = message), size = 15, family = "sans",
              showSelected = "topic_rating") +
    geom_text(data = selection_labels, aes(x = 35, y = 11.1, label = label),
              colour = "#243746", size = 16, family = "sans", showSelected = "topic_rating") +
    scale_x_continuous(limits = c(-95, 122), breaks = c(0, 25, 50, 75, 100)) +
    scale_y_continuous(limits = c(0.5, 11.8), breaks = NULL) +
    labs(title = "Conditional co-occurrence | top 10", x = "Share of focal problems (%)", y = "") + style +
    theme(axis.text.y = element_blank(), axis.ticks.y = element_blank(),
          panel.grid.major.y = element_blank()) +
    theme_animint(width = 540, height = 365, last_in_row = TRUE)

  # keep a common full-data log scale, including zero. reserve space above
  # the maximum for the selection label without clipping any observation.
  solver_range <- range(point_data$log_solvers)
  ticks <- c(0, 10, 100, 1000, 10000, 100000, 1000000)
  ticks <- ticks[log10(1 + ticks) <= solver_range[2]]
  tag_range <- range(point_data$n_tags)
  header_x <- mean(tag_range)
  header_y <- solver_range[2] + 0.28
  explorer_plot <- ggplot(point_data, aes(x = n_tags, y = log_solvers, tooltip = tip, href = href)) +
    geom_point(colour = "#405D78", alpha = 0.52, size = 3.2,
               showSelected = "topic_rating", title = "Individual problems",
               help = "Hover for problem details or click to open Codeforces. Lifetime solver counts depend partly on age and popularity and are not acceptance rates.") +
    geom_text(data = no_points, aes(x = header_x, y = mean(solver_range), label = "No solver counts to display"),
              inherit.aes = FALSE, size = 15, family = "sans", showSelected = "topic_rating") +
    geom_text(data = selection_labels, aes(x = header_x, y = header_y, label = label),
              inherit.aes = FALSE, colour = "#243746", size = 16, family = "sans", showSelected = "topic_rating") +
    scale_x_continuous(breaks = seq(tag_range[1], tag_range[2], by = 1)) +
    scale_y_continuous(breaks = log10(1 + ticks),
                       limits = c(solver_range[1], solver_range[2] + 0.55),
                       labels = format(ticks, big.mark = ",", scientific = FALSE, trim = TRUE)) +
    labs(title = "Individual problems | click for Codeforces", x = "Distinct tags",
         y = "Lifetime solvers (log10(1 + count))") + style +
    theme_animint(width = 540, height = 375)

  if (!is.null(source_url) &&
      (length(source_url) != 1L || !grepl("^https?://", source_url))) stop("Invalid source URL.")
  viz <- animint(heatmap = heatmap_plot, cooccurrence = cooccurrence_plot, explorer = explorer_plot,
                 title = "Codeforces Problem DNA",
                 first = list(topic_rating = initial_key),
                 selector.types = list(topic_rating = "single"))
  if (!is.null(source_url)) viz$source <- source_url
  viz
}

compile_problem_dna <- function(source_url = getOption("problem_dna.source_url", NULL)) {
  viz <- build_problem_dna(source_url)
  parent <- "output"
  target <- file.path(parent, "animint-polished")
  marker <- file.path(target, ".problem-dna-generated")
  if (dir.exists(target) && !file.exists(marker)) {
    stop("Refusing to overwrite an unmarked directory: ", target)
  }
  dir.create(parent, showWarnings = FALSE, recursive = TRUE)
  # compile to a new path. animint2 refuses existing directories without
  # animint.js. preserve the previous marked build before switching paths.
  stage <- tempfile("animint-build-", tmpdir = parent)
  animint2::animint2dir(viz, out.dir = stage, open.browser = FALSE)
  required <- c("index.html", "plot.json", "animint.js")
  if (!all(file.exists(file.path(stage, required)))) stop("Incomplete Animint output at ", stage)
  # animint2 can emit invalid json for some labels, including newline keys.
  # parse the compiled specification before replacing the last working build.
  tryCatch(jsonlite::fromJSON(file.path(stage, "plot.json"), simplifyVector = FALSE),
           error = function(e) stop("Invalid compiled plot.json at ", stage, ": ", conditionMessage(e)))
  # this stylesheet only centers/scales the native animint table on wide
  # screens. all selections and plot rendering remain native to animint2.
  css <- file.path("assets", "preview_layout.css")
  if (!file.exists(css) || !file.copy(css, file.path(stage, "preview_layout.css"))) {
    stop("Cannot copy preview layout stylesheet.")
  }
  html_path <- file.path(stage, "index.html")
  html <- readLines(html_path, warn = FALSE)
  if (!any(grepl("</head>", html, fixed = TRUE))) stop("Invalid generated index.html.")
  html <- sub("</head>", '  <link rel="stylesheet" href="preview_layout.css" />\n  </head>',
              html, fixed = TRUE)
  writeLines(html, html_path, useBytes = TRUE)
  writeLines("Generated by scripts/05_interactive.R", file.path(stage, ".problem-dna-generated"))
  if (dir.exists(target)) {
    archive <- file.path(parent, "archive")
    dir.create(archive, showWarnings = FALSE)
    if (!dir.exists(archive)) stop("Cannot create output archive.")
    backup <- tempfile("animint-previous-", tmpdir = archive)
    if (!file.rename(target, backup)) stop("Cannot preserve previous build. Close the preview server.")
    message("Previous build preserved at ", backup)
    if (!file.rename(stage, target)) {
      file.rename(backup, target)
      stop("Cannot install new build at ", target)
    }
  } else if (!file.rename(stage, target)) stop("Cannot install new build at ", target)
  message("Compiled local visualization to ", target)
  invisible(viz)
}

if (sys.nframe() == 0L) compile_problem_dna()

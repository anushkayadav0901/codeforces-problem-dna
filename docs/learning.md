# Understanding Codeforces Problem DNA

## Data flow

1. `scripts/01_collect_data.R` downloads the Codeforces response or validates the cached copy. Collection time is recorded in UTC.
2. `scripts/02_explore_data.R` reports fields, missing values, tag frequencies and join issues.
3. `scripts/03_prepare_data.R` joins problems to statistics and writes the master, long tags, prevalence and co-occurrence tables. It checks counts using a binary problem-by-topic matrix.
4. `scripts/plot_data.R` reads and checks the tables used by both plotting scripts. It chooses an initial cell.
5. `scripts/04_static_visualizations.R` makes PNG previews for one selection.
6. `scripts/05_interactive.R` builds three linked plots and compiles them into a local site. `visualize.R` runs this step alone. `preview.R` serves the site locally.

The compiler writes HTML, JavaScript, JSON describing the plots and TSV files containing plot data. The browser loads these files. Animint2 handles selection changes without a running R process. The compiler copies the layout stylesheet and adds its link to the HTML.

## Selection and calculations

The heatmap uses `clickSelects = "topic_rating"`. Each cell has one key such as `dp | 1600`. The bar and point layers use `showSelected = "topic_rating"` to display rows with the matching key. Selection labels use the same key. A single key updates the topic and rating together.

For a rating, prevalence is 100 times the number of unique problems with the tag divided by the number of all rated problems at that rating. For a focal topic, conditional co-occurrence is 100 times the number with both topics divided by the number with the focal topic. A zero focal count makes the percentage undefined. A positive focal count with no joint problems gives zero percent.

The bar chart ranks positive intersections and shows at most ten. The explorer uses one point per matching problem with a known solver count. Its vertical position is log10(1 + solver count), and its ticks show original counts.

## Functions to understand

Read `collect_data()`, `explore_data()` and `prepare_data()` first. In preparation, follow `match()`, `uniqueN()`, `CJ()` and `crossprod()`. Then read `load_plot_data()`, `choose_plot_selection()`, `build_problem_dna()` and `compile_problem_dna()`. Try tracing one problem ID from the raw response to a point and one topic pair to a bar.

## Technical questions

1. **Why use contest ID and index together?** An index such as A occurs in many contests. The pair identifies a problem in the snapshot.
2. **Why join by key instead of row number?** The API arrays can have different orders. Matching keys avoids assigning another problem's solver count.
3. **Why reject duplicate IDs?** A join could otherwise multiply rows or make the statistics ambiguous.
4. **What happens to missing ratings?** They remain missing in the master and are excluded from rating summaries.
5. **Why expand tags?** One problem can belong to several topics. The long table gives each distinct problem and tag pair its own row.
6. **What is the prevalence denominator?** All unique problems at the rating, including rated problems without tags.
7. **Why do prevalence percentages not sum to 100?** A problem can contribute to several topics.
8. **Why can conditional percentages differ by direction?** The joint count is the same, but each direction uses its own focal count.
9. **What does an undefined percentage mean?** No problem has the focal topic at that rating, so division by zero has no interpretation.
10. **How does the matrix check work?** Each row represents a problem and each column a topic. Column sums give marginals, and the cross-product gives joint counts.
11. **What does clickSelects do?** Clicking a heatmap cell changes the selected composite key in the browser.
12. **What does showSelected do?** It displays rows whose key matches the current selection.
13. **Why use one composite key?** The tested unnamed vector of selector names compiled only the last selector. The composite key updates both values together. The named selector feature has a different purpose.
14. **Why use log10(1 + count)?** It compresses a wide range and accommodates zero. Solver counts still depend on age and popularity.
15. **What does the R compiler produce?** Animint2 translates plot layers and selection metadata into a static site with JSON, TSV, JavaScript and CSS. A web server serves the files to the browser.

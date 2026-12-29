# Codeforces Problem DNA

Explore how algorithmic topics vary with Codeforces problem difficulty using three linked Animint2 plots.

- [Source repository](https://github.com/anushkayadav0901/codeforces-problem-dna)
- [Demonstration video](https://youtu.be/vq24zjjXdo8)
- [Visualization repository](https://github.com/anushkayadav0901/codeforces-problem-dna-viz)
- [Planned GitHub Pages site](https://anushkayadav0901.github.io/codeforces-problem-dna-viz/) (deployment not verified)

## Data and method

Data comes from the [Codeforces problemset API](https://codeforces.com/api/problemset.problems). The saved snapshot was collected on 2026-12-28 at 17:20:48 UTC. Its SHA-256 is:

`D8163A435A5F438EBC3E43AB93C6CAAD1A4582152BE63FDFC87D5C8ECC727481`

Problem metadata and statistics are joined by contest ID and problem index. Each distinct problem-tag pair is counted once. Missing ratings remain in the master table but are excluded from rating summaries.

- **Prevalence:** 100 × unique problems containing the topic / all unique problems at that rating.
- **Conditional co-occurrence:** 100 × problems containing both topics / problems containing the focal topic at the selected rating.

A zero denominator gives an undefined percentage. Topics overlap, so percentages need not sum to 100.

Processed tables: `problems_clean`, `problem_tags`, `topic_prevalence` and `topic_cooccurrence`.

## Installation

Tested with R 4.4.2, animint2 2025.10.17, data.table 1.18.2.1, jsonlite 2.0.0, servr 0.32 and ggplot2 4.0.5.

```r
install.packages(c("animint2", "data.table", "jsonlite", "servr"))
```

If exact versions are required, use `remotes::install_version()` in a separate R library. Older source packages may require Rtools on Windows.

Use a fresh R session and attach only animint2 for interactive plots.

## Run locally

From the project root:

```sh
Rscript --vanilla main.R
Rscript --vanilla visualize.R
Rscript --vanilla preview.R
```

The full pipeline reuses the cached snapshot if available. The visualization-only command requires processed RDS files. The preview serves the site on port 4321; use `--port=4391` to change it or `--no-browser` to suppress opening the browser. Stop the server with Ctrl+C.

Click a heatmap cell to update the two linked plots:

- The heatmap shows topic prevalence across ratings. Its color scale stays fixed within a build, with the maximum rounded up to the next multiple of ten (minimum ten).
- The co-occurrence chart shows up to ten positive secondary-topic intersections ranked by conditional percentage.
- The problem explorer shows distinct tag counts and lifetime solver counts using log10(1 + count) positions and ticks in original units. Hover for details or click a problem to open Codeforces.

The default selection is DP at rating 1600 when available; otherwise the cell containing the most problems is selected. The interactive plot definitions are in `scripts/05_interactive.R`.

## Reproduce the snapshot

The local snapshot archive contains the original JSON and collection metadata. These are kept under `data/raw/` and excluded from the source repository. Obtain the original snapshot from its maintainer where redistribution is permitted, extract it at the project root and compare the checksum:

```powershell
Get-FileHash data/raw/problemset.json -Algorithm SHA256
Rscript --vanilla main.R
```

The expected checksum is also in `data/snapshot-2026-12-28.sha256`. A fresh API request may produce different data. `main.R --refresh` replaces the cache after validation; preserve the original first if needed.

Processed files go to `data/processed/`, inspection reports to `data/derived/`, static images to `previews/` and the interactive build to `output/animint-polished/`. Previous builds are preserved under `output/archive/`; an older locked build may remain in `output/animint/`.

## Checks

```sh
Rscript --vanilla tests/statistical_checks.R
Rscript --vanilla scripts/04_static_visualizations.R --check-compiler
Rscript --vanilla examples/selector_probe.R
```

For browser checks, install Node.js, start the preview in another terminal and run:

```powershell
npm.cmd install --prefix .browser-tools --no-save --no-package-lock playwright-core
.\.browser-tools\node_modules\.bin\playwright-core.cmd install chromium
$env:NODE_PATH = (Resolve-Path .browser-tools/node_modules).Path
$env:PREVIEW_URL = "http://127.0.0.1:4321/"
node tests/browser_smoke.cjs
node tests/browser_check.cjs
```

Set `CHROME_PATH` if using an existing browser executable. The smoke test uses the current build; the second uses the saved snapshot and accepts `--screenshots`.

### ggplot2 conflict

Install ggplot2 separately, then run:

```sh
Rscript --vanilla examples/ggplot2_conflict.R
```

With the tested versions, attaching animint2 followed by ggplot2 caused the unqualified ggplot2 layer to ignore `clickSelects`. Mixing ggplot2 and animint2 layers produced:

```text
Warning: Ignoring unknown parameters: `clickSelects`
Error: `call` must be a defused call, not `NULL`.
```

Restart R and attach only animint2 for interactive plotting.

## Deployment

Once the source file is publicly available and its URL is verified, compile with its source metadata:

```powershell
Rscript --vanilla visualize.R "--source=https://github.com/anushkayadav0901/codeforces-problem-dna/blob/main/scripts/05_interactive.R"
```

The generated site in `output/animint-polished/` includes the custom stylesheet and required HTML link. Keep R source separate from generated visualization files. See the [Animint2 deployment guide](https://animint-manual-en.netlify.app/ch05/#the-animint2-github-deployment-steps) for `animint2pages()`. Confirm the intended deployment method meets the qualification requirements; invoking the helper on the plot object alone does not include the project's HTML post-processing. Verify the public site, source link and interactions before submission.

Publication remains pending, including confirmation of applicable dataset redistribution permissions and qualification eligibility.

## Limitations and acknowledgment

Lifetime solver counts depend on problem age and popularity; they are not acceptance rates. Points may overlap. Topic co-occurrence does not establish causation. Codeforces may restrict access to its API or problem pages.

AI assistance was used to develop and refine the R workflow, visualization, tests and documentation. The [GSoC qualification page](https://github.com/rstats-gsoc/gsoc2027/wiki/Animated-interactive-ggplots#solutions-of-tests) discourages AI code generation. Confirm eligibility and describe the scope of assistance and independent review accurately before submitting.

See the [learning guide](docs/learning.md) for technical details.

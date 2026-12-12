# =============================================================================
# run_update.R  --  Run the (copied) manuscript pipeline on one input set
# =============================================================================
#
# WHAT THIS DOES
# --------------
# Creates a self-contained run folder, runs/<run-id>/, and runs the analysis
# scripts (scripts/run_all.R) inside it. The manuscript's scripts find every
# file relative to the "project root" using the R package `here`. Each run
# folder is marked as its own root (by an empty file called `.here`), so the
# unchanged scripts read and write inside that run folder only:
#
#   runs/<run-id>/
#     .here            marks the folder as the root for `here`
#     .Rprofile        points R at this project's package library (renv)
#     renv.lock        copy; the scripts record package versions from it
#     scripts/         pointer (symbolic link) to the project's scripts/
#     data_raw/        pointer to inputs/<input-set>/data_raw/
#     data_derived/    outputs (starts empty)
#     figures/         figures (starts empty)
#     repro/           reproducibility baseline (validation runs only) + logs
#     RUN_INFO.txt     what was run, on what, when
#
# Separate run folders mean a validation run and an update run can never mix
# their outputs.
#
# HOW TO RUN (terminal, from the ECM_dashboard folder)
#   Rscript pipeline/run_update.R <run-id> <input-set> <globalfungi-release> [validate|fetch]
#
#   Validation run (manuscript inputs, GlobalFungi 5, compare with manuscript):
#   Rscript pipeline/run_update.R validation manuscript 5 validate
#
#   Update run (an input set made by the "update" recipe of make_input_set.R):
#   Rscript pipeline/run_update.R 2027-03 2027-03 6 fetch
#
#   "fetch" switches downloads ON (ECM_ALLOW_DOWNLOADS=true). The update input
#   set starts with empty folders for every live query (GenBank, BIEN, ...),
#   and each script downloads what it needs, as the manuscript's scripts do
#   when a raw file is missing. The downloads are written into the input set.
#   Needs ENTREZ_KEY (a free NCBI key) in ~/.Renviron. It does NOT use a GBIF
#   account: the GBIF download is already in the input set.
#
#   If a fetch run fails part-way, delete runs/<run-id>/ and start it again
#   with the same command. The downloads already completed stay in the input
#   set and are not repeated.
#
# WHAT YOU SHOULD SEE
#   "Run folder ready", then the pipeline's own progress messages, ending with
#   the run_all.R summary. A full run takes hours (the manuscript's took
#   4 h 36 min). With "validate", the comparison report is written to
#   runs/<run-id>/repro/verify_report.txt.
# =============================================================================

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 3)
  stop("Usage: Rscript pipeline/run_update.R <run-id> <input-set> <gf-release> [validate|fetch]")
run_id     <- args[[1]]
input_set  <- args[[2]]
gf_release <- args[[3]]
mode       <- if (length(args) >= 4) args[[4]] else ""
if (!mode %in% c("", "validate", "fetch"))
  stop("The fourth argument must be 'validate', 'fetch', or left out.")
validate   <- mode == "validate"
fetch      <- mode == "fetch"

# ---- Locations -------------------------------------------------------------
project_root <- normalizePath(".")
if (!file.exists(file.path(project_root, "ECM_dashboard.Rproj")))
  stop("Run this from the ECM_dashboard folder (the one with ECM_dashboard.Rproj).")
input_raw <- file.path(project_root, "inputs", input_set, "data_raw")
if (!dir.exists(input_raw)) stop("No such input set: ", input_raw,
                                 "\nBuild it first with pipeline/make_input_set.R.")
gf_file <- file.path(input_raw, "GlobalFungi",
                     sprintf("GlobalFungi_%s_SH_abundance_ITS1_ITS2.txt", gf_release))
if (!file.exists(gf_file)) stop("GlobalFungi release ", gf_release,
                                " not found in the input set: ", gf_file)
# A fetch run writes its downloads into the input set, so the set must not be
# the manuscript's, nor one already registered (registered sets are read-only).
if (fetch) {
  info <- readLines(file.path(project_root, "inputs", input_set, "INPUT_SET.txt"))
  if (!any(info == "recipe: update"))
    stop("'fetch' is only for input sets made with the 'update' recipe.")
  if (any(grepl("^registered: [0-9]", info)))
    stop("Input set '", input_set, "' is registered (read-only); a fetch run cannot write to it.")
  if (Sys.getenv("ENTREZ_KEY") == "")
    stop("ENTREZ_KEY is not set. Add your NCBI key to ~/.Renviron (see README.md).")
}

# The GBIF download in the input set, passed to the scripts by name
# (DASHBOARD CHANGE D5 in scripts/00_paths.R). There must be exactly one.
gbif_zip <- list.files(file.path(input_raw, "gbif"), pattern = "\\.zip$")
if (length(gbif_zip) != 1)
  stop("Expected exactly one GBIF .zip in ", file.path(input_raw, "gbif"),
       "; found ", length(gbif_zip), ".")

run_dir <- file.path(project_root, "runs", run_id)
if (dir.exists(run_dir)) stop("Run folder already exists: ", run_dir,
                              "\nUse a new run id, or delete the old folder first.")

# ---- Build the run folder ----------------------------------------------------
dir.create(file.path(run_dir, "repro"), recursive = TRUE)
dir.create(file.path(run_dir, "data_derived"))
dir.create(file.path(run_dir, "figures"))
file.create(file.path(run_dir, ".here"))
file.copy(file.path(project_root, "renv.lock"), run_dir)
file.symlink(file.path(project_root, "scripts"), file.path(run_dir, "scripts"))
file.symlink(input_raw, file.path(run_dir, "data_raw"))

# The run's R session must use this project's package library, which renv
# restored from renv.lock. .libPaths()[1] is that library while this script
# runs (the project's .Rprofile activated renv).
writeLines(c(
  "# Written by pipeline/run_update.R: use the ECM_dashboard package library.",
  sprintf('.libPaths(c("%s", .libPaths()))', .libPaths()[1])
), file.path(run_dir, ".Rprofile"))

# For a validation run, copy in the manuscript's reproducibility baseline, so
# scripts/99_verify_reproducibility.R can compare this run against it.
if (validate) {
  ms_repro <- file.path(project_root, "..", "ECM_manuscript", "repro")
  for (f in c("baseline_files.csv", "baseline_metrics.csv", "baseline_env.csv"))
    if (!file.copy(file.path(ms_repro, f), file.path(run_dir, "repro")))
      stop("Could not copy the manuscript baseline file ", f)
}

writeLines(c(
  paste("run id:", run_id),
  paste("input set:", input_set),
  paste("GlobalFungi release:", gf_release),
  paste("validation:", validate),
  paste("downloads switched on (fetch):", fetch),
  paste("GBIF download:", gbif_zip),
  paste("scripts: frozen copy of ECM_manuscript commit 4983b1a,",
        "with the changes in CHANGES_FROM_MANUSCRIPT.md"),
  paste("started:", format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
), file.path(run_dir, "RUN_INFO.txt"))
message("Run folder ready: ", run_dir)

# ---- Run the pipeline in the run folder --------------------------------------
# A fresh R process is started inside run_dir, so `here` finds run_dir as the
# root. Its messages go to repro/run_stdout.log and repro/run_stderr.log.
rscript <- file.path(R.home("bin"), "Rscript")
run_env <- c(sprintf("ECM_GF_RELEASE=%s", gf_release),
             sprintf("ECM_GBIF_ZIP=%s", gbif_zip),
             sprintf("ECM_ALLOW_DOWNLOADS=%s", if (fetch) "true" else "false"))
old_wd <- setwd(run_dir)
on.exit(setwd(old_wd), add = TRUE)
status <- system2(rscript, "scripts/run_all.R", env = run_env,
                  stdout = "repro/run_stdout.log", stderr = "repro/run_stderr.log")
message("run_all.R finished with status ", status, " (0 means success).")

if (validate) {
  status_v <- system2(rscript, c("scripts/99_verify_reproducibility.R", "verify"),
                      env = run_env, stdout = "repro/verify_stdout.log",
                      stderr = "repro/verify_stderr.log")
  message("Verification finished with status ", status_v,
          ". Report: ", file.path(run_dir, "repro", "verify_report.txt"))
}
cat(paste("finished:", format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")),
    file = file.path(run_dir, "RUN_INFO.txt"), append = TRUE, sep = "\n")

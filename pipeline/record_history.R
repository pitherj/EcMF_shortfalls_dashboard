# =============================================================================
# record_history.R  --  Add one update's key outputs to the history file
# =============================================================================
#
# WHAT THIS DOES
# --------------
# The "Changes over time" page plots each key output at each update. Its data
# live in two small tables in history/:
#
#   history/updates.csv      one row per update: its id, the date its data
#                            represent, the GlobalFungi release, the GenBank
#                            pull date, the method version, the Borealis
#                            version, and a note
#   history/key_outputs.csv  one row per update x key output (the numbers)
#
# This script computes the key outputs for one update (with
# compute_key_outputs() in pipeline/key_outputs.R) and writes them into
# key_outputs.csv. If that update is already there, its rows are REPLACED,
# not duplicated, so running the script twice gives the same file.
#
# The update must already have a row in history/updates.csv (written by hand
# or by the update procedure): the script stops if it does not.
#
# HOW TO RUN (terminal, from the ECM_dashboard folder)
#   Rscript pipeline/record_history.R <update-id> <data_derived folder>
#
#   Baseline, from the manuscript's deposited outputs:
#   Rscript pipeline/record_history.R baseline-2026 ../ECM_borealis_staging/data_derived
#
# WHAT YOU SHOULD SEE
#   "Recorded N key outputs for <update-id>".
# =============================================================================

suppressPackageStartupMessages(library(readr))
source("pipeline/key_outputs.R")

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 2)
  stop("Usage: Rscript pipeline/record_history.R <update-id> <data_derived folder>")
update_id <- args[[1]]
DD <- normalizePath(args[[2]], mustWork = TRUE)

upd_file <- "history/updates.csv"
out_file <- "history/key_outputs.csv"
upd <- read_csv(upd_file, show_col_types = FALSE, col_types = cols(.default = "c"))
if (!update_id %in% upd$update_id)
  stop("Update '", update_id, "' has no row in ", upd_file, ". Add it first.")

new <- compute_key_outputs(DD)
new <- cbind(update_id = update_id, new)

# Replace this update's rows (if any), keep every other update's rows.
if (file.exists(out_file)) {
  old <- read_csv(out_file, show_col_types = FALSE)
  old <- old[old$update_id != update_id, ]
  new <- rbind(old, new)
}
new <- new[order(match(new$update_id, upd$update_id), new$shortfall, new$output_id), ]
write_csv(new, out_file, na = "")
message("Recorded ", sum(new$update_id == update_id), " key outputs for ", update_id,
        " (from ", DD, ")")

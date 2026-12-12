# =============================================================================
# register_inputs.R  --  Check, date and lock the raw inputs of one update
# =============================================================================
#
# WHAT THIS DOES
# --------------
# Run it once an update run has finished. By then the input set
# (inputs/<set-id>/data_raw/) holds everything the run used: the unchanged
# inputs, your hand downloads, and the fresh pulls the run made. This script
# turns that folder into a fixed record, in four steps:
#
#   1. Checks every raw file against CHECKSUMS.csv. A checksum (SHA-256) is a
#      fingerprint of a file's contents: change one byte and it changes. The
#      update run already added a checksum for each file it downloaded
#      (record_downloads(), in scripts/00_helpers.R). This step reads every
#      file again and compares:
#        * a file whose fingerprint differs from its recorded one, or a listed
#          file that has disappeared, is a PROBLEM: the script stops and
#          changes nothing, so a damaged input set is never locked in;
#        * a file with no recorded fingerprint (written without being logged)
#          gets one, and a row in DOWNLOAD_LOG.csv saying so.
#   2. Adds a retrieval date to RETRIEVAL_DATES.csv for every file downloaded
#      for this update, taken from DOWNLOAD_LOG.csv.
#   3. Makes the input set read-only (no one, including a later run, can
#      change or delete a file in it without first deliberately unlocking it).
#   4. Records in inputs/<set-id>/INPUT_SET.txt that the set is registered,
#      and prints the dates you need for history/updates.csv.
#
# These are the same three record files the manuscript keeps in its own
# data_raw/: CHECKSUMS.csv, DOWNLOAD_LOG.csv and RETRIEVAL_DATES.csv.
#
# HOW TO RUN (terminal, from the ECM_dashboard folder)
#   Rscript pipeline/register_inputs.R <set-id>
#
# WHAT YOU SHOULD SEE
#   "Checking N files ...", a count of files per folder, then "Registered".
#   Reading every byte (about 20 GB, mostly GlobalFungi and climate) takes
#   several minutes.
# =============================================================================

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1) stop("Usage: Rscript pipeline/register_inputs.R <set-id>")
set_id <- args[[1]]

# ---- Locations -------------------------------------------------------------
project_root <- normalizePath(".")
if (!file.exists(file.path(project_root, "ECM_dashboard.Rproj")))
  stop("Run this from the ECM_dashboard folder (the one with ECM_dashboard.Rproj).")
set_dir <- file.path(project_root, "inputs", set_id)
raw     <- file.path(set_dir, "data_raw")
if (!dir.exists(raw)) stop("No such input set: ", raw)
info_f  <- file.path(set_dir, "INPUT_SET.txt")
info    <- readLines(info_f)
if (any(grepl("^registered: [0-9]", info)))
  stop("Input set '", set_id, "' is already registered (see ", info_f, ").")

ck_f <- file.path(raw, "CHECKSUMS.csv")
lg_f <- file.path(raw, "DOWNLOAD_LOG.csv")
rd_f <- file.path(raw, "RETRIEVAL_DATES.csv")
ck <- utils::read.csv(ck_f, stringsAsFactors = FALSE)
lg <- utils::read.csv(lg_f, stringsAsFactors = FALSE)
rd <- utils::read.csv(rd_f, stringsAsFactors = FALSE)

# ---- Step 1: check every file against its fingerprint -------------------------
# Every file under data_raw/, following the links to unchanged inputs, except
# the record files themselves and macOS folder-view files (.DS_Store).
not_data <- c("CHECKSUMS.csv", "DOWNLOAD_LOG.csv", "RETRIEVAL_DATES.csv", "DATA-DICTIONARY.md")
files <- list.files(raw, recursive = TRUE, all.files = TRUE)
files <- files[!files %in% not_data & basename(files) != ".DS_Store"]
message("Checking ", length(files), " files against CHECKSUMS.csv (reads every byte) ...")

sha <- vapply(file.path(raw, files), digest::digest, character(1),
              algo = "sha256", file = TRUE, USE.NAMES = FALSE)
recorded <- ck$sha256[match(files, ck$file)]

changed  <- files[!is.na(recorded) & recorded != sha]
vanished <- setdiff(ck$file, files)
unlogged <- files[is.na(recorded)]

if (length(changed) || length(vanished)) {
  if (length(changed))
    message("PROBLEM: these files differ from their recorded fingerprint:\n  ",
            paste(changed, collapse = "\n  "))
  if (length(vanished))
    message("PROBLEM: these files are listed in CHECKSUMS.csv but missing:\n  ",
            paste(vanished, collapse = "\n  "))
  stop("Registration stopped; nothing was changed. Find out why before going on.",
       call. = FALSE)
}

# Files written without a log entry: record them now, and say so in the log.
if (length(unlogged)) {
  i <- match(unlogged, files)
  new_ck <- data.frame(file = unlogged, bytes = file.size(file.path(raw, unlogged)),
                       sha256 = sha[i], stringsAsFactors = FALSE)
  ck <- rbind(ck, new_ck)
  lg <- rbind(lg, data.frame(
    downloaded = format(file.mtime(file.path(raw, unlogged)), "%Y-%m-%d %H:%M:%S"),
    source = "Not logged when written; recorded by pipeline/register_inputs.R (date = file timestamp)",
    url = NA_character_, new_ck, stringsAsFactors = FALSE))
  message("Recorded ", length(unlogged), " file(s) that had no checksum:\n  ",
          paste(unlogged, collapse = "\n  "))
}

# ---- Step 2: retrieval dates from the download log ----------------------------
# For each file this update downloaded (its latest row in the download log),
# add a retrieval date unless the file already has one.
lg_latest <- lg[order(lg$downloaded, decreasing = TRUE), ]
lg_latest <- lg_latest[!duplicated(lg_latest$file) & lg_latest$file %in% files, ]
add <- lg_latest[!lg_latest$file %in% rd$file, ]
if (nrow(add)) {
  rd <- rbind(rd, data.frame(
    source = ifelse(grepl("^Not logged", add$source), "Unknown (not logged when written)",
                    sub("^(Hand download: |A[0-9]+ )", "", add$source)),
    file = add$file,
    retrieved_on = substr(add$downloaded, 1, 10),
    evidence = paste0("DOWNLOAD_LOG.csv (", add$source, ")"),
    stringsAsFactors = FALSE))
}

# ---- Write the three record files ---------------------------------------------
utils::write.csv(ck[order(ck$file), ], ck_f, row.names = FALSE)
utils::write.csv(lg, lg_f, row.names = FALSE)
utils::write.csv(rd[order(rd$file), ], rd_f, row.names = FALSE)

# ---- Step 3: make the input set read-only -------------------------------------
# "chmod -R a-w" removes write permission for everyone, throughout the folder.
# It does not follow the links into the manuscript's folders (those are
# already read-only) or into downloads/GlobalFungi (made read-only when it
# was decompressed).
if (system2("chmod", c("-R", "a-w", shQuote(raw))) != 0)
  stop("Could not make the input set read-only.")

# ---- Step 4: record and report ------------------------------------------------
top <- sub("/.*$", "", files)
per_folder <- sort(table(top), decreasing = TRUE)
gb_log <- file.path(raw, "snapshots", "genbank_fetch_log.txt")
gb_date <- if (file.exists(gb_log))
  substr(sub("^Fetch timestamp\\s*:\\s*", "",
             grep("^Fetch timestamp", readLines(gb_log), value = TRUE)[1]), 1, 10) else NA
n_new <- sum(substr(lg$downloaded, 1, 10) >= substr(sub("^made:\\s*", "",
             grep("^made:", info, value = TRUE)[1]), 1, 10), na.rm = TRUE)
gb_total <- sum(file.size(file.path(raw, files))) / 1e9

reg_line <- sprintf(
  "registered: %s; %d files, %.1f GB; every checksum verified; folder made read-only",
  format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), length(files), gb_total)
info <- c(info[!grepl("^registered:", info)], reg_line)
writeLines(info, info_f)

cat("\nFiles per folder:\n")
for (d in names(per_folder)) cat(sprintf("  %-26s %6d\n", d, per_folder[[d]]))
cat(sprintf("\n%d files (%.1f GB); every fingerprint matches its record.\n",
            length(files), gb_total))
cat(sprintf("%d download log rows are dated on or after the day the input set was made; %d file(s) had no checksum and were added.\n",
            n_new, length(unlogged)))
cat("\nFor history/updates.csv:\n")
cat("  GlobalFungi release : ", sub("^GlobalFungi release:\\s*", "",
    grep("^GlobalFungi release:", info, value = TRUE)[1] %||% "see INPUT_SET.txt"), "\n", sep = "")
cat("  GenBank pulled on   : ", gb_date, "\n", sep = "")
message("Registered: ", set_id, " (now read-only)")

# =============================================================================
# check_sources.R  --  Is there anything new since the last update?
# =============================================================================
#
# WHAT THIS DOES
# --------------
# Asks each data source, over the internet, whether it has changed since the
# raw inputs of the last update (an "input set", in inputs/<set-id>/) were
# obtained. It saves nothing into the input sets and changes nothing: it only
# reports. Use it to decide whether an update is worth running.
#
# For each source it reports what the last input set holds, what the source
# offers now, and one of these statuses:
#   NEW                 the source has a newer release, or more records
#   no change           same release, or the same number of records
#   always refreshed    a live query with no cheap way to check; every update
#                       pulls it afresh anyway
#   check by hand       a static file that changes rarely; look at its website
#   not checked         no check is needed (the layer never changes)
#   ERROR               the source could not be reached (see the note)
#
# The checks, source by source:
#   * GlobalFungi: its web API (https://globalfungi.com/api/v1/release) gives
#     the current release name, e.g. "GF6".
#   * GenBank, Canadian fungal ITS records: the number of records the
#     manuscript's search finds now, against the number in the last pull.
#   * GBIF specimen records: the number of records matching the manuscript's
#     GBIF query now, against the number in the last GBIF download.
#   * MycoCosm genome catalogue: downloaded to a temporary file (deleted at
#     the end) and its number of genomes compared with the last copy.
#   * BioTIME: the name of the file its download link currently points to,
#     against the name of the file in use.
#
# OUTPUT
#   A table printed to the screen, and the same table saved as
#   history/source_checks/source_check_<YYYY-MM-DD>.csv
#
# HOW TO RUN (terminal, from the ECM_dashboard folder)
#   Rscript pipeline/check_sources.R              # compare with the newest input set
#   Rscript pipeline/check_sources.R manuscript   # compare with a named input set
#
# WHAT YOU SHOULD SEE
#   "Comparing with input set: <set-id>", then one line per source, then
#   "Saved: history/source_checks/source_check_<date>.csv". It needs an
#   internet connection and takes under a minute.
# =============================================================================

suppressPackageStartupMessages({
  library(httr)
  library(jsonlite)
})

# ---- Which input set to compare with -----------------------------------------
# An input set is a folder inputs/<set-id>/ made by pipeline/make_input_set.R.
# Each holds a small text file, INPUT_SET.txt, with a "made:" line giving when
# it was made. Without an argument, the most recently made set is used.
project_root <- normalizePath(".")
if (!file.exists(file.path(project_root, "ECM_dashboard.Rproj")))
  stop("Run this from the ECM_dashboard folder (the one with ECM_dashboard.Rproj).")

args <- commandArgs(trailingOnly = TRUE)
sets <- list.dirs(file.path(project_root, "inputs"), full.names = FALSE, recursive = FALSE)
if (!length(sets)) stop("No input sets found in inputs/.")
made_on <- function(set) {
  f <- file.path(project_root, "inputs", set, "INPUT_SET.txt")
  if (!file.exists(f)) return(NA_character_)
  l <- grep("^made:", readLines(f), value = TRUE)
  if (length(l)) sub("^made:\\s*", "", l[1]) else NA_character_
}
set_id <- if (length(args) >= 1) args[[1]] else {
  d <- vapply(sets, made_on, character(1))
  sets[order(d, decreasing = TRUE, na.last = TRUE)][1]
}
raw <- file.path(project_root, "inputs", set_id, "data_raw")
if (!dir.exists(raw)) stop("No such input set: ", raw)
message("Comparing with input set: ", set_id)

# ---- Helpers ------------------------------------------------------------------
# One row of the report.
row <- function(source, kind, in_use, now, status, note = "") {
  data.frame(source = source, kind = kind, in_use = as.character(in_use),
             now = as.character(now), status = status, note = note,
             stringsAsFactors = FALSE)
}
# Run one check; if the source cannot be reached, report ERROR instead of
# stopping, so one unreachable service does not hide the other results.
safely <- function(source, kind, expr) {
  tryCatch(expr, error = function(e)
    row(source, kind, "", "", "ERROR", conditionMessage(e)))
}
# Compare two counts of records.
compare_counts <- function(then, now) {
  if (is.na(then) || is.na(now)) return("ERROR")
  if (now > then) "NEW" else "no change"
}
# Read a JSON web address and return it as an R list. Stops with a readable
# message if the server answers with an error.
get_json <- function(url) {
  r <- GET(url, timeout(60))
  stop_for_status(r, task = paste("read", url))
  fromJSON(content(r, as = "text", encoding = "UTF-8"), simplifyVector = TRUE)
}

checks <- list()

# ---- 1. GlobalFungi -----------------------------------------------------------
# The release in use is read from the file names in the input set's
# GlobalFungi folder (GlobalFungi_<release>_SH_abundance_ITS1_ITS2.txt).
checks$gf <- safely("GlobalFungi", "versioned release", {
  f <- list.files(file.path(raw, "GlobalFungi"),
                  pattern = "^GlobalFungi_.+_SH_abundance_ITS1_ITS2\\.txt$")
  used <- sub("^GlobalFungi_(.+)_SH_abundance.*$", "\\1", f)
  used <- if (length(used)) paste0("GF", used[1]) else "none found"
  now  <- get_json("https://globalfungi.com/api/v1/release")$data_release
  row("GlobalFungi", "versioned release", used, now,
      if (identical(used, now)) "no change" else "NEW",
      "New releases are downloaded by hand from the Downloads tab of https://globalfungi.com/app/GlobalFungi/")
})

# ---- 2. UNITE -----------------------------------------------------------------
# UNITE is not checked against its own newest release. The species-hypothesis
# codes must come from the UNITE build that GlobalFungi used, so UNITE changes
# only when GlobalFungi moves to a new UNITE build. The GlobalFungi API does
# not report which build it used, so this needs a look by hand whenever
# GlobalFungi has a new release.
gf_new <- identical(checks$gf$status, "NEW")
checks$unite <- row("UNITE", "versioned release (follows GlobalFungi)",
                    "UNITE 10.0, 4 April 2024 build", "",
                    if (gf_new) "check by hand" else "no change",
                    if (gf_new) "GlobalFungi has a new release: confirm which UNITE build it uses (GF5 and GF6 both use UNITE 10.0, the build in use)." else "")

# ---- 3. GenBank: Canadian fungal ITS records (acquire/A02) --------------------
# Same search as acquire/A02_genbank_canada.R. The number of records in the
# last pull is on the "Total hits" line of its fetch log.
checks$gb <- safely("GenBank: Canadian fungal ITS records", "live query", {
  log_f <- file.path(raw, "snapshots", "genbank_fetch_log.txt")
  then <- if (file.exists(log_f)) {
    as.numeric(sub(".*:\\s*", "", grep("^Total hits", readLines(log_f), value = TRUE)[1]))
  } else NA_real_
  pulled <- if (file.exists(log_f))
    sub("^Fetch timestamp\\s*:\\s*", "", grep("^Fetch timestamp", readLines(log_f), value = TRUE)[1]) else "unknown"
  term <- paste('"Canada"[All Fields]', 'AND "Fungi"[Organism]',
                'AND ("internal transcribed spacer"[All Fields] OR "ITS"[All Fields])')
  now <- as.numeric(rentrez::entrez_search(db = "nuccore", term = term, retmax = 0L)$count)
  row("GenBank: Canadian fungal ITS records", "live query",
      sprintf("%s records (pulled %s)", format(then, big.mark = ","), pulled),
      sprintf("%s records", format(now, big.mark = ",")),
      compare_counts(then, now), "Pulled afresh at every update in any case.")
})

# ---- 4. GBIF specimen records (acquire/A06) -----------------------------------
# Same query as acquire/A06_gbif_specimens.R: country Canada, kingdom Fungi
# (GBIF taxon 5), no geospatial issue, preserved or living specimens. The
# number in the last download is read from GBIF's record of that download
# (its key is the zip file's name). Neither step needs a GBIF account.
checks$gbif <- safely("GBIF fungal specimen records", "download (new DOI each time)", {
  zip <- list.files(file.path(raw, "gbif"), pattern = "\\.zip$")
  key <- sub("\\.zip$", "", zip[1])
  meta <- get_json(paste0("https://api.gbif.org/v1/occurrence/download/", key))
  then <- as.numeric(meta$totalRecords)
  now <- as.numeric(get_json(paste0(
    "https://api.gbif.org/v1/occurrence/search?country=CA&taxonKey=5",
    "&hasGeospatialIssue=false&basisOfRecord=PRESERVED_SPECIMEN",
    "&basisOfRecord=LIVING_SPECIMEN&limit=0"))$count)
  row("GBIF fungal specimen records", "download (new DOI each time)",
      sprintf("%s records (download %s, doi:%s)", format(then, big.mark = ","),
              key, meta$doi),
      sprintf("%s records", format(now, big.mark = ",")),
      compare_counts(then, now),
      "A new GBIF download is made by hand for every update (it needs your GBIF account).")
})

# ---- 5. MycoCosm genome catalogue (acquire/A11) -------------------------------
# The catalogue has no versions, so the current list is downloaded to a
# temporary file and its number of genomes compared with the copy in use.
checks$myco <- safely("MycoCosm genome catalogue", "live list, no versions", {
  url <- paste0("https://mycocosm.jgi.doe.gov/ext-api/mycocosm/catalog/download-group",
                "?flt=&seq=all&pub=all&grp=fungi&srt=released&ord=desc")
  tmp <- tempfile(fileext = ".csv")
  on.exit(unlink(tmp), add = TRUE)
  r <- GET(url, write_disk(tmp, overwrite = TRUE), timeout(120))
  stop_for_status(r, task = "download the MycoCosm catalogue")
  count_rows <- function(f) nrow(utils::read.csv(f, check.names = FALSE))
  old_f <- file.path(raw, "mycocosm", "mycocosm_fungi_catalog.csv")
  then <- if (file.exists(old_f)) count_rows(old_f) else NA_real_
  now  <- count_rows(tmp)
  row("MycoCosm genome catalogue", "live list, no versions",
      sprintf("%s genomes", format(then, big.mark = ",")),
      sprintf("%s genomes", format(now, big.mark = ",")),
      compare_counts(then, now), "Downloaded afresh at every update in any case.")
})

# ---- 6. BioTIME (acquire/A07) -------------------------------------------------
# BioTIME's download link redirects to a file whose name carries the release
# (e.g. biotime_v2_rawdata_2025.rds). Only the server's reply is read; the
# file itself (about 170 MB) is not downloaded.
checks$biotime <- safely("BioTIME", "versioned release", {
  r <- HEAD("https://biotime.st-andrews.ac.uk/dl_request.php?dl=raw_rds",
            config(followlocation = 0L), timeout(60))
  now  <- basename(headers(r)$location %||% "")
  used <- list.files(file.path(raw, "biotime"), pattern = "\\.rds$")
  if (!nzchar(now)) stop("BioTIME's download link gave no file name.")
  row("BioTIME", "versioned release", paste(used, collapse = ", "), now,
      if (now %in% used) "no change" else "NEW",
      if (now %in% used) "" else "A new BioTIME release changes the file name that scripts/00_paths.R expects; using it needs a logged change to the script copy.")
})

# ---- 7. Live queries that are always pulled afresh ---------------------------
# These have no cheap "how many records now?" question to ask (most are many
# separate queries, one per genus or species), and every update pulls them
# afresh regardless, so they are listed without a check.
always <- c(
  "GenBank: worldwide host metadata per EcM genus (A09)",
  "GenBank: records per candidate genus, Table S4 (A10)",
  "GenBank: same-strain ITS of MycoCosm genomes (A08)",
  "BIEN plant list and NSR native status (A04)",
  "BIEN and GIFT growth forms (A04)",
  "VASCAN accepted plant names (A04)",
  "GBIF backbone matches of FungalRoot plant names (A03)")
checks$always <- do.call(rbind, lapply(always, function(s)
  row(s, "live query", "", "", "always refreshed")))

# ---- 8. Static published files: check by hand, rarely -------------------------
checks$static <- rbind(
  row("FungalTraits", "static published file", "FungalTraits 1.2", "", "check by hand"),
  row("FungalRoot", "static published file", "GBIF dataset 744edc21, version 232 (21 March 2023)", "", "check by hand"),
  row("BIEN2 modelled ranges", "static published files",
      "biendata.org range maps", "", "check by hand",
      "Ranges for host species not yet on disk are downloaded during the update run."))

# ---- 9. Layers that never change in the analysis -----------------------------
checks$fixed <- do.call(rbind, lapply(
  c("WorldClim 2.1", "AAFC ecoregions", "GADM 4.1 boundaries", "Natural Earth"),
  function(s) row(s, "static layer", "as in the manuscript", "", "not checked")))

# ---- Report -------------------------------------------------------------------
report <- do.call(rbind, checks)
rownames(report) <- NULL
report <- cbind(checked_on = format(Sys.Date()), compared_with = set_id, report)

cat("\n")
for (i in seq_len(nrow(report))) {
  r <- report[i, ]
  cat(sprintf("%-18s %s\n", paste0("[", r$status, "]"), r$source))
  if (nzchar(r$in_use)) cat(sprintf("%-18s   in use: %s\n", "", r$in_use))
  if (nzchar(r$now))    cat(sprintf("%-18s   now:    %s\n", "", r$now))
  if (nzchar(r$note))   cat(sprintf("%-18s   note:   %s\n", "", r$note))
}

out_dir <- file.path(project_root, "history", "source_checks")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
out <- file.path(out_dir, sprintf("source_check_%s.csv", format(Sys.Date())))
utils::write.csv(report, out, row.names = FALSE)
n_new <- sum(report$status == "NEW"); n_err <- sum(report$status == "ERROR")
cat(sprintf("\n%d source(s) NEW, %d could not be checked (ERROR).\n", n_new, n_err))
message("Saved: ", sub(paste0(project_root, "/"), "", out, fixed = TRUE))

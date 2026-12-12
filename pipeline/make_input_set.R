# =============================================================================
# make_input_set.R  --  Assemble one set of raw inputs for a pipeline run
# =============================================================================
#
# WHAT THIS DOES
# --------------
# Every run of the analysis reads its raw data from a folder called
# inputs/<set-id>/data_raw/. This script creates that folder. It knows two
# recipes:
#
#   manuscript  The exact raw inputs the manuscript used (GlobalFungi v5, the
#               manuscript's GenBank and other snapshots). Used once, for the
#               VALIDATION run that reproduced the manuscript's numbers.
#
#   update      The raw inputs for one dashboard update. Built from three
#               kinds of folder:
#                 * unchanged inputs, taken from the manuscript (climate,
#                   UNITE, FungalTraits, map layers, ...);
#                 * your hand downloads: a GlobalFungi release and a GBIF
#                   specimen download, which need a web page or your account;
#                 * EMPTY folders for every live query (GenBank, BIEN, NSR,
#                   GIFT, VASCAN, MycoCosm, ...). The update run is started
#                   with downloads switched on, and the manuscript's own
#                   scripts fill these folders with fresh pulls, because each
#                   script downloads whatever is missing. Starting empty is
#                   what makes every pull complete and fresh: some scripts
#                   (e.g. the worldwide GenBank step, A09) only ADD to an
#                   existing snapshot, so an old snapshot would be reused.
#
# How the files get there:
#   * Large folders that the pipeline only ever READS are not copied. The
#     script makes a "symbolic link": a small pointer that behaves like the
#     folder but takes no space. The manuscript keeps these folders read-only,
#     so nothing can change them through the pointer.
#   * Small folders that the pipeline is able to WRITE into are COPIED, so
#     that a run can never alter the manuscript's own files.
#   * The van Galen et al. folders are always left out (the dashboard does not
#     use them).
#
# HOW TO RUN (terminal, from the ECM_dashboard folder)
#   Rscript pipeline/make_input_set.R manuscript
#   Rscript pipeline/make_input_set.R update <update-id> <gf-release> <gbif-key>
#
#   Example, an update using GlobalFungi release 6 and a GBIF download whose
#   key is 0001234-270315123456789:
#   Rscript pipeline/make_input_set.R update 2027-03 6 0001234-270315123456789
#
# BEFORE AN UPDATE: hand downloads (the "downloads/" folder is not in git)
#   downloads/GlobalFungi/GF<release>/
#       GlobalFungi_<release>_SH_abundance_ITS1_ITS2.txt.gz  (or .txt)
#       GlobalFungi_<release>_sample_metadata.txt.gz         (or .txt)
#       the metadata description PDF (optional)
#     from the Downloads tab of https://globalfungi.com/app/GlobalFungi/.
#     A release is downloaded once and reused by later updates.
#   downloads/gbif/<gbif-key>.zip
#     a new GBIF download made with your account: the query is in
#     pipeline/UPDATE_PROCEDURE.md.
#
# WHAT YOU SHOULD SEE
#   One line per folder ("linked", "copied", "empty" or "hand download"), then
#   "Input set ready". The first use of a GlobalFungi release also decompresses
#   it and computes its checksums (several minutes for a 13 GB table).
# =============================================================================

args <- commandArgs(trailingOnly = TRUE)
recipe <- if (length(args) >= 1) args[[1]] else "manuscript"
if (!recipe %in% c("manuscript", "update"))
  stop("Unknown recipe '", recipe, "'. Use 'manuscript' or 'update'.")
if (recipe == "update" && length(args) < 4)
  stop("Usage: Rscript pipeline/make_input_set.R update <update-id> <gf-release> <gbif-key>")
set_id <- if (recipe == "update") args[[2]] else "manuscript"

# ---- Locations -------------------------------------------------------------
# The dashboard project root is the folder that contains ECM_dashboard.Rproj.
# The manuscript project is expected next to it (same parent folder).
project_root <- normalizePath(".")
if (!file.exists(file.path(project_root, "ECM_dashboard.Rproj")))
  stop("Run this from the ECM_dashboard folder (the one with ECM_dashboard.Rproj).")
manuscript_raw <- normalizePath(file.path(project_root, "..", "ECM_manuscript", "data_raw"),
                                mustWork = TRUE)
set_dir <- file.path(project_root, "inputs", set_id)
dest <- file.path(set_dir, "data_raw")
if (dir.exists(dest)) stop("Input set already exists: ", dest,
                           "\nDelete it first if you really want to rebuild it.")

# The record files kept at the top of data_raw/ (not data themselves).
top_files <- c("CHECKSUMS.csv", "DOWNLOAD_LOG.csv", "RETRIEVAL_DATES.csv",
               "DATA-DICTIONARY.md")
# Always left out: the dashboard excludes all van Galen et al. analyses.
excluded <- c("van_Galen_et_al_dark_taxa_code_and_data", "van_Galen_per_sample")

# ---- Which folders are linked, copied, refreshed or hand-downloaded ----------
if (recipe == "manuscript") {
  linked    <- c("GlobalFungi", "UNITE", "climate", "ecoregions", "fungalroot",
                 "fungaltraits", "gbif", "mycocosm", "natural_earth")
  copied    <- c("snapshots", "mycocosm_its", "genbank_genus_queries",
                 "admin_boundaries", "bien2_ranges", "biotime")
  refreshed <- character(0)
  by_hand   <- character(0)
} else {
  # Unchanged inputs, linked: static files the analysis only reads.
  linked    <- c("UNITE", "climate", "ecoregions", "fungalroot", "fungaltraits",
                 "natural_earth")
  # Unchanged inputs, copied. bien2_ranges is copied (not linked) because the
  # update run downloads the range of any NEW host species into it.
  copied    <- c("admin_boundaries", "bien2_ranges", "biotime")
  # Live queries: start EMPTY, filled with fresh pulls during the update run.
  #   snapshots/              GenBank Canada (A02), worldwide GenBank (A09),
  #                           BIEN/NSR, BIEN and GIFT growth forms, VASCAN
  #                           (A04), GBIF backbone name matches (A03)
  #   genbank_genus_queries/  GenBank records per candidate genus (A10)
  #   mycocosm_its/           same-strain ITS of MycoCosm genomes (A08)
  #   mycocosm/               MycoCosm genome catalogue (A11)
  refreshed <- c("snapshots", "genbank_genus_queries", "mycocosm_its", "mycocosm")
  # Your hand downloads.
  by_hand   <- c("GlobalFungi", "gbif")
}

# Safety check: every folder in the manuscript's data_raw/ must be assigned to
# exactly one group, so nothing is silently forgotten.
present <- list.dirs(manuscript_raw, full.names = FALSE, recursive = FALSE)
unassigned <- setdiff(present, c(linked, copied, refreshed, by_hand, excluded))
if (length(unassigned))
  stop("These data_raw folders are not assigned to a group in this script: ",
       paste(unassigned, collapse = ", "))

# ---- Update recipe: check the hand downloads BEFORE creating anything ---------
# Doing all the checks first means a missing file stops the script without
# leaving a half-built input set behind.
if (recipe == "update") {
  gf_release <- args[[3]]
  gbif_key   <- args[[4]]
  gf_dir <- file.path(project_root, "downloads", "GlobalFungi", paste0("GF", gf_release))
  gf_tables <- sprintf(c("GlobalFungi_%s_SH_abundance_ITS1_ITS2.txt",
                         "GlobalFungi_%s_sample_metadata.txt"), gf_release)
  for (f in gf_tables) {
    if (!file.exists(file.path(gf_dir, f)) && !file.exists(file.path(gf_dir, paste0(f, ".gz"))))
      stop("GlobalFungi file not found: ", file.path(gf_dir, f), "(.gz)\n",
           "Download it from the Downloads tab of https://globalfungi.com/app/GlobalFungi/")
  }
  gbif_zip <- file.path(project_root, "downloads", "gbif", paste0(gbif_key, ".zip"))
  if (!file.exists(gbif_zip))
    stop("GBIF download not found: ", gbif_zip,
         "\nSee pipeline/UPDATE_PROCEDURE.md for the GBIF query to run.")
}

dir.create(dest, recursive = TRUE)

# ---- Linked and copied folders (both recipes) --------------------------------
for (d in linked) {
  ok <- file.symlink(file.path(manuscript_raw, d), file.path(dest, d))
  if (!ok) stop("Could not link ", d)
  message("linked  ", d)
}
for (d in copied) {
  ok <- file.copy(file.path(manuscript_raw, d), dest, recursive = TRUE,
                  copy.date = TRUE)
  if (!ok) stop("Could not copy ", d)
  # Copies inherit the read-only setting of some source folders; make the
  # copies writable so a run behaves as it did in the manuscript project.
  # ("chmod -R u+w" = give the owner write permission, throughout the folder.)
  if (system2("chmod", c("-R", "u+w", shQuote(file.path(dest, d)))) != 0)
    stop("Could not make the copy of ", d, " writable")
  message("copied  ", d)
}

# ---- Manuscript recipe: copy the record files as they are ---------------------
if (recipe == "manuscript") {
  for (f in top_files) {
    if (!file.copy(file.path(manuscript_raw, f), dest, copy.date = TRUE))
      stop("Could not copy ", f)
    message("copied  ", f)
  }
}

# ---- Update recipe: empty folders, hand downloads, record files ---------------
if (recipe == "update") {

  # -- Empty folders for the live queries ------------------------------------
  for (d in refreshed) {
    dir.create(file.path(dest, d))
    message("empty   ", d, " (to be pulled afresh during the update run)")
  }

  # -- GlobalFungi: decompress once, link the files ---------------------------
  # The analysis reads the uncompressed tables. They are decompressed in the
  # downloads folder ONCE per release ("gunzip -k" keeps the original .gz),
  # then made read-only, so later updates can reuse them. The input set gets
  # a real GlobalFungi/ folder holding links to the individual files.
  for (f in gf_tables) {
    txt <- file.path(gf_dir, f)
    if (!file.exists(txt)) {
      message("decompressing ", basename(txt), ".gz (this can take several minutes)")
      if (system2("gunzip", c("-k", shQuote(paste0(txt, ".gz")))) != 0)
        stop("Could not decompress ", txt, ".gz")
      Sys.chmod(txt, "0444")   # read-only for everyone
    }
  }
  gf_files <- c(gf_tables, list.files(gf_dir, pattern = "\\.pdf$"))
  dir.create(file.path(dest, "GlobalFungi"))
  for (f in gf_files)
    if (!file.symlink(file.path(gf_dir, f), file.path(dest, "GlobalFungi", f)))
      stop("Could not link GlobalFungi file ", f)
  message("hand download  GlobalFungi release ", gf_release, " (linked from downloads/)")

  # Checksums of the GlobalFungi files, computed once per release and kept
  # next to the download (checksums.csv), because reading 13+ GB takes time.
  # A checksum (SHA-256) is a fingerprint of a file's contents: change one
  # byte and the fingerprint changes.
  gf_ck_file <- file.path(gf_dir, "checksums.csv")
  gf_ck <- if (file.exists(gf_ck_file)) utils::read.csv(gf_ck_file, stringsAsFactors = FALSE) else
    data.frame(file = character(0), bytes = numeric(0), sha256 = character(0))
  for (f in setdiff(gf_files, gf_ck$file)) {
    message("computing checksum of ", f)
    gf_ck <- rbind(gf_ck, data.frame(
      file = f, bytes = file.size(file.path(gf_dir, f)),
      sha256 = digest::digest(file.path(gf_dir, f), algo = "sha256", file = TRUE)))
  }
  utils::write.csv(gf_ck, gf_ck_file, row.names = FALSE)

  # -- GBIF: copy the download into the input set ------------------------------
  dir.create(file.path(dest, "gbif"))
  if (!file.copy(gbif_zip, file.path(dest, "gbif"), copy.date = TRUE))
    stop("Could not copy ", gbif_zip)
  message("hand download  GBIF download ", gbif_key)

  # -- Record files ------------------------------------------------------------
  # CHECKSUMS.csv: the manuscript's rows for every file carried over unchanged,
  # plus rows for the hand downloads. The live-query folders are empty now;
  # the update run adds their rows as it downloads (record_downloads(), in
  # scripts/00_helpers.R), and pipeline/register_inputs.R checks the result.
  ms_ck <- utils::read.csv(file.path(manuscript_raw, "CHECKSUMS.csv"), stringsAsFactors = FALSE)
  # Only files in the linked and copied folders inherit the manuscript's
  # records. (A hand-downloaded file can share a name with the manuscript's:
  # GlobalFungi's description PDF has the same name in every release.)
  here_now <- list.files(dest, recursive = TRUE, all.files = TRUE)
  carried  <- function(f) f %in% here_now & sub("/.*$", "", f) %in% c(linked, copied)
  ck <- ms_ck[carried(ms_ck$file), ]
  gf_rows <- gf_ck[gf_ck$file %in% gf_files, ]
  gf_rows$file <- file.path("GlobalFungi", gf_rows$file)
  gbif_row <- data.frame(file = file.path("gbif", basename(gbif_zip)),
                         bytes = file.size(gbif_zip),
                         sha256 = digest::digest(gbif_zip, algo = "sha256", file = TRUE))
  ck <- rbind(ck, gf_rows, gbif_row)

  # DOWNLOAD_LOG.csv: a new log for this update, starting with the hand
  # downloads. The date of a hand download is the date its file was saved
  # (for GlobalFungi, the compressed .gz file if there is one).
  saved_on <- function(f) {
    g <- paste0(f, ".gz")
    format(file.mtime(if (file.exists(g)) g else f), "%Y-%m-%d %H:%M:%S")
  }
  log <- rbind(
    data.frame(downloaded = vapply(file.path(gf_dir, basename(gf_rows$file)), saved_on,
                                   character(1), USE.NAMES = FALSE),
               source = paste0("Hand download: GlobalFungi release ", gf_release, " (Downloads tab)"),
               url = "https://globalfungi.com/app/GlobalFungi/", gf_rows),
    data.frame(downloaded = saved_on(gbif_zip),
               source = "Hand download: GBIF occurrence download of Canadian fungal specimens",
               url = paste0("https://www.gbif.org/occurrence/download/", gbif_key), gbif_row))

  # RETRIEVAL_DATES.csv: the manuscript's rows for files carried over (e.g.
  # BioTIME). Dates for this update's downloads are added by
  # pipeline/register_inputs.R, from the download log.
  ms_rd <- utils::read.csv(file.path(manuscript_raw, "RETRIEVAL_DATES.csv"), stringsAsFactors = FALSE)
  rd <- ms_rd[carried(ms_rd$file), ]

  # Written last, so that CHECKSUMS.csv is newer than every file listed in it
  # (record_downloads() treats any file changed after CHECKSUMS.csv as a new
  # download).
  utils::write.csv(rd, file.path(dest, "RETRIEVAL_DATES.csv"), row.names = FALSE)
  utils::write.csv(log, file.path(dest, "DOWNLOAD_LOG.csv"), row.names = FALSE)
  file.copy(file.path(manuscript_raw, "DATA-DICTIONARY.md"), dest, copy.date = TRUE)
  utils::write.csv(ck[order(ck$file), ], file.path(dest, "CHECKSUMS.csv"), row.names = FALSE)
  message("written CHECKSUMS.csv, DOWNLOAD_LOG.csv, RETRIEVAL_DATES.csv; copied DATA-DICTIONARY.md")
}
message("left out ", paste(excluded, collapse = ", "))

# ---- A short record of how this set was made ----------------------------------
info <- c(
  paste("recipe:", recipe),
  paste("set id:", set_id),
  paste("made:", format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")),
  paste("source of unchanged inputs:", manuscript_raw),
  paste("linked:", paste(linked, collapse = ", ")),
  paste("copied:", paste(c(copied, if (recipe == "manuscript") top_files), collapse = ", ")),
  paste("excluded:", paste(excluded, collapse = ", ")))
if (recipe == "update")
  info <- c(info,
    paste("pulled afresh during the update run:", paste(refreshed, collapse = ", ")),
    paste("GlobalFungi release:", gf_release),
    paste("GBIF download key:", gbif_key),
    "registered: no (run pipeline/register_inputs.R after the update run)")
writeLines(info, file.path(set_dir, "INPUT_SET.txt"))
message("Input set ready: ", dest)

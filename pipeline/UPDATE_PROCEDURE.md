# How to run a dashboard update

An update re-runs the manuscript's analysis (the frozen copy in `scripts/`) on
the newest data, and records the results. In outline:

1. Check whether the sources have anything new.
2. Download the two sources that need you: GlobalFungi and GBIF.
3. Assemble the update's raw inputs (the "input set").
4. Run the analysis with downloads switched on. The scripts pull GenBank,
   BIEN, NSR, GIFT, VASCAN and MycoCosm afresh as they go.
5. Check, date and lock the raw inputs.
6. Record the key numbers and rebuild the website's data.

```mermaid
flowchart TD
    C["check_sources.R\nwhat is new?"]
    D["Your hand downloads\ndownloads/GlobalFungi/GF&lt;n&gt;/\ndownloads/gbif/&lt;key&gt;.zip"]
    M["make_input_set.R update\nassembles inputs/&lt;id&gt;/data_raw"]
    R["run_update.R ... fetch\nruns the analysis; fills the\nempty folders with fresh pulls"]
    G["register_inputs.R\nchecksums, dates, read-only"]
    U["history/updates.csv\none row, by hand"]
    H["record_history.R\nkey numbers into history/"]
    B["build_site_data.R\nwebsite data"]
    C --> D --> M --> R --> G --> U --> H --> B
```

The order of steps 4 and 5 differs from the first draft of the plan, where
registration came before the run. The manuscript's scripts download each live
source at the point where they need it (some downloads need a list the
analysis has just built, such as the host species to ask BIEN about). The raw
inputs are therefore complete only once the run has finished, so registration
comes after it.

---

## Before you start

- **Where:** every command below is typed in a terminal (macOS Terminal, or
  the Terminal tab in RStudio), from the `ECM_dashboard` folder. To get
  there: `cd ~/Documents/claude_code/research/ECM_dashboard`
- **NCBI key:** `ENTREZ_KEY` must be in `~/.Renviron` (a free key from
  <https://www.ncbi.nlm.nih.gov/account/>). The update run stops at once
  without it.
- **Disk space:** about 30 GB free for a new GlobalFungi release. That covers
  the compressed download plus the decompressed tables, which are about 13 GB
  for GF5.
- **Time:** the analysis run takes several hours (the manuscript's took
  4 h 36 min without downloads; fresh pulls add more).
- **Update id:** choose a short name for the update, such as `2027-03`. It
  names the input set (`inputs/2027-03/`) and the run (`runs/2027-03/`).

---

## Step 1 — Check the sources

```bash
Rscript pipeline/check_sources.R
```

- **What it does:** asks each source whether it has changed since the last
  update's inputs. It downloads nothing to keep.
- **What you should see:** one line per source marked `[NEW]`,
  `[no change]`, `[always refreshed]`, `[check by hand]` or `[not checked]`,
  then `Saved: history/source_checks/source_check_<date>.csv`.
- **Decide:** if nothing important is `[NEW]`, an update may not be worth
  running yet. If GlobalFungi is `[NEW]`, follow the `UNITE` line's note:
  confirm which UNITE build the new release uses. A different UNITE build is
  a change of method, not only of data, and needs a logged change to
  `scripts/` (see `CHANGES_FROM_MANUSCRIPT.md`).

## Step 2 — Download GlobalFungi (only for a new release)

1. Open <https://globalfungi.com/app/GlobalFungi/> in a browser and go to the
   **Downloads** tab.
2. Download the SH abundance table (ITS1 and ITS2), the sample metadata table,
   and the metadata description PDF.
3. Put them in `downloads/GlobalFungi/GF<n>/`, where `<n>` is the release
   number (for GF6: `downloads/GlobalFungi/GF6/`). Leave the tables
   compressed (`.gz`). Their names must be:
   - `GlobalFungi_<n>_SH_abundance_ITS1_ITS2.txt.gz`
   - `GlobalFungi_<n>_sample_metadata.txt.gz`

   If the website names them differently, rename them to these names.
4. **What you should see:** two `.gz` files and a PDF in that folder.

A release is downloaded once. Later updates reuse it until GlobalFungi
publishes the next one.

## Step 3 — Make a new GBIF download

GBIF downloads need your GBIF account, so this step is yours. Each one gets
its own DOI (a permanent identifier), which the deposit cites.

**Option A, on the GBIF website.** Go to <https://www.gbif.org/occurrence/search>,
set these filters, then choose **Download → Simple**:

| Filter | Value |
|---|---|
| Country or area | Canada |
| Scientific name | Fungi (the kingdom) |
| Basis of record | Preserved specimen; Living specimen |
| Geospatial issue | No geospatial issues |

**Option B, in the R console** (reads your GBIF account from `~/.Renviron`:
`GBIF_USER`, `GBIF_PWD`, `GBIF_EMAIL`). This is the manuscript's own query,
from `scripts/acquire/A06_gbif_specimens.R`:

```r
key <- rgbif::occ_download(
  rgbif::pred("country", "CA"),
  rgbif::pred("HAS_GEOSPATIAL_ISSUE", FALSE),
  rgbif::pred("taxonKey", 5),                          # kingdom Fungi
  rgbif::pred_in("BASIS_OF_RECORD", c("PRESERVED_SPECIMEN", "LIVING_SPECIMEN")),
  format = "SIMPLE_CSV")
rgbif::occ_download_wait(key)                          # waits until GBIF has built it
rgbif::occ_download_get(key, path = "downloads/gbif")  # saves <key>.zip
key                                                    # prints the key
```

Either way:

1. Save the zip as `downloads/gbif/<key>.zip`, where `<key>` is the download
   key GBIF shows (it looks like `0017649-260226173443078`). Do not rename it:
   the scripts find the download by its key.
2. Note the download's DOI, shown on its GBIF page.
3. **What you should see:** one `.zip` in `downloads/gbif/` named by its key.

## Step 4 — Assemble the input set

```bash
Rscript pipeline/make_input_set.R update <update-id> <gf-release> <gbif-key>
```

Example: `Rscript pipeline/make_input_set.R update 2027-03 6 0001234-270315123456789`

- **What it does:** creates `inputs/<update-id>/data_raw/`.
  - The unchanged inputs (climate, UNITE, FungalTraits, map layers) are
    linked or copied from the manuscript.
  - Your two downloads are added.
  - Every live-query folder starts empty.
  - The first time a GlobalFungi release is used, its tables are decompressed
    and their checksums computed. That takes several minutes.
- **What you should see:** one line per folder (`linked`, `copied`, `empty`,
  `hand download`), then `Input set ready`.
- **If it stops** with "file not found", one of the downloads from steps 2–3
  is missing or misnamed. Nothing has been created yet, so fix the name and
  run the command again.

## Step 5 — Run the analysis with fresh pulls

```bash
caffeinate -i Rscript pipeline/run_update.R <update-id> <update-id> <gf-release> fetch
```

Example: `caffeinate -i Rscript pipeline/run_update.R 2027-03 2027-03 6 fetch`

- **What it does:** creates `runs/<update-id>/` and runs the whole analysis
  in it. The update id appears twice: the first is the run's name and the
  second is the input set's.
  - `fetch` switches downloads on. Each script that finds its raw file
    missing downloads it, and records the download's checksum and date in
    the input set.
  - `caffeinate -i` is a macOS command that keeps the computer from sleeping
    until the run ends.
- **What you should see:** `Run folder ready`, then (hours later)
  `run_all.R finished with status 0 (0 means success)`. Progress is written
  to `runs/<update-id>/repro/run_stdout.log`. Its error messages are written
  to `run_stderr.log` in the same folder.
- **If it fails part-way:** read the end of `run_stderr.log`.
  1. Delete the run folder: `rm -rf runs/<update-id>`
  2. Run the same command again.

  Downloads already completed stay in the input set and are not repeated.

## Step 6 — Register the raw inputs

```bash
Rscript pipeline/register_inputs.R <update-id>
```

- **What it does:**
  1. Reads every raw file again and checks it against its recorded checksum.
     A checksum is a fingerprint of the file's contents, so any change to a
     file shows up.
  2. Adds retrieval dates for every file downloaded for this update.
  3. Makes the input set read-only, so no file in it can be changed or
     deleted unless you first unlock it on purpose.
- **What you should see:** a count of files per folder, the GlobalFungi
  release and the GenBank pull date (needed in step 7), then
  `Registered: <update-id> (now read-only)`. It takes several minutes.
- **If it stops with "PROBLEM":** a file changed after it was recorded, or
  went missing. Nothing has been changed. Find out why before going on.

## Step 7 — Add the update to history/updates.csv

Open `history/updates.csv` (in RStudio, or any text editor) and add one row
for the update, following the baseline row:

| Column | What to enter |
|---|---|
| `update_id` | the update id |
| `version` | the dashboard version: the previous row's number plus 1 (the baseline is `1`). The top tile of the website shows it |
| `data_date` | the GenBank pull date printed in step 6 |
| `label` | e.g. `Update March 2027` |
| `globalfungi_release` | the release number, e.g. `6` |
| `genbank_pulled` | the GenBank pull date printed in step 6 |
| `method_version` | `ECM_manuscript commit 4983b1a` plus any D-numbers added since (see `CHANGES_FROM_MANUSCRIPT.md`) |
| `borealis_version` | the deposit version, once known (leave empty until then) |
| `note` | anything a reader should know, e.g. the GBIF download DOI |

## Step 8 — Record the key numbers

```bash
Rscript pipeline/record_history.R <update-id> runs/<update-id>/data_derived
```

- **What it does:** computes the dashboard's key numbers from the run and
  adds them to `history/key_outputs.csv`.
- **What you should see:** `Recorded 23 key outputs for <update-id>`. 23 is
  the current number of key numbers.

## Step 9 — Rebuild the website's data

```bash
Rscript pipeline/build_site_data.R runs/<update-id>
```

- **What it does:** writes the website's data files (`site/data/`) from this
  run, including the history.
- **What you should see:** the script's progress messages, ending without an
  error. Then view the site locally to check it.

## Step 10 — Publish

The Borealis deposit and the website update are not built yet. See the plan,
sections 5 and 6. They are done only after you have confirmed each step.

---

## What is pulled afresh at each update

| Source | Script | Folder in the input set |
|---|---|---|
| GenBank, Canadian fungal ITS records | A02 | `snapshots/` |
| GenBank, worldwide host metadata per EcM genus | A09 | `snapshots/` |
| GenBank, records per candidate genus (Table S4) | A10 | `genbank_genus_queries/` |
| GenBank, same-strain ITS of MycoCosm genomes | A08 | `mycocosm_its/` |
| MycoCosm genome catalogue | A11 | `mycocosm/` |
| BIEN plant list and NSR native status; BIEN and GIFT growth forms; VASCAN names | A04 | `snapshots/` |
| GBIF backbone matches of FungalRoot plant names | A03 | `snapshots/` |
| BIEN2 range maps, only for host species new since the manuscript | A05 | `bien2_ranges/` |
| GlobalFungi (new release) and GBIF specimens | by hand | `GlobalFungi/`, `gbif/` |

Unchanged from the manuscript: UNITE, FungalTraits, FungalRoot archive,
BioTIME, WorldClim, AAFC ecoregions, GADM and Natural Earth. A new BioTIME
release, or a new UNITE build, would need a logged change to `scripts/`,
because their file names are fixed there.

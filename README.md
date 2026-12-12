# EcM fungal data shortfalls in Canada: living dashboard

Pipeline and website for the living companion dashboard to *An assessment of
biodiversity data shortfalls for ectomycorrhizal fungi in Canada*. It
re-runs the paper's analyses on newly available source data, and tracks how
each shortfall changes over time.

> **Version 1** shows the paper's own results (the 2026 baseline). The one-time
> validation run passed (see `VALIDATION.md`). The first update with newer
> source data will be version 2.
>
> **Live site**: <https://pitherj.github.io/EcMF_shortfalls_dashboard/>

**Paper authors**: Isaac Eckert, Justine Karst, Monika S. Fischer, Stephanie N.
Kivlin, Clara Qin, Brontë R. Shelton, Diego A. Yusta Belsham, and Jason Pither

**Dashboard and script author**: Jason Pither, with assistance from Claude
(Anthropic)

**Contact**: Jason Pither — jason.pither@ubc.ca |
[ORCID](https://orcid.org/0000-0002-7490-6839) | Irving K. Barber Faculty of
Science, The University of British Columbia, Kelowna, BC, Canada

---

## Background

The paper measures seven biodiversity data shortfalls (Hortal et al. 2015) for
ectomycorrhizal (EcM) fungi in Canada, using data as they stood in 2026. Its
code and data are archived on Borealis as a fixed baseline.

This project keeps those results current. It runs a **frozen copy** of the
paper's analysis code on the newest source data: new GlobalFungi releases, and
fresh pulls from GenBank and the other query-based sources. It then publishes
the results as a website. Each update is archived as a new version of a
separate Borealis dataset.

The copy is checked **once**: run on the paper's own inputs, it must reproduce
the paper's archived results (the **validation run**). Updates are not
re-validated. Differences between an update and the paper then reflect new
data, not a change in method.

| Shortfall | What is missing | Dashboard page |
|---|---|---|
| **Wallacean** | Knowledge of where species occur | Geography, climate & host plants |
| **Hutchinsonian** | Samples from many of Canada's climates and environments | Geography, climate & host plants |
| **Eltonian** | Known fungal partners for most host plant species | Geography, climate & host plants |
| **Linnean** | Formal names for many species | Naming, traits & genomes |
| **Prestonian** | Abundance through time | Naming, traits & genomes |
| **Darwinian** | Genome data | Naming, traits & genomes |
| **Raunkiæran** | Trait and function data | Naming, traits & genomes |

**Abbreviations**: EcM = ectomycorrhizal; SH = UNITE species hypothesis; GF =
GlobalFungi.

---

## Quick start

All commands are run in a terminal, from this folder (the one containing
`ECM_dashboard.Rproj`). The manuscript project must sit next to it, at
`../ECM_manuscript`.

```bash
Rscript -e 'renv::restore()'
```

```bash
Rscript pipeline/make_input_set.R manuscript
```

```bash
Rscript pipeline/run_update.R validation manuscript 5 validate
```

```bash
Rscript pipeline/build_site_data.R
```

1. `renv::restore()` installs the exact R package versions listed in
   `renv.lock`. It is quick if they are already in your renv cache.
2. `make_input_set.R manuscript` assembles the paper's raw inputs in
   `inputs/manuscript/data_raw/`. Large read-only folders are linked rather
   than copied, and the van Galen et al. folders are left out.
3. `run_update.R ... validate` runs the whole analysis in
   `runs/validation/` (several hours), then compares every output with the
   paper's reproducibility baseline. The report is
   `runs/validation/repro/verify_report.txt`.
4. `build_site_data.R` writes the website's data files to `site/data/`. With
   no arguments it reads the manuscript's deposit staging folder
   (`../ECM_borealis_staging`), which holds the 2026 baseline.

The built website, including its data files, figures and supplementary methods,
is on the `gh-pages` branch. The `main` branch holds code and documentation.

To view the site, serve the `site/` folder with any local web server, e.g.
`python3 -m http.server 8744 --directory site`, then open
<http://localhost:8744>.

---

## Pipeline workflow

```mermaid
flowchart TD
    M["../ECM_manuscript/data_raw\npaper's raw inputs"]
    A["make_input_set.R\nassembles one input set"]
    I["inputs/&lt;set&gt;/data_raw"]
    R["run_update.R\nruns scripts/run_all.R in a run folder"]
    S["scripts/\nfrozen copy of the paper's code"]
    O["runs/&lt;run&gt;/data_derived\nanalysis outputs"]
    V["99_verify_reproducibility.R\nvalidation only"]
    K["key_outputs.R\ndefines the key numbers"]
    H["record_history.R\nadds an update's key numbers"]
    HF["history/updates.csv\nhistory/key_outputs.csv"]
    B["build_site_data.R\nbuilds the website data"]
    W["site/\nthe website"]
    M --> A --> I --> R
    S --> R --> O
    O --> V
    O --> H
    K --> H --> HF
    O --> B
    K --> B
    HF --> B --> W
```

Each run folder (`runs/<run-id>/`) is marked as its own project root, so the
unchanged scripts read and write only inside it. Validation and update runs
can therefore never mix their outputs.

The diagram shows the validation run. An **update** adds three things,
described step by step in [`pipeline/UPDATE_PROCEDURE.md`](pipeline/UPDATE_PROCEDURE.md):

1. `check_sources.R` reports which sources have new data.
2. `make_input_set.R update` assembles the update's inputs: the new
   GlobalFungi release and GBIF download (both downloaded by hand), and
   empty folders for every live query. The run is started with downloads
   switched on, so the scripts fill those folders with fresh pulls.
3. `register_inputs.R` runs after the update run. It checks every raw file
   against its checksum, records retrieval dates, and makes the inputs
   read-only.

---

## Prerequisites

### Software

| Tool | Version | Purpose | Install |
|---|---|---|---|
| R | 4.5 (developed on 4.5.2) | Core language | [r-project.org](https://www.r-project.org) |
| ITSx | ≥ 1.1 (developed on 1.1.3) | Extracts ITS regions from GenBank sequences | <https://microbiology.se/software/itsx/>; put `ITSx` and its HMM-profile folder on `PATH` |
| HMMER | 3.x | ITSx's back end | `brew install hmmer` (macOS) / `sudo apt install hmmer` (Ubuntu) |
| vsearch | ≥ 2.x | SH assignment by sequence matching | `brew install vsearch` (macOS) / `sudo apt install vsearch` (Ubuntu) |
| awk, grep, wc | any | Fast scans of the large GlobalFungi table | Pre-installed on macOS and Linux |
| Python 3 | any | Optional: a local web server to view the site | Pre-installed on macOS |

### R packages

Managed with `renv`. `renv.lock` is the manuscript's lock file, with packages
added for drawing the website's maps only (listed in
`CHANGES_FROM_MANUSCRIPT.md`, D4). No analysis package version differs from
the paper's.

### Raw data

The validation run uses the paper's raw inputs from `../ECM_manuscript/data_raw/`.
Its data dictionary (`../ECM_manuscript/data_raw/DATA-DICTIONARY.md`) says how
each was obtained. The WorldClim raster for the website's climate maps is read
from the same place, because its licence forbids redistribution.

New GlobalFungi releases are downloaded **by hand** from the Downloads tab of
<https://globalfungi.com/app/GlobalFungi/>. The download links are created
afresh for each visit, so a script cannot fetch them. The release currently
live can be checked with <https://globalfungi.com/api/v1/release>.

### API keys (updates only, not the validation run)

| Variable | Service | Used for |
|---|---|---|
| `ENTREZ_KEY` | NCBI | Fresh GenBank pulls (recommended; raises the rate limit) |
| `GBIF_USER`, `GBIF_PWD`, `GBIF_EMAIL` | GBIF | A new GBIF specimen download, if you make it from R rather than the GBIF website (you make this download yourself; the pipeline does not) |

Store keys in `~/.Renviron`, outside the project, never in it.

---

## Project structure

```
ECM_dashboard/
├── README.md                       # this file
├── LICENSE                         # MIT licence, for the code
├── CHANGES_FROM_MANUSCRIPT.md      # every change to the frozen script copy (D1–D5)
├── VALIDATION.md                   # result of the one-time reproduction check
├── ECM_dashboard.Rproj             # marks the project folder
├── .Rprofile, renv.lock, renv/     # restore the exact package versions
├── scripts/                        # frozen copy of the paper's scripts (commit 4983b1a)
├── pipeline/
│   ├── UPDATE_PROCEDURE.md         # how to run an update, step by step
│   ├── check_sources.R             # reports which sources have new data
│   ├── make_input_set.R            # assembles a set of raw inputs
│   ├── run_update.R                # runs the analysis in its own run folder
│   ├── register_inputs.R           # checks, dates and locks an update's raw inputs
│   ├── key_outputs.R               # defines the key numbers (shared by the two below)
│   ├── record_history.R            # adds an update's key numbers to history/
│   └── build_site_data.R           # writes the website's data files
├── history/
│   ├── updates.csv                 # one row per update (dates, versions)
│   ├── key_outputs.csv             # one row per update × key number
│   └── source_checks/              # one report per run of check_sources.R
├── site/                           # the website
│   ├── index.html                  # Geography, climate & host plants
│   ├── sample.html                 # Where to sample next
│   ├── other.html                  # Naming, traits & genomes
│   ├── trends.html                 # Changes over time
│   ├── methods.html                # Data & methods
│   ├── methods/SM1.html            # NOT on main: the paper's supplementary methods
│   ├── js/, css/, assets/
│   ├── figures/                    # NOT on main: figures from the paper's deposit
│   └── data/                       # NOT on main: built by build_site_data.R
├── downloads/                      # NOT in git: your hand downloads (GlobalFungi, GBIF)
├── inputs/                         # NOT in git: raw input sets
└── runs/                           # NOT in git: one folder per run
```

---

## Key outputs

| File | Description |
|---|---|
| `runs/<run-id>/data_derived/` | All analysis outputs of one run, laid out as in the paper's deposit |
| `runs/validation/repro/verify_report.txt` | Comparison of the validation run with the paper's results |
| `history/key_outputs.csv` | Every key number at every update (feeds "Changes over time") |
| `site/` | The website |

---

## Documentation

| File | Contents |
|---|---|
| `VALIDATION.md` | Result of the one-time check that the script copy reproduces the paper |
| `pipeline/UPDATE_PROCEDURE.md` | How to run a dashboard update, step by step |
| `CHANGES_FROM_MANUSCRIPT.md` | How the script copy differs from the paper's code, and the expected validation differences |
| `scripts/README.md` | The paper's pipeline, script by script |
| `../ECM_manuscript/data_raw/DATA-DICTIONARY.md` | How each raw input was obtained |

---

## How to cite

**Paper**: Eckert I, Karst J, Fischer MS, Kivlin SN, Qin C, Shelton BR, Yusta
Belsham DA, Pither J. An assessment of biodiversity data shortfalls for
ectomycorrhizal fungi in Canada. Preprint:
<https://ecoevorxiv.org/repository/view/14029/>. [TODO: journal reference
once published]

**Dashboard archive**: [TODO: Borealis DOI of the dashboard dataset, once
created]

---

## License

- **Code** (`scripts/`, `pipeline/`, `site/` code, documentation): MIT.
  See `LICENSE`.
- **Data and figures** (run outputs, `history/`, `site/data/`, `site/figures/`):
  [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/). The
  NonCommercial term is inherited from FungalRoot and the GBIF occurrence
  download.

---

## Acknowledgments

The paper is the product of a working group supported by the
[Canadian Institute for Ecology and Evolution](https://www.ciee-icee.ca).

---

## References

Hortal J, de Bello F, Diniz-Filho JAF, Lewinsohn TM, Lobo JM, Ladle RJ (2015).
Seven shortfalls that beset large-scale knowledge of biodiversity. *Annual
Review of Ecology, Evolution, and Systematics* 46: 523–549.

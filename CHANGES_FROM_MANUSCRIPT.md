# Changes from the manuscript pipeline

`scripts/` is a copy of `scripts/` from the manuscript project
(`ECM_manuscript`, GitHub `pitherj/Canada_ecto_shortfalls`) at git commit
**`4983b1a`**, taken on 2026-12-11 with `git archive`. `renv.lock`,
`renv/activate.R`, `renv/settings.json` and `.renvignore` come from the same
commit. As a result, the R package versions are identical to the manuscript's.

Every change to the copy is listed here and marked in the code with a comment
starting `DASHBOARD CHANGE` and its number. The validation run was done
once (see `VALIDATION.md`) and is not repeated after later changes; each
change made after it keeps the manuscript's behaviour as its default, so
that the copy still computes the manuscript's numbers from the manuscript's
inputs.

| No. | Files | Change | Why |
|---|---|---|---|
| D1 | `analysis/11_linnean_dark_diversity_map.R` (deleted); `analysis/10_linnean.R`; `run_all.R`; `00_paths.R`; `preflight_check.R`; `scripts/README.md` | All use of the van Galen et al. (2025) data removed: script 11 (Figure S1, the dark-diversity map) deleted; in script 10, the two values `vangalen_n` and `vangalen_pct` and the file read that fed them removed; the van Galen input paths and the Figure S1 output paths removed. | The dashboard does not use or refer to the van Galen et al. data (decision 2026-12-11). |
| D2 | `00_paths.R` | The GlobalFungi file names are built from the environment variable `ECM_GF_RELEASE` (default `5`) instead of being fixed to release 5. | Lets one run use a newer GlobalFungi release while the default reproduces the manuscript. |
| D3 | `run_all.R` | `analysis/26_sensitivity_read_threshold.R`, `diagnostics/genbank_location_summary.R` and `diagnostics/its1_exclusion_check.R` removed from the run list (the files remain). | These are checks reported in the paper's supplement, not dashboard outputs. They can be run by hand. |
| D5 | `00_paths.R` | The GBIF download's file name is read from the environment variable `ECM_GBIF_ZIP` (default: the manuscript's download, `0017649-260226173443078.zip`) instead of being fixed. Added 2026-12-11, after the validation run. | Each update uses a new GBIF download, whose file is named by its own GBIF key. The default leaves the manuscript's behaviour unchanged. |

## Expected differences in the validation run

Compared with the manuscript's reproducibility baseline, the validation run
should differ **only** in the absence of outputs produced by the removed
steps:

- Figure S1 (both colour and grey versions) and any files written by script 11;
- the values `vangalen_n` and `vangalen_pct`;
- outputs of script 26 and of the two diagnostics scripts.

Any other difference means the copy does not compute the same thing as the
manuscript, and must be explained before the copy is used for updates.

**Outcome (11 December 2026):** passed. Two further differences were found
and explained, neither a change in a result: Figure 5 is absent because it
was assembled by hand in the manuscript, not by a script; and the figure
files differ in edge smoothing because a different PNG drawing engine was
used. See `VALIDATION.md`.

## Additions to `renv.lock` (not changes to the analysis)

| No. | Change | Why |
|---|---|---|
| D4 | Packages added to `renv.lock` on 2026-12-11: `rmapshaper`, `V8`, `rnaturalearthhires`, and their dependencies (`geojsonsf`, `geometries`, `jsonify`, `rapidjsonr`, `sfheaders`, `sp`), plus R's bundled "recommended" packages that the snapshot now lists explicitly (`boot`, `cluster`, `mgcv`, `nnet`, `rpart`, `spatial`, `survival`). No package was removed and no version changed. | Used only by `pipeline/build_site_data.R` to draw the website's maps. The analysis scripts do not load them. |

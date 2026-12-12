# One-time validation of the frozen script copy

**Date:** 11 December 2026
**Run:** `Rscript pipeline/run_update.R validation manuscript 5 validate`
(run folder `runs/validation/`, not kept in git)
**Inputs:** the manuscript's own raw inputs (input set `manuscript`:
GlobalFungi release 5 and the stored GenBank and other snapshots)
**Compared against:** the manuscript's reproducibility baseline
(`ECM_manuscript/repro/baseline_*.csv`), which describes the deposited outputs
of `ECM_manuscript` commit `4983b1a`.

## Result: passed (every number reproduced)

The comparison script (`99_verify_reproducibility.R`) prints "FAIL" because it
flags anything not byte-for-byte identical. Every flagged item is explained
below, and none is a change in a computed result.

### Numbers

| Count | What it counts | Expected? |
|---|---|---|
| 474 | tracked numbers in the manuscript's baseline | — |
| 409 | numbers reproduced exactly | yes |
| 0 | numbers that changed | yes |
| 65 | numbers not produced | yes: all come from parts deliberately left out (below) |

The 65 numbers not produced:

- 45 `rt1_…`, `rt2_…`, `rt5_…` values: the read-threshold sensitivity check
  (script 26), not run (change D3).
- 18 diagnostic values (9 from `genbank_location_summary`, 9 `diag_…`): the
  two diagnostic scripts, not run (D3).
- 2 values, `vangalen_n` and `vangalen_pct`: the van Galen et al. comparison,
  removed (D1).

### Data files

- 108 of 157 tracked files are byte-for-byte identical.
- One text file differs: `data_derived/values/linnean_values.csv`. The only
  difference is the two removed van Galen rows (D1).
- 15 files are missing, all expected: the outputs of script 26 and of the two
  diagnostics (D3); Figure S1 (van Galen, D1); and Figure 5, which is
  assembled by hand and never made by a script (manuscript README).
- 3 spatial files (`.gpkg`) differ in bytes but not in size. They were rebuilt
  and carry a new creation time.

### Figures

30 figure files differ. Their pixel dimensions are identical, but they are
not identical pixel for pixel: between 7% and 35% of pixels differ in the
colour versions, by an average of 1–6 on a 0–255 scale. An image of the
differences shows they lie only along edges (text, outlines, tile borders),
not in what is plotted. All underlying numbers are identical (above).

The cause is the PNG drawing engine. The deposited figures carry Apple's
colour profile, which shows they were drawn by macOS's own engine (Quartz).
The validation figures were drawn by a different engine (Cairo), almost
certainly because the run was launched as a background process. The two
engines smooth edges slightly differently. The figure code itself is
unchanged.

### Dashboard key numbers

All 23 key numbers the dashboard reports were computed from both this run and
the manuscript's deposited outputs: all 23 are identical.

## Consequence

The frozen copy computes everything exactly as the manuscript does. This check
is done once; later updates are not re-validated. Any later change to the
copy is logged in `CHANGES_FROM_MANUSCRIPT.md`.

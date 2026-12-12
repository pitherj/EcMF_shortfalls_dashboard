# =============================================================================
# key_outputs.R  --  The dashboard's key outputs, defined in ONE place
# =============================================================================
#
# WHAT THIS DOES
# --------------
# Defines one function, compute_key_outputs(), that reads a data_derived/
# folder (from the manuscript deposit, or from a dashboard run) and returns a
# table of the dashboard's key outputs: one row per number.
#
# Two other scripts use it, so they can never disagree:
#   * pipeline/record_history.R   adds the numbers to history/key_outputs.csv,
#                                 which feeds the "Changes over time" page;
#   * pipeline/build_site_data.R  puts the same numbers on the shortfall tiles.
#
# EVERY SHORTFALL IS REPORTED AS A SHORTFALL
#   Each output with kind = "shortfall" counts what is MISSING (for example,
#   host plant species with NO recorded fungal partner). Its value is a
#   percentage, with the count of missing items (numerator) and the total
#   (denominator) kept alongside. A few outputs with kind = "context" are plain
#   counts of data volume (e.g. sampling locations); they are shown as context,
#   never as a shortfall.
#
# Sourcing this file runs nothing.
# =============================================================================

compute_key_outputs <- function(DD) {
  # ---- small readers -------------------------------------------------------
  rd <- function(rel) {
    p <- file.path(DD, rel)
    if (!file.exists(p)) stop("Missing input: ", p)
    suppressWarnings(readr::read_csv(p, show_col_types = FALSE))
  }
  # value for one exact metric string in a metric/value summary table
  gv <- function(df, m) {
    x <- df$value[trimws(df$metric) == m]
    if (length(x) == 0) stop("Metric not found: ", m)
    suppressWarnings(as.numeric(x[[1]]))
  }
  # value for one key in a values/*.csv key/label/value table
  kv <- function(df, k) {
    x <- df$value[df$key == k]
    if (length(x) == 0) stop("Key not found: ", k)
    suppressWarnings(as.numeric(x[[1]]))
  }

  linn <- rd("linnean/linnean_summary.csv")
  pres <- rd("prestonian/prestonian_summary.csv")
  darw <- rd("darwinian/darwinian_summary.csv")
  dsh  <- rd("darwinian/darwinian_sh_summary.csv")
  rcov <- rd("raunkiaeran/raunkiaeran_trait_coverage.csv")
  hcnt <- rd("hutchinsonian/hutchinsonian_ecozone_sample_counts.csv")
  hval <- rd("values/hutchinsonian_values.csv")
  wval <- rd("values/wallacean_values.csv")
  tab3 <- rd("tables/table_3.csv")
  cps  <- rd("wallacean/wallacean_cells_per_species.csv")
  elts <- rd("eltonian/eltonian_summary.csv")
  pcnf <- rd("eltonian/eltonian_pair_confidence.csv")

  # ---- one row per output --------------------------------------------------
  # row(): build one output. value = 100 * numerator / denominator unless a
  # value is given directly (when the source reports only a percentage).
  rows <- list()
  row <- function(shortfall, id, label, num, den, value = NULL, kind = "shortfall",
                  unit = "%") {
    if (is.null(value)) value <- if (unit == "%") 100 * num / den else num
    rows[[length(rows) + 1]] <<- data.frame(
      shortfall = shortfall, output_id = id, label = label, kind = kind,
      value = round(value, 2), numerator = num, denominator = den, unit = unit)
  }

  # Wallacean: where species have been recorded
  t3 <- function(lv, col) tab3[[col]][tab3$level == lv][[1]]
  row("Wallacean", "wall_sh_lt30",
      "SH codes recorded in fewer than 30 grid cells in Canada (GlobalFungi)",
      t3("sh_code", "lt_can"), t3("sh_code", "n"))
  row("Wallacean", "wall_sp_single",
      "Named species recorded in only one grid cell in Canada (GlobalFungi)",
      sum(cps$n_canada == 1), nrow(cps))
  row("Wallacean", "loc_all", "Unique sampling locations (GlobalFungi + GenBank)",
      kv(wval, "locations_combined"), NA, kind = "context", unit = "count")
  row("Wallacean", "loc_gf", "Unique sampling locations (GlobalFungi)",
      kv(wval, "locations_globalfungi"), NA, kind = "context", unit = "count")
  row("Wallacean", "loc_gb", "Unique sampling locations (GenBank)",
      kv(wval, "locations_genbank"), NA, kind = "context", unit = "count")

  # Hutchinsonian: which climates and environments have been sampled
  row("Hutchinsonian", "hutch_zones_unsampled",
      "Climate zones never sampled (GlobalFungi + GenBank)",
      kv(hval, "clim_zones_unsampled_comb"), kv(hval, "clim_zones"))
  row("Hutchinsonian", "hutch_area_unsampled",
      "Canadian land area in never-sampled climate zones",
      NA, NA, value = kv(hval, "clim_cells_unsampled_comb_pct"))
  row("Hutchinsonian", "hutch_ecozones_unsampled", "Ecozones with no samples",
      sum(hcnt$total_locations == 0), nrow(hcnt))

  # Eltonian: which host plant species lack known fungal partners
  host_den <- gv(elts, "Canadian EcM host plant species (denominator: BIEN-based native list)")
  host_can <- gv(elts, "Canadian host species with >= 1 observed EcM-fungus association in Canada (paired with fungal genus)")
  sp_named <- gv(linn, "Unique named species (UNITE taxonomy, excl. _sp; combined dataset)")
  named_host <- gv(elts, "Named EcM fungal species with >= 1 documented host species (Canada scope)")
  pc <- pcnf[pcnf$pair_set == "host x named fungal species", ]
  amb <- pc$n_pairs[pc$pair_confidence == "ambiguous"][[1]]
  unamb <- pc$n_pairs[pc$pair_confidence == "unambiguous"][[1]]
  row("Eltonian", "elt_hosts_no_partner",
      "Native EcM host plant species with no fungal partner recorded in Canada",
      host_den - host_can, host_den)
  row("Eltonian", "elt_fungi_no_host",
      "Named EcM fungal species with no host plant species recorded in Canada",
      sp_named - named_host, sp_named)
  row("Eltonian", "elt_pairs_ambiguous",
      "Host × fungal-species pairs resting only on records that name several candidate plant species",
      amb, amb + unamb)

  # Linnean: which species have formal names
  sh_total <- gv(linn, "Unique UNITE v10 SH codes (combined dataset, all records)")
  sh_named <- gv(linn, "Named-species SH codes: total unique across GF + GenBank (regardless of coords)")
  n_genglob <- gv(linn, "Known EcM genera globally (FungalTraits)")
  ft_in_can <- gv(linn, "FungalTraits EcM genera observed in Canada")
  row("Linnean", "linn_sh_unnamed", "SH codes with no species name (“dark”)",
      sh_total - sh_named, sh_total)
  row("Linnean", "linn_genera_not_in_canada",
      "Known EcM genera worldwide not yet recorded in Canada",
      n_genglob - ft_in_can, n_genglob)
  row("Linnean", "sh_total", "SH codes recorded in Canada", sh_total, NA,
      kind = "context", unit = "count")
  row("Linnean", "sp_named", "Named species recorded in Canada", sp_named, NA,
      kind = "context", unit = "count")

  # Prestonian: how abundance changes through time
  n_gen <- gv(pres, "EcM genera in our Canadian dataset")
  row("Prestonian", "pres_species_no_series",
      "Named species with no BioTIME abundance time series",
      gv(pres, "EcM named taxa (species) with NO BioTIME record"), sp_named)
  row("Prestonian", "pres_genera_no_record", "Genera with no BioTIME record",
      NA, n_gen, value = gv(pres, "% of our EcM genera absent from BioTIME"))

  # Darwinian: which lineages have genome data
  row("Darwinian", "darw_species_no_genome", "Named species with no MycoCosm genome",
      gv(darw, "EcM species absent from MycoCosm"), sp_named)
  row("Darwinian", "darw_genera_no_genome", "Genera with no MycoCosm genome",
      gv(darw, "EcM genera absent from MycoCosm"), n_gen)
  row("Darwinian", "darw_sh_no_genome", "SH codes with no genome (ITS sequence match)",
      gv(dsh, "Canadian SHs (all)") - gv(dsh, "Canadian SHs with >= 1 genome"),
      gv(dsh, "Canadian SHs (all)"))

  # Raunkiaeran: which traits and functions are undocumented
  # One tile for host specificity (the paper's key number), then one for each
  # trait class: the AVERAGE share of genera lacking data across the traits in
  # that class (a single number, so it can be tracked over time). The range
  # across traits is kept in the label.
  hs <- rcov[rcov$trait == "specific_hosts", ]
  row("Raunkiæran", "raunk_no_host_specificity", "Genera with no host-specificity data",
      hs$n_total - hs$n_documented, hs$n_total)
  class_row <- function(cls, id, name) {
    x <- rcov[rcov$trait_class == cls, ]
    miss <- 100 * (x$n_total - x$n_documented) / x$n_total
    row("Raunkiæran", id,
        sprintf("%s traits: average share of genera lacking data (%d traits; range %.1f–%.1f%%)",
                name, nrow(x), min(miss), max(miss)),
        NA, x$n_total[1], value = mean(miss))
  }
  class_row("Ecological/interaction", "raunk_ecological_missing", "Ecological and interaction")
  class_row("Morphological/structural", "raunk_morphological_missing", "Morphological and structural")

  do.call(rbind, rows)
}

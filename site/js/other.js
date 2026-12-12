/* =============================================================================
   other.js -- content of the "Taxonomy, traits & genomes" page
   -----------------------------------------------------------------------------
   Linnean (naming), Prestonian (abundance through time), Darwinian (genomes)
   and Raunkiaeran (traits). Every key number is a SHORTFALL (what is
   missing), read from window.ECM_DATA.key (pipeline/key_outputs.R); totals
   appear only as denominators. No van Galen et al. data are shown (design
   decision).
   ============================================================================= */

const GF = "#2166ac", GB = "#d95f02", MISS = "#9e9e9e";

const SHORTFALLS = [
  {
    id: "linnean", name: "Linnean", color: "#2c6b8f",
    tagline: "which species lack formal names",
    stats: D => [
      keyTile(D, "linn_sh_unnamed"),
      keyTile(D, "linn_genera_not_in_canada")
    ],
    detail(host, D) {
      const T = D.totals, L = D.linnean, c = this.color;
      host.appendChild(el("div.detail-grid", null, [
        withNote(card("“Dark” vs named species hypotheses",
          donut([{ label: "Dark (unnamed)", value: T.sh_dark, color: MISS },
                 { label: "Named", value: T.sh_named, color: c }],
            { centerTop: fmt.pct(T.pct_dark), centerBottom: "unnamed" })),
          "A species hypothesis (SH) is UNITE's DNA-based stand-in for a species. This splits the SH " +
          "codes recorded in Canada into those known only as a sequence and those matched to a formal species name."),
        withNote(card("Canada vs the whole GlobalFungi database",
          donut([{ label: "Not recorded in Canada", value: T.gf_sh_glob - T.gf_sh_can, color: "#cdd6da" },
                 { label: "Recorded in Canada (GlobalFungi)", value: T.gf_sh_can, color: c }],
            { centerTop: fmt.pct(100 * (T.gf_sh_glob - T.gf_sh_can) / T.gf_sh_glob), centerBottom: "not in Canada" })),
          "EcM fungal SH codes found anywhere in GlobalFungi, split by whether they have been recorded in Canada.")
      ]));
      host.appendChild(el("div.detail-grid", null, [
        withNote(card("SH codes: GlobalFungi vs GenBank",
          venn2(L.sh_venn.gf_only, L.sh_venn.shared, L.sh_venn.gb_only,
            { labelA: "GlobalFungi", labelB: "GenBank", colorA: GF, colorB: GB })),
          "SH codes recorded by GlobalFungi only, GenBank only, or both."),
        withNote(card("Named species: GlobalFungi vs GenBank",
          venn2(L.sp_venn.gf_only, L.sp_venn.shared, L.sp_venn.gb_only,
            { labelA: "GlobalFungi", labelB: "GenBank", colorA: GF, colorB: GB })),
          "The same comparison for named species.")
      ]));
      host.appendChild(withNote(card("GBIF specimen records of EcM fungi (Figure S5)",
        figureViewer("figures/Figure-S5_gbif_specimens.jpg",
          "Map of GBIF physical specimen records of EcM fungi in Canada")),
        "Physical specimens held in collections, from genera with and without sequence data in " +
        "Canada. Specimens are a route to naming dark taxa. Scroll to zoom, drag to pan."));
      host.appendChild(note(
        `<b>${fmt.n(T.sh_dark)}</b> of <b>${fmt.n(T.sh_total)}</b> SH codes (${fmt.pct(T.pct_dark)}) carry no ` +
        `species name: <b>${fmt.pct(100 - T.gf_named_pct)}</b> of GlobalFungi SH codes and ` +
        `<b>${fmt.pct(100 - T.gb_named_pct)}</b> of GenBank SH codes. GBIF holds ${fmt.n(T.gbif_rec_noseq)} specimen ` +
        `records from ${fmt.n(T.gbif_gen_noseq)} EcM genera with no sequence data in Canada.`, c));
    }
  },
  {
    id: "prestonian", name: "Prestonian", color: "#5c6b73",
    tagline: "how little is known about abundance through time",
    stats: D => [
      keyTile(D, "pres_species_no_series"),
      keyTile(D, "pres_genera_no_record")
    ],
    detail(host, D) {
      const T = D.totals, K = D.key;
      host.appendChild(note(
        `<b>${fmt.n(K.pres_species_no_series.numerator)}</b> of the <b>${fmt.n(K.pres_species_no_series.denominator)}</b> ` +
        `named EcM fungal species recorded in Canada have no abundance time series in BioTIME, a global ` +
        `compilation of abundance time series. The ${fmt.n(T.pres_matches)} that do come from ` +
        `${fmt.n(T.pres_studies)} study.`, this.color));
    }
  },
  {
    id: "darwinian", name: "Darwinian", color: "#6a51a3",
    tagline: "which lineages lack genome data",
    stats: D => [
      keyTile(D, "darw_species_no_genome"),
      keyTile(D, "darw_genera_no_genome"),
      keyTile(D, "darw_sh_no_genome")
    ],
    detail(host, D) {
      const T = D.totals, K = D.key, c = this.color;
      host.appendChild(el("div.detail-grid", null, [
        withNote(card("Genera without vs with a genome",
          donut([{ label: "No genome", value: T.n_genera - T.darw_genera_n, color: MISS },
                 { label: "With genome", value: T.darw_genera_n, color: c }],
            { centerTop: fmt.pct(K.darw_genera_no_genome.value), centerBottom: "no genome" })),
          "Canadian EcM fungal genera with no genome in MycoCosm, against those with at least one."),
        withNote(card("MycoCosm genomes per genus (top 20)",
          hbars(D.charts.darwinian_top_genera, { accent: c })),
          "Number of MycoCosm genomes for the 20 best-covered Canadian EcM fungal genera.")
      ]));
      host.appendChild(note(
        `<b>${fmt.n(K.darw_species_no_genome.numerator)}</b> of ${fmt.n(K.darw_species_no_genome.denominator)} ` +
        `named species have no genome by name, and <b>${fmt.n(K.darw_sh_no_genome.numerator)}</b> of ` +
        `${fmt.n(K.darw_sh_no_genome.denominator)} SH codes (${fmt.pct(K.darw_sh_no_genome.value)}) have none ` +
        `by ITS sequence match.`, c));
    }
  },
  {
    id: "raunkiaeran", name: "Raunkiæran", color: "#1a9850",
    tagline: "which traits and functions are undocumented",
    stats: D => [
      keyTile(D, "raunk_no_host_specificity"),
      keyTile(D, "raunk_ecological_missing"),
      keyTile(D, "raunk_morphological_missing")
    ],
    detail(host, D) {
      const nT = D.totals.raunk_n, c = this.color;
      const gap = D.charts.raunk_coverage.map(d => ({ label: d.label, value: +(100 - d.pct).toFixed(1),
        n_miss: d.n_total - d.n_doc, n_total: d.n_total,
        color: d.class === "Morphological/structural" ? GF : GB }))
        .sort((a, b) => b.value - a.value);
      host.appendChild(withNote(card("Trait data missing across Canadian EcM fungal genera (Table 4)",
        hbars(gap, { max: 100, valueFmt: (v, d) => `${d.n_miss} of ${d.n_total} (${v}%)` })),
        "For each trait, the genera with no FungalTraits data. Blue: morphological/structural traits. " +
        "Orange: ecological/interaction traits."));
      const f = v => `${v} of ${nT} (${Math.round(100 * v / nT)}%)`;
      host.appendChild(el("div.detail-grid", null, [
        withNote(card("Fruitbody types", hbars(D.charts.raunk_fruitbody, { accent: c, max: nT, valueFmt: f })),
          "Mix of fruiting-body forms across the genera assessed."),
        withNote(card("Exploration types", hbars(D.charts.raunk_exploration, { accent: "#6a51a3", max: nT, valueFmt: f })),
          "How far each genus's mycelium forages from the root tip.")
      ]));
    }
  }
];

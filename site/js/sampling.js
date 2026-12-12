/* =============================================================================
   sampling.js -- content of the MAIN page: geography, abiotic niche and biotic niche
   -----------------------------------------------------------------------------
   The three shortfalls that point directly at where new sampling would help:
     Wallacean     -- where EcM fungi have been recorded
     Hutchinsonian -- which climates and ecozones have been sampled
     Eltonian      -- which host plant species lack known fungal partners
   The "Where to sample next" tool that combines them has its own page
   (sample.html, sample.js).

   Every key number is a SHORTFALL (what is missing), read from
   window.ECM_DATA.key, which pipeline/key_outputs.R defines. Totals appear
   only as denominators ("n of N"). This file decides labels, colours and
   which charts and maps appear.
   ============================================================================= */

const GF = "#2166ac", GB = "#d95f02", MISS = "#9e9e9e";

const SHORTFALLS = [
  /* ---------------------------------------------------------------------- */
  {
    id: "wallacean", name: "Wallacean", color: "#d95f02",
    tagline: "how little is known about where species occur",
    lead: "Every georeferenced EcM fungal record in Canada, and how few places most taxa are recorded from.",
    stats: D => [
      keyTile(D, "wall_sh_lt30"),
      keyTile(D, "wall_sp_single")
    ],
    detail(host, D) {
      const T = D.totals, K = D.key;
      host.appendChild(withNote(mapCard("Sampling locations across Canada (Albers equal-area)",
        buildSamplingMap, true),
        `Each of the ${fmt.n(K.loc_all.value)} unique georeferenced locations with an EcM fungal ` +
        `record (${fmt.n(K.loc_gf.value)} from GlobalFungi, ${fmt.n(K.loc_gb.value)} from GenBank), ` +
        "coloured by data source. Use the checkboxes to show or hide a source. Because the " +
        "projection is equal-area, the empty northern regions appear at their true size."));
      const lbl = { locations: "Sampling locations", samples_with_ecm: "Samples with EcM fungi",
        detection_records: "Detection records", named_species: "Named species",
        genera: "Genera", sh_codes: "SH codes" };
      const t1 = D.table1.filter(r => lbl[r.row]).map(r => ({
        label: lbl[r.row], value: r.pct_canada, n: r.canada, of: r.globalfungi_wide }));
      const t3 = [
        { label: "Species — in Canada", value: T.sp_lt_can, color: GB },
        { label: "Species — worldwide", value: T.sp_lt_glob, color: "#7a8b94" },
        { label: "SH codes — in Canada", value: T.sh_lt_can, color: GB },
        { label: "SH codes — worldwide", value: T.sh_lt_glob, color: "#7a8b94" }
      ];
      host.appendChild(el("div.detail-grid", null, [
        withNote(card("Canada's share of GlobalFungi (Table 1)",
          hbars(t1, { accent: GF, max: 100,
            valueFmt: (v, d) => `${fmt.n(d.n)} of ${fmt.n(d.of)} (${v.toFixed(1)}%)` })),
          "Canadian GlobalFungi data as a percentage of the whole GlobalFungi database, for each " +
          "measure in Table 1 of the manuscript."),
        withNote(card("Taxa found in fewer than 30 grid cells (Table 3)",
          hbars(t3, { max: 100, valueFmt: v => v.toFixed(1) + "%" })),
          "The share of GlobalFungi taxa recorded in fewer than 30 cells (30 arc-second grid, " +
          "about 1 km), counting Canadian records only versus records anywhere in the world. A " +
          "large gap means the taxon is better known elsewhere than in Canada.")
      ]));
      host.appendChild(note(
        `<b>${fmt.pct(K.wall_sh_lt30.value)}</b> of GlobalFungi SH codes occur in fewer than 30 grid ` +
        `cells in Canada, against <b>${fmt.pct(T.sh_lt_glob)}</b> worldwide. ` +
        `<b>${fmt.n(K.wall_sp_single.numerator)}</b> of ${fmt.n(K.wall_sp_single.denominator)} GlobalFungi ` +
        `named species (${fmt.pct(K.wall_sp_single.value)}) are recorded in only one grid cell in Canada.`,
        this.color));
    }
  },
  /* ---------------------------------------------------------------------- */
  {
    id: "hutchinsonian", name: "Hutchinsonian", color: "#c0392b",
    tagline: "which climates and environments have not been sampled",
    lead: "Hover any map to find that place in Canada's climate space.",
    stats: D => [
      keyTile(D, "hutch_zones_unsampled"),
      keyTile(D, "hutch_area_unsampled"),
      { v: `${fmt.n(D.key.hutch_ecozones_unsampled.numerator)} / ${fmt.n(D.key.hutch_ecozones_unsampled.denominator)}`,
        l: D.key.hutch_ecozones_unsampled.label }
    ],
    detail(host, D) {
      const T = D.totals;
      host.appendChild(el("div.subhead", { text: "Climate space (Figure 3)" }));
      ["freq", "gf", "comb"].forEach(s => buildClimatePanel(host, s));
      // The climate-zone summary sits directly beneath the climate-space figures.
      host.appendChild(note(
        `Of the <b>${fmt.n(T.clim_zones)}</b> climate zones present in Canada, <b>${fmt.n(T.clim_unsamp_gf)}</b> ` +
        `(${fmt.pct(T.clim_unsamp_gf_pct)}) have no GlobalFungi sample and <b>${fmt.n(T.clim_unsamp_cb)}</b> ` +
        `(${fmt.pct(T.clim_unsamp_cb_pct)}) have no sample from either source.`, this.color));
      host.appendChild(el("div.subhead", { text: "Ecozones (Figure S4, Table S1)" }));
      host.appendChild(el("div.detail-grid", null, [
        withNote(mapCard("Ecozones and sampling locations", buildEcozoneMap),
          "Canada's 15 terrestrial ecozones in the official Environment Canada colours. Click an " +
          "ecozone to highlight it and see its GlobalFungi and GenBank location counts."),
        withNote(card("Sampling density per ecozone (Table S1)",
          stackBars(D.charts.hutch_ecozones, [
            { key: "gf_density", label: "GlobalFungi", color: GF },
            { key: "gb_density", label: "GenBank", color: GB }],
            { max: 26, valueFmt: (v, r) => `${r.density_total.toFixed(2)} per 10,000 km²` })),
          "Unique sampling locations per 10,000 km² of ecozone area, split by data source.")
      ]));
    }
  },
  /* ---------------------------------------------------------------------- */
  {
    id: "eltonian", name: "Eltonian", color: "#b8860b",
    tagline: "which host plant species lack known fungal partners",
    lead: "How many native host plant species have no known fungal partner, and how weak the evidence " +
          "behind the known associations is. For a cell-by-cell summary, use " +
          "<a href=\"sample.html\">Where to sample next</a>.",
    stats: D => [
      keyTile(D, "elt_hosts_no_partner"),
      keyTile(D, "elt_fungi_no_host"),
      keyTile(D, "elt_pairs_ambiguous")
    ],
    detail(host, D) {
      const T = D.totals, K = D.key, acc = this.color;
      buildEltonianExplorer(host);

      host.appendChild(el("div.subhead", { text: "How often do records lack host information?" }));
      host.appendChild(el("div.detail-grid", null, [
        withNote(card("GlobalFungi samples: no plant species recorded",
          donut([{ label: "No plant species recorded", value: T.elt_gf_samples_total - T.elt_gf_host_samples, color: MISS },
                 { label: "Plant species recorded", value: T.elt_gf_host_samples, color: GF }],
            { centerTop: fmt.pct(100 * (T.elt_gf_samples_total - T.elt_gf_host_samples) / T.elt_gf_samples_total),
              centerBottom: "not recorded" })),
          `Of ${fmt.n(T.elt_gf_samples_total)} Canadian GlobalFungi samples with an EcM fungal detection, ` +
          `how many name no dominant plant species. Of those that do name one, ${fmt.n(T.elt_gf_soil)} are ` +
          `soil samples (host inferred) and ${fmt.n(T.elt_gf_root)} are root samples (host directly attributable).`),
        withNote(card("GenBank records: no host recorded",
          donut([{ label: "No host recorded", value: T.elt_gb_total - T.elt_gb_host, color: MISS },
                 { label: "Host recorded", value: T.elt_gb_host, color: GB }],
            { centerTop: fmt.pct(100 * (T.elt_gb_total - T.elt_gb_host) / T.elt_gb_total), centerBottom: "not recorded" })),
          `Of ${fmt.n(T.elt_gb_total)} Canadian GenBank EcM fungal records, how many carry no host name.`)
      ]));
      host.appendChild(el("div.detail-grid", null, [
        withNote(card("GenBank host records, by tissue provenance",
          hbars([
            { label: "Root-derived (used)", value: T.elt_gb_root, color: acc },
            { label: "Provenance unknown", value: T.elt_gb_unknown, color: MISS },
            { label: "Demonstrably non-root", value: T.elt_gb_nonroot, color: GB }
          ], { max: T.elt_gb_host, valueFmt: pctOf(T.elt_gb_host, "records") })),
          "Only root-derived records contribute a host association; the other two groups are excluded " +
          "from every association result on this page."),
        withNote(card("Native host plant species with NO recorded partner, by scope",
          hbars([
            { label: "Using records from Canada", value: T.elt_host_denom - T.elt_host_canada, color: acc },
            { label: "Using GlobalFungi roots, worldwide", value: T.elt_host_denom - T.elt_host_gf_global, color: GF },
            { label: "Using GenBank, worldwide", value: T.elt_host_denom - T.elt_host_gb_global, color: GB }
          ], { max: T.elt_host_denom, valueFmt: pctOf(T.elt_host_denom, "host plant species") })),
          `How many of Canada's ${fmt.n(T.elt_host_denom)} native EcM host plant species have no documented ` +
          "fungal partner, judged from Canadian records and from records anywhere in the world.")
      ]));

      host.appendChild(el("div.subhead", { text: "How weak is the evidence behind each association?" }));
      const sens = [
        { label: "Host plant species with a partner", n: T.elt_sens_hosts_all - T.elt_sens_hosts_unamb, of: T.elt_sens_hosts_all },
        { label: "Fungal species with a host", n: T.elt_sens_named_all - T.elt_sens_named_unamb, of: T.elt_sens_named_all },
        { label: "Host × fungal-species pairs", n: T.elt_sens_pairs_all - T.elt_sens_pairs_unamb, of: T.elt_sens_pairs_all }
      ].map(d => Object.assign(d, { value: 100 * d.n / d.of }));
      host.appendChild(el("div.detail-grid", null, [
        withNote(card("Host × fungal-species pairs, by evidence",
          donut([{ label: "Several candidate plant species named", value: T.elt_pairs_amb, color: MISS },
                 { label: "A single candidate plant species named", value: T.elt_pairs_unamb, color: acc }],
            { centerTop: fmt.pct(K.elt_pairs_ambiguous.value), centerBottom: "ambiguous" })),
          "A pair is ambiguous if every record supporting it names several co-occurring plant species, " +
          "so the fungus cannot be tied to one of them. The other pairs have at least one record naming " +
          "a single candidate plant species."),
        withNote(card("Lost if only single-plant-species records count",
          hbars(sens, { accent: MISS, max: 100,
            valueFmt: (v, d) => `${fmt.n(d.n)} of ${fmt.n(d.of)} (${Math.round(v)}%)` })),
          "Each key count recomputed from records naming a single candidate plant species only: the " +
          "share of the all-records count that would be lost.")
      ]));
      host.appendChild(withNote(card("Best-documented host-genus × fungal-genus pairs (top 15)",
        hbars(D.charts.elt_top_pairs, { accent: acc })),
        "Host-genus × fungal-genus combinations with the most records in the Canadian dataset. " +
        "Even these rest on few records."));
      host.appendChild(note(
        `<b>${fmt.n(K.elt_hosts_no_partner.numerator)}</b> of the <b>${fmt.n(K.elt_hosts_no_partner.denominator)}</b> ` +
        `native EcM host plant species (${fmt.pct(K.elt_hosts_no_partner.value)}) have no fungal partner ` +
        `recorded in Canada. <b>${fmt.n(K.elt_fungi_no_host.numerator)}</b> of ${fmt.n(K.elt_fungi_no_host.denominator)} ` +
        `named EcM fungal species have no host plant species recorded in Canada, and ` +
        `<b>${fmt.n(T.sp_named - T.elt_named_host_glob)}</b> have none recorded anywhere.`, acc));
    }
  }
];

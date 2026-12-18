/* =============================================================================
   methods.js -- content of the "Data & methods" page
   -----------------------------------------------------------------------------
   Where the numbers come from: the methods (SM1), how the dashboard differs
   from the paper, the source datasets of the current update, maps, licences
   and the archive.
   ============================================================================= */

/* Source datasets for the 2026 baseline. When an update changes a source,
   its row is updated here at the same time as history/updates.csv. */
const DATA_SOURCES = [
  ["GlobalFungi", D => `Release ${D.meta.globalfungi_release}`],
  ["NCBI GenBank", D => `queried up to ${longDate(D.meta.genbank_pulled)}`],
  ["UNITE (species hypotheses)", () => "v10.0, 4 April 2024 (DOI 10.15156/BIO/2959332)"],
  ["FungalTraits", () => "v1.2"],
  ["FungalRoot", () => "GBIF Darwin Core Archive (DOI 10.15468/a7ujmj)"],
  ["BIEN, NSR, GIFT, VASCAN, GBIF backbone", () => "live queries; the results used are deposited"],
  ["BIEN2 modelled host ranges", () => "static published archive"],
  ["JGI MycoCosm", () => "genome catalogue downloaded 9 December 2026"],
  ["BioTIME", () => "v2.0"],
  ["WorldClim", () => "v2.1, 30 arc-second (not redistributed; used only as binned climate zones)"],
  ["GBIF specimen download", () => "DOI 10.15468/dl.92rns5"],
  ["Ecoregions and ecozones", () => "National Ecological Framework for Canada (AAFC)"]
];

function PAGE_BUILD(main, D) {
  main.appendChild(card("Methods", el("div.prose", { html:
    `<p>The analyses follow the paper's supplementary methods exactly: ` +
    `<a href="${SM1_URL}" target="_blank" rel="noopener">Supplementary methods (SM1)</a>. ` +
    `Each shortfall section of this dashboard links to its part of SM1.</p>` +
    `<p>The dashboard runs a frozen copy of the paper's analysis code on the newest available ` +
    `source data. The copy was checked once, on the paper's own inputs, and reproduced the ` +
    `paper's archived results, so differences from the paper reflect new data, not a ` +
    `change of method.</p>` +
    `<p><b>Differences from SM1.</b> One supplementary Linnean comparison described in SM1 is not ` +
    `included on this dashboard. One number here is not reported in the paper: the share of ` +
    `GlobalFungi named species recorded in only one grid cell in Canada (Wallacean). Every key ` +
    `number is also stated as a shortfall (for example, host plant species with <i>no</i> recorded ` +
    `fungal partner, rather than those with one); these are simple arithmetic on the paper's counts.</p>`
  })));

  const t = el("table.metrics");
  t.appendChild(el("thead", null, el("tr", null, [el("th", { text: "Source dataset" }), el("th", { text: "Version or date" })])));
  const tb = el("tbody");
  DATA_SOURCES.forEach(([a, b]) => tb.appendChild(el("tr", null, [el("td", { text: a }), el("td", { text: b(D) })])));
  t.appendChild(tb);
  main.appendChild(card(`Source datasets: ${D.meta.update_label}`, t));

  main.appendChild(card("Maps", el("div.prose", { html:
    `<ul><li>All maps use Canada Albers Equal Area Conic, the paper's projection, so areas on ` +
    `screen are proportional to areas on the ground.</li>` +
    `<li>The Canada outline and province and territory borders shown on the maps are for display ` +
    `only: Natural Earth 1:10m admin-1 boundaries (public domain). The analyses use the paper's ` +
    `GADM-based outline, which cannot be redistributed. Climate-zone maps therefore differ very ` +
    `slightly from the paper's Figure 3 along the coast (${D.climate ? fmt.n(D.climate.computed.zones) : "—"} ` +
    `zones drawn here versus ${fmt.n(D.totals.clim_zones)} in the analysis); all quoted numbers ` +
    `are the analysis's.</li></ul>` })));

  main.appendChild(card("Licences and archive", el("div.prose", { html:
    `<p>Data and figures: CC BY-NC 4.0. Code: MIT. Each dashboard update is archived as a new ` +
    `version of the dashboard's Borealis dataset (DOI to come). The paper's own Borealis deposit ` +
    `is the fixed 2026 baseline.</p>` +
    `<p>This build: ${D.meta.update_label}, data as of ${longDate(D.meta.last_update)}; site ` +
    `data built ${longDate(D.meta.built)}.</p>` })));

  main.appendChild(card("Visit counts", el("div.prose", { html:
    `<p>This site counts page visits using <a href="https://www.goatcounter.com" target="_blank" ` +
    `rel="noopener">GoatCounter</a>, which does not use cookies.</p>` })));
}

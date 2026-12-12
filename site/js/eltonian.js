/* =============================================================================
   eltonian.js -- the Eltonian host map, its climate link, and "sample here"
   -----------------------------------------------------------------------------
   The map reproduces manuscript Figure 4: each 0.5-degree grid cell is coloured
   on two axes at once (a "bivariate" map):
     - how many EcM host plant species are predicted there (BIEN2 ranges), and
     - what share of those hosts have any root-derived EcM fungal record in Canada.
   A toggle switches between higher-confidence hosts only (Figure 4a) and all
   hosts (Figure 4b).

   Hovering the map highlights the location's climate zone in the climate-space
   chart beside it (GlobalFungi + GenBank coverage). The click-for-site-summary
   tool that uses this map is in sitefinder.js.

   Data: ECM_DATA.rasters.elt_hc / elt_all, ECM_DATA.bivar (colours and class
   limits), and window.ECM_ELT (per-cell host lists; eltonian_cells.js).
   ============================================================================= */

/* bivarLegend(): the 4 x 4 colour key for the host map, as a page element that
   sits BELOW a map (never on it). Shared by this section and the site finder. */
function bivarLegend(compact) {
  const B = ECM_DATA.bivar;
  const rl = B.rich_text.match(/\d+[–-]\d+/g) || [];
  const pl = ["0–10%", "10–25%", "25–50%", "50–100%"];
  let key = '<div class="bivar-key">';
  for (let pc = 4; pc >= 1; pc--) {
    key += `<span class="bk-y">${pl[pc - 1]}</span>`;
    for (let rc = 1; rc <= 4; rc++)
      key += `<span class="bk-cell" style="background:${B.colors[(pc - 1) * 4 + rc - 1]}"></span>`;
  }
  key += '<span></span>' + rl.map(s => `<span class="bk-x">${s}</span>`).join("") + "</div>";
  return el(compact ? "div.bivar-legend.compact" : "div.bivar-legend", null, [
    el("div.bivar-axis-y", { text: compact ? "Hosts with records ↑" : "Share of hosts with fungal records ↑" }),
    el("div", { html: key }),
    el("div.bivar-axis-x", { text: compact ? "Host plant species per cell →" : "Host plant species per cell →" })
  ]);
}

/* hostToggle(): the "higher-confidence only / all hosts" buttons. onChange(mode)
   is called with "hc" or "all". */
function hostToggle(onChange) {
  const T = ECM_DATA.totals;
  const btn = (m, label) => el("button.toggle-btn", {
    type: "button", "aria-pressed": String(m === "hc"), "data-mode": m, text: label,
    onclick: () => {
      g.querySelectorAll(".toggle-btn").forEach(b =>
        b.setAttribute("aria-pressed", String(b.dataset.mode === m)));
      onChange(m);
    }
  });
  const g = el("div.toggle-group", { role: "group", "aria-label": "Host species shown" }, [
    el("span.toggle-lab", { text: "Host plant species:" }),
    btn("hc", `Higher-confidence only (${T.elt_n_mapped_hc} mapped)`),
    btn("all", `All hosts (${T.elt_n_mapped_all} mapped)`)
  ]);
  return g;
}

/* buildEltonianExplorer(): host map + linked climate-space chart, used in the
   Eltonian section. (The click-for-summary version lives in sitefinder.js.) */
function buildEltonianExplorer(host) {
  const D = ECM_DATA;
  const mapHost = el("div.leaflet-host.tall"), csHost = el("div.climate-space");
  let map = null, overlay = null;
  host.appendChild(hostToggle(m => {
    if (map && overlay) { map.removeLayer(overlay);
      overlay = addRaster(map, D.rasters[m === "hc" ? "elt_hc" : "elt_all"], 0.95); }
  }));
  host.appendChild(el("div.detail-grid.wide-left", null, [
    withNote(card("Host plant species richness × share with fungal records (Figure 4)", mapHost, bivarLegend()),
      "Each 0.5° cell is coloured on two scales at once. Left to right in the key: more host " +
      "species predicted (BIEN2 modelled ranges). Bottom to top: a larger share of those hosts " +
      "has at least one root-derived EcM fungal record in Canada. Red cells have many host " +
      "plant species, few of them with fungal records. Hover to locate the cell in climate space."),
    withNote(card("Climate space — GlobalFungi + GenBank coverage", csHost),
      "The climate zone of the cell under the cursor, shown against how much of each climate " +
      "zone has been sampled. Grey zones occur in Canada but have never been sampled.")
  ]));
  const cs = drawClimateSpace(csHost, CLIMATE_SCOPES.comb);
  requestAnimationFrame(() => {
    map = albersMap(mapHost, "Bivariate map of EcM host plant richness and the share of hosts " +
      "with fungal records, across Canada in Albers equal-area projection.");
    if (!map) return;
    overlay = addRaster(map, D.rasters.elt_hc, 0.95);
    pointLayers(map, { radius: 2.4, halo: true, popup: false, show: false });
    linkMapToClimate(map, cs);
  });
}

/* =============================================================================
   sitefinder.js -- the "Where to sample next" tool
   -----------------------------------------------------------------------------
   Puts the three sampling-related shortfalls side by side, as three LINKED maps
   of Canada (all in Albers):
     1. Wallacean     -- existing sampling locations (GlobalFungi, GenBank)
     2. Hutchinsonian -- how well each place's climate zone has been sampled
     3. Eltonian      -- host-plant richness x share of hosts with fungal records
   "Linked" means:
     - panning or zooming one map moves the other two to the same view;
     - the cursor on one map is echoed as a small ring on the other two;
     - hovering any map highlights that place's climate zone in the
       climate-space chart below;
     - clicking any map outlines the same 0.5-degree grid cell on all three and
       fills in the site summary (hosts, their fungi, samples, climate).

   Data: ECM_DATA (map_points, rasters, climate, bivar), window.ECM_ELT
   (per-cell host lists, from eltonian_cells.js).
   ============================================================================= */

function buildSiteFinder(host) {
  const D = ECM_DATA;
  let mode = "hc";                         // host set: "hc" higher-confidence, "all"
  let lastClick = null;

  // ---- layout: notices, host toggle, three maps; climate space + ground map; summary
  const hosts = [0, 1, 2].map(() => el("div.leaflet-host.trio"));
  const groundHost = el("div.leaflet-host.ground");      // map 4: real-world base map
  const csHost = el("div.climate-space");
  const summary = el("div.site-summary", { "aria-live": "polite" },
    el("p.muted", { text: "Click a grid cell on any of maps 1–3 to see a summary for that cell." }));

  // ---- notices above the maps -----------------------------------------------
  host.appendChild(el("div.notice-tile.caution", { role: "note", html:
    "<b>This tool is for illustration purposes only;</b> it does not provide the accuracy " +
    "required for real-world planning of sampling strategies." }));
  host.appendChild(el("div.notice-tile", { role: "note", html:
    "We encourage you to consult the <a href=\"https://native-land.ca\" target=\"_blank\" " +
    "rel=\"noopener\">Native Land</a> website and consider contacting relevant Indigenous " +
    "communities when planning sampling forays." }));

  host.appendChild(hostToggle(m => setMode(m)));
  // Row 1: the three linked data maps
  host.appendChild(el("div.trio-grid", null, [
    withNote(card("1 · Existing samples (Wallacean)", hosts[0], pointKey()),
      "Each unique location with an EcM fungal record, by data source."),
    withNote(card("2 · Climate coverage (Hutchinsonian)", hosts[1],
      offMapLegend(rampLegend(D.rasters.clim_comb))),
      "Share of each place's climate zone already sampled (GlobalFungi + GenBank). " +
      "Grey: a climate never sampled."),
    withNote(card("3 · Host plant species (Eltonian)", hosts[2], bivarLegend(true)),
      "Host plant species predicted per cell, against the share of them with any fungal " +
      "record in Canada. Red: many host plant species, few with fungal records.")
  ]));
  // Row 2: climate space (left) and the real-world map (right)
  host.appendChild(el("div.detail-grid.halves", null, [
    withNote(card("Climate space — GlobalFungi + GenBank coverage", csHost),
      "The climate zone under the cursor (on any map), against how much of each zone " +
      "has been sampled."),
    withNote(card("4 · On the ground", groundHost),
      "Click a cell on maps 1–3 to zoom here to the same 0.5° grid cell (about 55 km north " +
      "to south, and 30–40 km east to west in southern Canada), the finest detail the " +
      "analysis maps resolve. Use the layer button to switch between the road map and " +
      "satellite imagery.")
  ]));
  // Row 3: the cell summary, full width
  host.appendChild(card("Cell summary — “sample here?”", summary));

  const cs = drawClimateSpace(csHost, CLIMATE_SCOPES.comb);

  // ---- build the maps once their boxes have a size --------------------------
  let maps = [], hostOverlay = null;
  requestAnimationFrame(() => {
    const aria = [
      "Map of existing EcM fungal sampling locations across Canada.",
      "Map of climate-zone sampling coverage across Canada.",
      "Bivariate map of EcM host plant richness and the share of hosts with fungal records."
    ];
    maps = hosts.map((h, i) => albersMap(h, aria[i]));
    if (maps.some(m => !m)) return;
    pointLayers(maps[0], { radius: 2.6, halo: true, popup: false, control: false });
    addRaster(maps[1], D.rasters.clim_comb);
    hostOverlay = addRaster(maps[2], D.rasters.elt_hc, 0.95);
    linkMaps();
    buildGroundMap();
  });

  // ---- map 4: an ordinary web map (roads, towns, imagery) --------------------
  // Unlike maps 1–3 it uses the standard web-map projection, so it is not
  // linked to their panning; it moves only when a cell is clicked.
  let ground = null, groundBoxes = [];
  function buildGroundMap() {
    ground = L.map(groundHost, { zoomControl: true, attributionControl: true })
      .setView([56, -96], 3);
    const roads = L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      maxZoom: 19,
      attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
    }).addTo(ground);
    const imagery = L.tileLayer(
      "https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}", {
      maxZoom: 19,
      attribution: "Imagery &copy; Esri, Maxar, Earthstar Geographics, and the GIS User Community"
    });
    L.control.layers({ "Road map": roads, "Satellite imagery": imagery }, null,
      { position: "topright", collapsed: false }).addTo(ground);
    groundHost.setAttribute("aria-label",
      "Road map or satellite imagery of the clicked location, with a 10 by 10 km square.");
  }
  // Zoom map 4 to the clicked 0.5-degree grid cell: the resolution of the
  // analysis maps, so the selection is no finer than the data behind it.
  function showGround(ll, cellBounds) {
    if (!ground) return;
    groundBoxes.forEach(b => ground.removeLayer(b));
    groundBoxes = [L.rectangle(cellBounds, { color: "#111", weight: 2.5, fill: false,
      interactive: false }).addTo(ground)];
    ground.fitBounds(cellBounds, { padding: [12, 12] });
  }

  function linkMaps() {
    // (a) shared view: moving one map moves the others. `syncing` stops the
    //     maps from endlessly re-triggering each other.
    let syncing = false;
    maps.forEach(m => m.on("move", () => {
      if (syncing) return;
      syncing = true;
      maps.forEach(o => { if (o !== m) o.setView(m.getCenter(), m.getZoom(), { animate: false }); });
      syncing = false;
    }));

    // (b) cursor echo + (c) climate highlight
    const ghosts = maps.map(m => L.circleMarker([0, 0], { pane: "pts", radius: 6, weight: 2,
      color: "#111", fill: false, interactive: false, opacity: 0 }).addTo(m));
    maps.forEach((m, i) => {
      m.on("mousemove", e => {
        ghosts.forEach((g, j) => { g.setLatLng(e.latlng); g.setStyle({ opacity: j === i ? 0 : 1 }); });
        cs.highlight(zoneAtLatLng(e.latlng.lat, e.latlng.lng));
      });
      m.on("mouseout", () => {
        ghosts.forEach(g => g.setStyle({ opacity: 0 }));
        cs.highlight(null);
      });
      // (d) click any map -> site summary
      m.on("click", e => { lastClick = e.latlng; showSite(e.latlng); });
    });
  }

  function setMode(m) {
    mode = m;
    if (maps[2] && hostOverlay) {
      maps[2].removeLayer(hostOverlay);
      hostOverlay = addRaster(maps[2], D.rasters[m === "hc" ? "elt_hc" : "elt_all"], 0.95);
    }
    if (lastClick) showSite(lastClick);
  }

  // ---- the site summary for one clicked location ----------------------------
  let outlines = [];
  function showSite(ll) {
    const E = window.ECM_ELT, G = E.grid;
    const col = Math.floor((ll.lng - G.west) / G.cell), row = Math.floor((G.north - ll.lat) / G.cell);
    const idx = row * G.ncol + col;
    const cLon = G.west + (col + 0.5) * G.cell, cLat = G.north - (row + 0.5) * G.cell;
    const w = G.west + col * G.cell, n = G.north - row * G.cell;

    showGround(ll, [[n - G.cell, w], [n, w + G.cell]]);

    // outline the clicked cell on all three maps
    outlines.forEach(([m, o]) => m.removeLayer(o));
    outlines = maps.map(m => [m, L.polygon([[n, w], [n, w + G.cell], [n - G.cell, w + G.cell], [n - G.cell, w]],
      { pane: "pts", color: "#111", weight: 2, fill: false, interactive: false }).addTo(m)]);

    // hosts predicted in this cell, limited to the host set the toggle shows
    let sp = (E.cells[String(idx)] || []).map(i => E.species[i]);
    if (mode === "hc") sp = sp.filter(s => s.c === "higher");
    const withRec = sp.filter(s => s.d).sort((a, b) => b.f.length - a.f.length);
    const noRec = sp.filter(s => !s.d).sort((a, b) => a.n.localeCompare(b.n));

    // samples already inside this cell (Wallacean)
    const inCell = (D.map_points || []).filter(([la, lo]) =>
      lo >= w && lo < w + G.cell && la <= n && la > n - G.cell);
    const nGF = inCell.filter(p => p[2] === "GF").length, nGB = inCell.length - nGF;

    // climate zone at the clicked point (Hutchinsonian)
    const z = D.climate ? zoneInfo(zoneAtLatLng(ll.lat, ll.lng)) : null;
    cs.highlight(z ? z.id : null);

    summary.innerHTML = "";
    const title = `0.5° cell centred at ${cLat.toFixed(2)}° N, ${Math.abs(cLon).toFixed(2)}° W`;
    const facts = [
      fact("Samples already in this cell", `${nGF} GlobalFungi · ${nGB} GenBank`),
      z ? fact("Climate zone", `MAT ${z.matTxt}; MAP ${z.mapTxt}`) : null,
      z ? fact("Zone already sampled", `${z.cb > 0 && z.cb < 0.005 ? "<1" : Math.round(100 * z.cb)}% of its cells (GF + GenBank)`) : null,
      fact("Host plant species predicted", fmt.n(sp.length) + (mode === "hc" ? " (higher-confidence)" : "")),
      sp.length ? fact("…with any fungal record in Canada", `${withRec.length} of ${sp.length}`) : null
    ].filter(Boolean);
    summary.appendChild(el("div.site-head", null, [
      el("div.site-title", { text: title }),
      el("div.site-facts", null, facts)
    ]));
    if (!sp.length) {
      summary.appendChild(el("p.muted", { text:
        `No ${mode === "hc" ? "higher-confidence " : ""}EcM host plant species are predicted in this cell.` }));
      return;
    }

    // hosts WITH records: one expandable row each, listing their fungi
    if (withRec.length) {
      summary.appendChild(el("div.site-sub", { text: "Host plant species here with EcM fungal records in Canada" }));
      withRec.forEach(s => {
        const unamb = s.f.filter(f => f[2] > 0).length;
        const det = el("details.host-row");
        det.appendChild(el("summary", { html:
          `<i>${s.n}</i> <span class="muted">· ${s.g || "?"} · ${s.c === "higher" ? "higher" : "lower"} confidence</span> ` +
          `— <b>${s.f.length}</b> named fungal species` +
          (s.f.length ? ` (${unamb} with single-plant-species evidence)` : "") }));
        if (s.f.length) {
          const ul = el("ul.fungi-list");
          s.f.forEach(([name, nocc, nun]) => ul.appendChild(el("li", { html:
            `<i>${name}</i> <span class="muted">${nocc} record${nocc === 1 ? "" : "s"}` +
            `${nun ? `, ${nun} naming a single plant species` : ""}</span>` })));
          det.appendChild(ul);
        } else {
          det.appendChild(el("p.muted", { text: "Recorded with fungi identified only to genus or SH code, not to a named species." }));
        }
        summary.appendChild(det);
      });
    }
    // hosts WITHOUT records: the gap, listed compactly
    if (noRec.length) {
      summary.appendChild(el("div.site-sub", { text: `Host plant species here with no EcM fungal record in Canada (${noRec.length})` }));
      summary.appendChild(el("p.host-chips", { html: noRec.map(s =>
        `<span class="chip" title="${s.g || ""}, ${s.c} confidence"><i>${s.n}</i></span>`).join(" ") }));
    }
  }
  function fact(label, value) {
    return el("div.fact", null, [el("div.fact-v", { text: value }), el("div.fact-l", { text: label })]);
  }
}

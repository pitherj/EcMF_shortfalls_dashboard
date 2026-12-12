/* =============================================================================
   climate.js -- the climate-space explorer (manuscript Figure 3, made linked)
   -----------------------------------------------------------------------------
   Canada's climate is summarized as a 50 x 50 grid of "climate zones": mean
   annual temperature (MAT) across, mean annual precipitation (MAP) up. A map
   and its climate-space chart are linked: moving the cursor over the map finds
   the climate zone under the cursor and highlights that zone in the chart.

   The same chart is reused next to the Eltonian host map, so a candidate
   sampling site can be judged both by its hosts and by its climate.

   Data: window.ECM_DATA.climate (built by v2/R/build_data.R from WorldClim).
   ============================================================================= */

const CLIMATE_SCOPES = {
  freq: { raster: "clim_freq", title: "How common each climate is",
          value: z => z.n, kind: "freq",
          vlabel: "number of Canadian grid cells in that zone" },
  gf:   { raster: "clim_gf", title: "Climate coverage — GlobalFungi",
          value: z => z.gf, kind: "cov",
          vlabel: "share of the zone's Canadian cells with a sample" },
  comb: { raster: "clim_comb", title: "Climate coverage — GlobalFungi + GenBank",
          value: z => z.cb, kind: "cov",
          vlabel: "share of the zone's Canadian cells with a sample" }
};

/* rampColor(): pick a colour from a list of stops (t runs from 0 to 1). */
function rampColor(stops, t) {
  t = Math.max(0, Math.min(1, t));
  const p = t * (stops.length - 1), i = Math.floor(p), f = p - i;
  if (i >= stops.length - 1) return stops[stops.length - 1];
  const a = hexToRgb(stops[i]), b = hexToRgb(stops[i + 1]);
  return `rgb(${[0, 1, 2].map(k => Math.round(a[k] + (b[k] - a[k]) * f)).join(",")})`;
}
function hexToRgb(h) {
  h = String(h).replace("#", "").substring(0, 6);
  return [0, 2, 4].map(i => parseInt(h.substring(i, i + 2), 16));
}

/* zoneAtLatLng(): which climate zone (id) is at this latitude/longitude? */
function zoneAtLatLng(lat, lon) {
  const C = ECM_DATA.climate; if (!C) return null;
  const L = C.lookup;
  const col = Math.floor((lon - L.west) / L.cell), row = Math.floor((L.north - lat) / L.cell);
  if (col < 0 || row < 0 || col >= L.ncol || row >= L.nrow) return null;
  const b = L.bins[row * L.ncol + col];
  return b > 0 ? b : null;
}
/* zoneInfo(): plain-language description of one zone. */
function zoneInfo(id) {
  const C = ECM_DATA.climate;
  const z = C.zones.find(q => q.id === id); if (!z) return null;
  const dT = (C.mat.max - C.mat.min) / C.nbin, dP = (C.map.max - C.map.min) / C.nbin;
  const t0 = C.mat.min + (z.x - 1) * dT, p0 = C.map.min + (z.y - 1) * dP;
  return Object.assign({}, z, {
    matTxt: `${t0.toFixed(1)} to ${(t0 + dT).toFixed(1)} °C`,
    mapTxt: `${Math.round(p0)} to ${Math.round(p0 + dP)} mm`
  });
}

/* drawClimateSpace(): the zone grid as an SVG chart.
   Returns { highlight(zoneId) } so a map can drive it. */
function drawClimateSpace(host, spec) {
  const C = ECM_DATA.climate;
  const N = C.nbin, CELL = 8, ML = 58, MT = 10, MR = 10, MB = 42, W = N * CELL, H = N * CELL;
  const NS = "http://www.w3.org/2000/svg";
  const mk = (tag, attrs) => { const n = document.createElementNS(NS, tag);
    for (const k in attrs) n.setAttribute(k, attrs[k]); return n; };
  const svg = mk("svg", { viewBox: `0 0 ${ML + W + MR} ${MT + H + MB}`, class: "climate-svg", role: "img",
    "aria-label": `${spec.title}: Canada's climate space as a ${N} by ${N} grid of zones; mean annual ` +
      `temperature across, mean annual precipitation up. Colour shows the ${spec.vlabel}.` });

  const fmax = Math.max(...C.zones.map(z => z.n));
  const colour = z => {
    const v = spec.value(z);
    if (spec.kind === "freq") return rampColor(C.pal_freq, Math.sqrt(v) / Math.sqrt(fmax));
    return v > 0 ? rampColor(C.pal_cov, v) : "#d9d9d9";
  };
  const rects = {};
  C.zones.forEach(z => {
    const r = mk("rect", { x: ML + (z.x - 1) * CELL, y: MT + (N - z.y) * CELL,
      width: CELL, height: CELL, fill: colour(z), class: "cz" });
    const info = zoneInfo(z.id), v = spec.value(z);
    const t = mk("title", {});
    t.textContent = `MAT ${info.matTxt}; MAP ${info.mapTxt} — ` +
      (spec.kind === "freq" ? `${v} Canadian cells` : `${Math.round(100 * v)}% of the zone sampled`);
    r.appendChild(t); svg.appendChild(r); rects[z.id] = r;
  });

  const line = (x1, y1, x2, y2) => svg.appendChild(mk("line", { x1, y1, x2, y2, class: "cz-axis" }));
  const text = (x, y, s, cls) => { const t = mk("text", { x, y, class: cls }); t.textContent = s; svg.appendChild(t); };
  line(ML, MT + H, ML + W, MT + H); line(ML, MT, ML, MT + H);
  for (let i = 0; i <= 4; i++) {
    text(ML + W * i / 4, MT + H + 15, (C.mat.min + (C.mat.max - C.mat.min) * i / 4).toFixed(0), "cz-tick");
    text(ML - 6, MT + H - H * i / 4 + 4, (C.map.min + (C.map.max - C.map.min) * i / 4).toFixed(0), "cz-tick end");
  }
  text(ML + W / 2, MT + H + 34, "Mean annual temperature (°C)", "cz-title");
  const yl = mk("text", { transform: `translate(13,${MT + H / 2}) rotate(-90)`, class: "cz-title" });
  yl.textContent = "Mean annual precipitation (mm)"; svg.appendChild(yl);

  // highlight: white halo + dark core, readable on any cell colour
  const halo = mk("rect", { class: "cz-marker-halo", width: CELL, height: CELL, visibility: "hidden" });
  const mark = mk("rect", { class: "cz-marker", width: CELL, height: CELL, visibility: "hidden" });
  svg.appendChild(halo); svg.appendChild(mark);
  host.appendChild(svg);
  const hint = "Hover the map to locate a place in climate space";
  const readout = el("div.cz-readout", { text: hint });
  host.appendChild(readout);

  return {
    highlight(id) {
      const r = id != null ? rects[id] : null;
      [halo, mark].forEach(m => {
        m.setAttribute("visibility", r ? "visible" : "hidden");
        if (r) { m.setAttribute("x", r.getAttribute("x")); m.setAttribute("y", r.getAttribute("y")); }
      });
      readout.textContent = r ? r.querySelector("title").textContent : hint;
    }
  };
}

/* linkMapToClimate(): hovering `map` highlights the zone in climate chart `cs`. */
function linkMapToClimate(map, cs) {
  map.on("mousemove", e => cs.highlight(zoneAtLatLng(e.latlng.lat, e.latlng.lng)));
  map.on("mouseout", () => cs.highlight(null));
}

/* buildClimatePanel(): one scope = an Albers map (left) + climate space (right). */
function buildClimatePanel(host, scope) {
  const D = ECM_DATA, spec = CLIMATE_SCOPES[scope];
  if (!D.climate) { host.appendChild(el("div.fig-missing", { text: "Climate data unavailable." })); return; }
  const cfg = D.rasters[spec.raster];
  const mapHost = el("div.leaflet-host"), csHost = el("div.climate-space");
  const notes = {
    freq: ["Every Canadian grid cell (about 10 arc-minutes) coloured by how many cells share its " +
           "climate zone. Paler colours mark widespread climates; darker colours rarer ones.",
           "Canada's climate space: 50 × 50 zones of temperature and precipitation. Colour shows " +
           "how many Canadian cells fall in each zone. This is what the coverage panels are measured against."],
    gf:   ["Each cell coloured by the share of its climate zone's cells that hold at least one " +
           "GlobalFungi sample. Grey: the zone occurs in Canada but has never been sampled.",
           "The same climate space coloured by GlobalFungi coverage. Grey zones have no samples."],
    comb: ["As above, with GlobalFungi and GenBank locations combined. Grey: never sampled by either.",
           "Climate coverage with both sources combined. Grey zones have no samples from either source."]
  }[scope];
  host.appendChild(el("div.detail-grid", null, [
    withNote(card(spec.title + " — map", mapHost, offMapLegend(rampLegend(cfg))), notes[0]),
    withNote(card(spec.title + " — climate space", csHost), notes[1])
  ]));
  const cs = drawClimateSpace(csHost, spec);
  requestAnimationFrame(() => {
    const map = albersMap(mapHost, spec.title + ", mapped across Canada in Albers equal-area projection.");
    if (!map) return;
    addRaster(map, cfg);
    linkMapToClimate(map, cs);
  });
}

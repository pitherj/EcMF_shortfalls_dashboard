/* =============================================================================
   maps.js -- every map on the revised dashboard, all in Canada Albers
   -----------------------------------------------------------------------------
   Canada Albers Equal Area Conic is the manuscript's projection: it keeps areas
   true, so a large region on screen is a large region on the ground. Web map
   tile services do not exist in this projection, so these maps have no tiled
   basemap. Instead the "basemap" is drawn from vector data shipped with the
   dashboard (window.ECM_GEO): Canada's land in light grey, province and territory
   borders, and lakes.

   Raster maps arrive as PNGs that R (v2/R/build_data.R) has already drawn in
   Albers, along with their exact Albers extent in metres. They are placed with
   L.Proj.imageOverlay, so the browser never re-projects pixels.

   Layer order, bottom to top: Canada land fill -> raster -> province and
   territory borders + lakes -> points.
   ============================================================================= */

const SRC_STYLE = {
  GF: { color: "#2166ac", label: "GlobalFungi" },
  GB: { color: "#d95f02", label: "GenBank" }
};

const ALBERS_PROJ =
  "+proj=aea +lat_0=40 +lon_0=-96 +lat_1=50 +lat_2=70 +x_0=0 +y_0=0 +datum=NAD83 +units=m +no_defs";

/* makeAlbersCRS(): a Leaflet coordinate system for Canada Albers. The zoom
   levels are a fine series of metres-per-pixel values (each 1.15x the next) so
   the map can fit Canada snugly into any box. */
function makeAlbersCRS() {
  const res = [];
  for (let v = 40000; v > 30; v /= 1.15) res.push(v);
  return new L.Proj.CRS("ECM:AEA", ALBERS_PROJ, { resolutions: res, origin: [-4000000, 5500000] });
}

/* fitAlbers(): zoom the map so a vector layer fills it. Leaflet's own fitBounds
   only projects the two corners of a latitude/longitude box, which is wrong for
   a curved (conic) projection, so here every vertex is projected instead. */
function fitAlbers(map, layer, padPx) {
  const crs = map.options.crs, res = crs.options.resolutions;
  let minx = Infinity, miny = Infinity, maxx = -Infinity, maxy = -Infinity;
  const walk = ll => {
    if (Array.isArray(ll)) return ll.forEach(walk);
    const p = crs.project(ll);
    minx = Math.min(minx, p.x); maxx = Math.max(maxx, p.x);
    miny = Math.min(miny, p.y); maxy = Math.max(maxy, p.y);
  };
  layer.eachLayer(l => { if (l.getLatLngs) walk(l.getLatLngs()); });
  const pad = padPx == null ? 10 : padPx, size = map.getSize();
  const need = Math.max((maxx - minx) / Math.max(1, size.x - 2 * pad),
                        (maxy - miny) / Math.max(1, size.y - 2 * pad));
  let z = 0;
  for (let i = 0; i < res.length; i++) if (res[i] >= need) z = i;
  map.setView(crs.unproject(L.point((minx + maxx) / 2, (miny + maxy) / 2)), z, { animate: false });
}

/* albersMap(): the shared starting point for every map.
   Creates the map, the drawing layers ("panes") in the right order, the grey
   Canada outline and the lakes, and fits Canada into the box. */
function albersMap(container, ariaLabel) {
  if (typeof L === "undefined" || !window.ECM_GEO) {
    container.appendChild(el("div.fig-missing", { text: "Map unavailable — run v2/R/build_data.R." }));
    return null;
  }
  const map = L.map(container, { crs: makeAlbersCRS(), minZoom: 0, maxZoom: 40,
                                 scrollWheelZoom: true, attributionControl: false });
  container.setAttribute("role", "img");
  if (ariaLabel) container.setAttribute("aria-label", ariaLabel);
  map.createPane("base").style.zIndex = 250;     // grey Canada fill, under everything
  map.createPane("raster").style.zIndex = 300;
  const lakePane = map.createPane("lakes");
  lakePane.style.zIndex = 420;
  lakePane.style.pointerEvents = "none";   // clicks pass through to the map below
  map.createPane("pts").style.zIndex = 600;

  const canada = L.geoJSON(ECM_GEO.canada, {
    pane: "base", interactive: false,
    style: { color: "#7d8a91", weight: 0.6, fillColor: "#eef1f2", fillOpacity: 1 }
  }).addTo(map);
  // province / territory borders (Natural Earth, public domain), above rasters
  if (ECM_GEO.provinces) L.geoJSON(ECM_GEO.provinces, {
    pane: "lakes", interactive: false,
    style: { color: "#5f6b72", weight: 0.8, fill: false }
  }).addTo(map);
  L.geoJSON(ECM_GEO.lakes, {
    pane: "lakes", interactive: false,
    style: { color: "#8fb3cf", weight: 0.4, fillColor: "#d6e7f3", fillOpacity: 1 }
  }).addTo(map);

  const fit = () => fitAlbers(map, canada, 8);
  fit();
  setTimeout(() => { map.invalidateSize(); fit(); }, 250);
  map._fitCanada = fit;
  return map;
}

/* addRaster(): place a pre-drawn Albers PNG at its exact extent. */
function addRaster(map, cfg, opacity) {
  if (!cfg) return null;
  const b = L.bounds([cfg.ext[0], cfg.ext[1]], [cfg.ext[2], cfg.ext[3]]);
  return L.Proj.imageOverlay(cfg.png, b, { pane: "raster", opacity: opacity || 0.92 }).addTo(map);
}

/* pointLayers(): sampling locations as two toggleable layers (one per source). */
function pointLayers(map, opts) {
  opts = opts || {};
  const pts = (window.ECM_DATA && ECM_DATA.map_points) || [];
  const layers = { GF: L.layerGroup(), GB: L.layerGroup() }, counts = { GF: 0, GB: 0 };
  pts.forEach(([lat, lon, src]) => {
    counts[src]++;
    const m = L.circleMarker([lat, lon], {
      pane: "pts", radius: opts.radius || 3, weight: opts.halo ? 0.8 : 0, color: "#fff",
      fillColor: SRC_STYLE[src].color, fillOpacity: opts.opacity || 0.75
    });
    if (opts.popup !== false)
      m.bindPopup(`<b>${SRC_STYLE[src].label}</b><br>${lat.toFixed(3)}, ${lon.toFixed(3)}`);
    m.addTo(layers[src]);
  });
  if (opts.show !== false) { layers.GF.addTo(map); layers.GB.addTo(map); }
  if (opts.control === false) return { layers, counts };
  const ov = {};
  ov[`<span style="color:${SRC_STYLE.GF.color}">●</span> GlobalFungi (${fmt.n(counts.GF)})`] = layers.GF;
  ov[`<span style="color:${SRC_STYLE.GB.color}">●</span> GenBank (${fmt.n(counts.GB)})`] = layers.GB;
  L.control.layers(null, ov, { collapsed: false, position: "topright" }).addTo(map);
  return { layers, counts };
}

/* legendControl(): put a block of HTML in a map corner as a legend. */
function legendControl(map, html, pos) {
  const c = L.control({ position: pos || "bottomright" });
  c.onAdd = () => {
    const d = L.DomUtil.create("div", "map-legend");
    d.innerHTML = html;
    L.DomEvent.disableClickPropagation(d);
    return d;
  };
  c.addTo(map);
  return c;
}
/* pointKey(): a legend for the two sampling sources, placed below a map. */
function pointKey() {
  const n = { GF: 0, GB: 0 };
  ((window.ECM_DATA && ECM_DATA.map_points) || []).forEach(p => n[p[2]]++);
  return el("div.point-key", { html: ["GF", "GB"].map(s =>
    `<span class="ez-item"><span class="dot" style="background:${SRC_STYLE[s].color}"></span>` +
    `${SRC_STYLE[s].label} (${fmt.n(n[s])} locations)</span>`).join("") });
}
/* offMapLegend(): the same HTML as a map-corner legend, but as a page element
   below the map, so it never hides any of the map. */
function offMapLegend(html) { return el("div.map-legend.off-map", { html }); }
function rampLegend(cfg) {
  return `<div class="map-legend-title">${cfg.label}</div>` +
    `<div class="ramp" style="background:linear-gradient(to right,${cfg.stops.join(",")})"></div>` +
    `<div class="ramp-lab"><span>${cfg.zmin}</span><span>${cfg.zmax}</span></div>` +
    (cfg.grey ? `<div style="margin-top:3px"><span class="dot sq" style="background:${cfg.grey}"></span>Never sampled</div>` : "");
}

/* ---- Wallacean: the sampling map ---------------------------------------- */
function buildSamplingMap(container) {
  const map = albersMap(container,
    "Map of Canada in Albers equal-area projection showing ectomycorrhizal fungal " +
    "sampling locations, coloured by data source (GlobalFungi and GenBank).");
  if (!map) return;
  pointLayers(map, { radius: 3.2 });
  return map;
}

/* ---- Hutchinsonian: the ecozone map --------------------------------------
   Ecozones in their official Environment Canada colours, semi-transparent,
   with sampling points on top. Clicking an ecozone highlights it and shows its
   GlobalFungi and GenBank location counts. */
function buildEcozoneMap(container) {
  const map = albersMap(container,
    "Map of Canada's 15 terrestrial ecozones in Albers equal-area projection, with " +
    "sampling locations overlaid. Select an ecozone to see its sample counts.");
  if (!map) return;
  const base = f => ({ color: "#8b969c", weight: 0.7, fillColor: f.properties.col, fillOpacity: 0.55 });
  const hi = f => ({ color: "#1f2a30", weight: 2.4, fillColor: f.properties.col, fillOpacity: 0.85 });
  let sel = null;
  const lyr = L.geoJSON(ECM_GEO.ecozones, {
    pane: "raster", style: base,
    onEachFeature: (f, l) => {
      const p = f.properties;
      l.bindPopup(`<b>${p.NAME}</b><br>` +
        `<span class="dot" style="background:${SRC_STYLE.GF.color}"></span>GlobalFungi: ${fmt.n(p.gf || 0)}<br>` +
        `<span class="dot" style="background:${SRC_STYLE.GB.color}"></span>GenBank: ${fmt.n(p.gb || 0)}`);
      l.on("click", () => { if (sel) lyr.resetStyle(sel); l.setStyle(hi(f)); sel = l; });
    }
  }).addTo(map);
  pointLayers(map, { radius: 2.4, popup: false });
  // legend sits BELOW the map (not on it) so it never hides any of Canada
  const rows = ECM_GEO.ecozones.features.map(f => f.properties)
    .sort((a, b) => a.NAME.localeCompare(b.NAME))
    .map(p => `<span class="ez-item"><span class="dot sq" style="background:${p.col}"></span>${p.NAME}</span>`).join("");
  container.insertAdjacentElement("afterend", el("div.ecozone-key", { html: rows }));
  return map;
}

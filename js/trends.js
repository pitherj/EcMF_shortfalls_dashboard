/* =============================================================================
   trends.js -- content of the "Changes over time" page
   -----------------------------------------------------------------------------
   One small chart per key output: x = the date the update's data represent,
   y = the value. The first point is the 2026 manuscript baseline; each
   dashboard update adds one point. Hovering (or focusing) a point shows the
   update, its GlobalFungi release, GenBank pull date and Borealis version.
   Under each chart, the change since the baseline is written out in words.
   A table of every value follows the charts.

   Data: window.ECM_DATA.history (from history/updates.csv and
   history/key_outputs.csv; see pipeline/record_history.R).
   ============================================================================= */

const SF_COLORS = { Wallacean: "#d95f02", Hutchinsonian: "#c0392b", Eltonian: "#b8860b",
  Linnean: "#2c6b8f", "Prestonian": "#5c6b73", Darwinian: "#6a51a3", "Raunkiæran": "#1a9850" };
const SF_ORDER = Object.keys(SF_COLORS);
const SVGNS = "http://www.w3.org/2000/svg";

function PAGE_BUILD(main, D) {
  const H = D.history;
  const upd = H.updates;
  const updById = Object.fromEntries(upd.map(u => [u.update_id, u]));
  const byOutput = {};
  H.outputs.forEach(r => { (byOutput[r.output_id] = byOutput[r.output_id] || []).push(r); });

  main.appendChild(el("div.prose.trend-intro", { html:
    `<p>Each chart follows one key output across updates. The first point is the manuscript's ` +
    `2026 baseline; every dashboard update adds a point. ${upd.length === 1
      ? "<b>Only the baseline exists so far</b>, so each chart shows a single point."
      : `There are <b>${upd.length}</b> points so far.`} ` +
    `Shortfalls are percentages of what is missing, so a falling line means the shortfall is ` +
    `shrinking. Hover over a point for details of that update.</p>` }));

  SF_ORDER.forEach(sf => {
    const outs = Object.values(byOutput).filter(rows => rows[0].shortfall === sf);
    if (!outs.length) return;
    const sec = el("section.trend-group");
    sec.appendChild(el("h2.trend-h", { text: sf + " shortfall", style: `border-left-color:${SF_COLORS[sf]}` }));
    const grid = el("div.trend-grid");
    // shortfalls first, then context counts
    outs.sort((a, b) => (a[0].kind === "context") - (b[0].kind === "context"));
    outs.forEach(rows => grid.appendChild(trendCard(rows, SF_COLORS[sf], updById)));
    sec.appendChild(grid);
    main.appendChild(sec);
  });
  main.appendChild(trendTable(H, updById));
}

/* trendCard(): one chart card for one output. */
function trendCard(rows, color, updById) {
  rows = rows.slice().sort((a, b) => updById[a.update_id].data_date.localeCompare(updById[b.update_id].data_date));
  const k = rows[0], isPct = k.unit === "%";
  const c = card((k.kind === "context" ? "Context: " : "") + k.label);
  c.classList.add("trend-card");
  c.appendChild(trendSvg(rows, color, isPct, updById));
  const first = rows[0], last = rows[rows.length - 1];
  const now = isPct ? fmt.pct(last.value) : fmt.n(last.value);
  let txt;
  if (rows.length === 1) txt = `${now} at the 2026 baseline. Change will show from the first update.`;
  else {
    const d = last.value - first.value;
    const mag = isPct ? `${Math.abs(d).toFixed(1)} percentage points` : fmt.n(Math.abs(d));
    txt = d === 0 ? `${now}: unchanged since the 2026 baseline.`
      : `${now}: ${d < 0 ? "down" : "up"} ${mag} since the 2026 baseline.`;
  }
  c.appendChild(el("p.trend-change", { text: txt }));
  return c;
}

/* trendSvg(): points joined by a line; y from 0 to 100% (or 0 to 1.15 x max). */
function trendSvg(rows, color, isPct, updById) {
  const W = 320, Hh = 150, m = { l: 44, r: 14, t: 10, b: 26 };
  const svg = document.createElementNS(SVGNS, "svg");
  svg.setAttribute("viewBox", `0 0 ${W} ${Hh}`);
  svg.setAttribute("class", "trend-svg");
  svg.setAttribute("role", "img");
  svg.setAttribute("aria-label", `${rows[0].label}: ` + rows.map(r =>
    `${updById[r.update_id].label}, ${isPct ? fmt.pct(r.value) : fmt.n(r.value)}`).join("; "));
  const t = rows.map(r => Date.parse(updById[r.update_id].data_date));
  const tMin = Math.min(...t), tMax = Math.max(...t);
  // with one point, centre it; otherwise spread across the width
  const x = v => tMax === tMin ? (m.l + (W - m.r)) / 2 : m.l + (v - tMin) / (tMax - tMin) * (W - m.l - m.r);
  const yMax = isPct ? 100 : Math.max(...rows.map(r => r.value)) * 1.15 || 1;
  const y = v => m.t + (1 - v / yMax) * (Hh - m.t - m.b);
  const add = (tag, attrs, text) => { const n = document.createElementNS(SVGNS, tag);
    for (const a in attrs) n.setAttribute(a, attrs[a]); if (text != null) n.textContent = text;
    svg.appendChild(n); return n; };

  // recessive grid and axis labels (0, half, max)
  [0, 0.5, 1].forEach(f => {
    const v = f * yMax;
    add("line", { x1: m.l, x2: W - m.r, y1: y(v), y2: y(v), class: "trend-grid-line" });
    add("text", { x: m.l - 6, y: y(v) + 4, class: "trend-axis", "text-anchor": "end" },
        isPct ? Math.round(v) + "%" : fmt.n(v));
  });
  // x labels: year of each point
  rows.forEach((r, i) => add("text", { x: x(t[i]), y: Hh - 6, class: "trend-axis", "text-anchor": "middle" },
    updById[r.update_id].data_date.slice(0, 4)));
  // line (only when there are two or more points)
  if (rows.length > 1) add("polyline", { points: rows.map((r, i) => `${x(t[i])},${y(r.value)}`).join(" "),
    fill: "none", stroke: color, "stroke-width": 2 });
  // points, each with a larger invisible hit target and a tooltip
  rows.forEach((r, i) => {
    const u = updById[r.update_id];
    const tip = `${u.label} (${longDate(u.data_date)})\n` +
      `${isPct ? fmt.pct(r.value) : fmt.n(r.value)}` +
      (r.numerator != null && r.denominator != null ? ` — ${fmt.n(r.numerator)} of ${fmt.n(r.denominator)}` : "") +
      `\nGlobalFungi release ${u.globalfungi_release}; GenBank pulled ${longDate(u.genbank_pulled)}` +
      `\nArchive: ${u.borealis_version}`;
    add("circle", { cx: x(t[i]), cy: y(r.value), r: 5, fill: color, stroke: "#fff", "stroke-width": 2 });
    const hit = add("circle", { cx: x(t[i]), cy: y(r.value), r: 14, fill: "transparent", tabindex: 0,
      class: "trend-hit" });
    hit.appendChild(Object.assign(document.createElementNS(SVGNS, "title"), { textContent: tip }));
  });
  return svg;
}

/* trendTable(): every value, one row per output, one column per update. */
function trendTable(H, updById) {
  const upd = H.updates;
  const t = el("table.metrics.trend-table");
  t.appendChild(el("thead", null, el("tr", null, [el("th", { text: "Shortfall" }), el("th", { text: "Key output" }),
    ...upd.map(u => el("th", { text: `${u.label} (${u.data_date})` }))])));
  const tb = el("tbody");
  const ids = [...new Set(H.outputs.map(r => r.output_id))];
  ids.forEach(id => {
    const rows = H.outputs.filter(r => r.output_id === id), k = rows[0];
    tb.appendChild(el("tr", null, [el("td", { text: k.shortfall }), el("td", { text: k.label }),
      ...upd.map(u => { const r = rows.find(x => x.update_id === u.update_id);
        return el("td", { text: !r ? "—" : (k.unit === "%" ? fmt.pct(r.value) : fmt.n(r.value)) +
          (r && r.numerator != null && r.denominator != null ? ` (${fmt.n(r.numerator)} of ${fmt.n(r.denominator)})` : "") }); })]));
  });
  t.appendChild(tb);
  return withNote(card("All key outputs, by update (table view)", el("div.table-wrap", null, t)),
    "The values plotted above. Counts in brackets are the missing items and the total they are counted against.");
}

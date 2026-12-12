/* =============================================================================
   app.js -- page assembly shared by every page of the dashboard
   -----------------------------------------------------------------------------
   The site has five pages (PAGES, below). Each page's HTML sets
   <body data-page="..."> and loads one content file that defines:

     SHORTFALLS  (optional) a list of shortfalls, each with a name, colour,
                 key-number tiles (stats) and a detail() function that fills
                 its section. Pages with shortfalls get overview tiles at the
                 top and one section per shortfall.
     PAGE_BUILD  (optional) a function that fills the page's #sections element
                 itself (used by the tool, trends and methods pages).

   This file builds the navigation bar (page links, then the section links of
   the current page), the overview tiles, and the shortfall sections. Each
   shortfall section ends with a link to its section of the supplementary
   methods (SM1).
   ============================================================================= */

const PAGES = [
  { id: "main",    href: "index.html",   label: "Geography, abiotic niche & biotic niche" },
  { id: "sample",  href: "sample.html",  label: "Where to sample next" },
  { id: "other",   href: "other.html",   label: "Taxonomy, traits & genomes" },
  { id: "trends",  href: "trends.html",  label: "Changes over time" },
  { id: "methods", href: "methods.html", label: "Data & methods" }
];
/* The supplementary methods (SM1) and the anchor of each shortfall's section in
   it. SM1 is the paper's methods document, hosted with the site. */
const SM1_URL = "methods/SM1.html";
const SM1_ANCHORS = {
  linnean: "linnean-shortfall", wallacean: "wallacean-shortfall",
  prestonian: "prestonian-shortfall", darwinian: "darwinian-shortfall",
  raunkiaeran: "raunkiæran-shortfall", hutchinsonian: "hutchinsonian-shortfall",
  eltonian: "eltonian-shortfall"
};

document.addEventListener("DOMContentLoaded", () => {
  const D = window.ECM_DATA;
  if (!D) { document.body.innerHTML = "<p style='padding:2rem'>Data not found. Run <code>pipeline/build_site_data.R</code>.</p>"; return; }
  buildNav(D);
  fillUpdateDate(D);
  if (typeof SHORTFALLS !== "undefined") { buildHeroTiles(D); buildSections(D); }
  if (typeof PAGE_BUILD !== "undefined") PAGE_BUILD(document.getElementById("sections"), D);
  wireScrollSpy();
});

/* ---- shared card helpers --------------------------------------------------- */
function card(title, ...body) {
  return el("div.card", null, [el("div.card-title", { text: title }), ...body]);
}
function note(html, color) {
  return el("div.note", { html, style: color ? `border-left-color:${color}` : "" });
}
function mapCard(title, build, tall) {
  const host = el(tall ? "div.leaflet-host.tall" : "div.leaflet-host");
  const c = card(title, host);
  requestAnimationFrame(() => build(host));
  return c;
}
/* keyTile(): one key output (defined in pipeline/key_outputs.R) as a tile
   {v, l}. Shortfalls show as a percentage, with "n of N" when both are known. */
function keyTile(D, id) {
  const k = D.key[id];
  if (!k) return { v: "—", l: id };
  if (k.unit === "count") return { v: fmt.n(k.value), l: k.label };
  const nOfN = (k.numerator != null && k.denominator != null)
    ? ` (${fmt.n(k.numerator)} of ${fmt.n(k.denominator)})` : "";
  return { v: fmt.pct(k.value), l: k.label + nOfN };
}
/* longDate(): "2026-06-30" -> "30 June 2026". */
function longDate(iso) {
  if (!iso) return "—";
  const [y, m, d] = iso.split("-").map(Number);
  const months = ["January", "February", "March", "April", "May", "June", "July",
    "August", "September", "October", "November", "December"];
  return `${d} ${months[m - 1]} ${y}`;
}

/* ---- navigation: page links, then this page's sections ---------------------- */
function buildNav(D) {
  const current = document.body.dataset.page;
  const pages = document.getElementById("page-links");
  PAGES.forEach(p => {
    const a = el("a.page-link" + (p.id === current ? ".current" : ""), { href: p.href, text: p.label });
    if (p.id === current) a.setAttribute("aria-current", "page");
    pages.appendChild(a);
  });
  const links = document.getElementById("nav-links");
  if (typeof SHORTFALLS !== "undefined") {
    links.appendChild(navLink("#hub", "Overview"));
    SHORTFALLS.forEach(sf => {
      const a = navLink("#" + sf.id, sf.name);
      a.style.setProperty("--accent", sf.color);
      links.appendChild(a);
    });
  }
  document.getElementById("nav-date").textContent = "data as of " + longDate(D.meta.last_update);
}
function navLink(href, label) {
  return el("a.nav-link", { href, text: label,
    onclick: e => { e.preventDefault(); document.querySelector(href).scrollIntoView({ behavior: "smooth" }); } });
}
/* Any element with class "last-update" shows the date of the latest update, and
   any element with class "dash-version" shows the dashboard version number. */
function fillUpdateDate(D) {
  document.querySelectorAll(".last-update").forEach(n => { n.textContent = longDate(D.meta.last_update); });
  document.querySelectorAll(".dash-version").forEach(n => { n.textContent = D.meta.version; });
}

/* ---- overview: one clickable tile per shortfall ----------------------------- */
function buildHeroTiles(D) {
  const host = document.getElementById("hero");
  if (!host) return;
  const row = el("div.overview-tiles");
  SHORTFALLS.forEach(sf => {
    const s = sf.stats(D)[0];
    row.appendChild(el("a.ov-tile", {
      href: "#" + sf.id, style: `border-top:5px solid ${sf.color};background:${rgba(sf.color, .07)}`,
      onclick: e => { e.preventDefault(); document.getElementById(sf.id).scrollIntoView({ behavior: "smooth" }); }
    }, [
      el("div.ov-name", { text: sf.name + " shortfall", style: `color:${sf.color}` }),
      el("div.ov-tag", { text: sf.tagline }),
      el("div.ov-stat", { text: s.v }),
      el("div.ov-lab", { text: s.l })
    ]));
  });
  host.appendChild(row);
}

/* ---- one section per shortfall ---------------------------------------------- */
function buildSections(D) {
  const main = document.getElementById("sections");
  SHORTFALLS.forEach(sf => {
    const sec = el("section.shortfall", { id: sf.id });
    sec.style.setProperty("--accent", sf.color);
    sec.appendChild(el("div.sf-head", { style: `background:${rgba(sf.color, .12)}` },
      el("h2.sf-question", { html: `<span class="sf-title">${sf.name} shortfall</span>: ${sf.tagline}` })));
    if (sf.lead) sec.appendChild(el("p.sf-lead", { html: sf.lead }));
    const tiles = el("div.stat-tiles");
    sf.stats(D).forEach(s => tiles.appendChild(
      el("div.stat-tile", { style: `background:${rgba(sf.color, .10)};border-left:4px solid ${sf.color}` }, [
        el("div.stat-value", { text: s.v }), el("div.stat-label", { text: s.l })])));
    sec.appendChild(tiles);
    const body = el("div.sf-body");
    sf.detail(body, D);
    sec.appendChild(body);
    if (SM1_ANCHORS[sf.id]) sec.appendChild(el("p.sm1-link", { html:
      `Detailed methods: <a href="${SM1_URL}#${SM1_ANCHORS[sf.id]}" target="_blank" rel="noopener">` +
      `Supplementary methods (SM1), “${sf.name} shortfall” →</a>` }));
    main.appendChild(sec);
  });
}

/* ---- highlight the nav link for the section in view ------------------------- */
function wireScrollSpy() {
  if (typeof SHORTFALLS === "undefined") return;
  const ids = ["hub", ...SHORTFALLS.map(s => s.id)];
  const obs = new IntersectionObserver(es => es.forEach(e => {
    if (e.isIntersecting) document.querySelectorAll(".nav-link").forEach(a =>
      a.classList.toggle("active", a.getAttribute("href") === "#" + e.target.id));
  }), { rootMargin: "-45% 0px -50% 0px" });
  ids.forEach(id => { const n = document.getElementById(id); if (n) obs.observe(n); });
}

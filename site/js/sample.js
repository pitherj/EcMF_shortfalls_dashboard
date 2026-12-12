/* =============================================================================
   sample.js -- content of the "Where to sample next" page
   -----------------------------------------------------------------------------
   Brings the three sampling-related shortfalls (main page) together in one
   tool: three linked maps (Wallacean samples, Hutchinsonian climate coverage,
   Eltonian host plant species), the climate-space chart, and a click-for-
   cell-summary panel. The tool itself is built in sitefinder.js.
   ============================================================================= */

const GF = "#2166ac", GB = "#d95f02", MISS = "#9e9e9e";

function PAGE_BUILD(main, D) {
  const sec = el("section.shortfall.feature", { id: "sample-next" });
  sec.appendChild(el("div.prose.sf-lead", { html:
    "<p>This tool puts the three shortfalls on the <a href=\"index.html\">main page</a> side by side. " +
    "Map 1 shows where EcM fungi have already been sampled (Wallacean). Map 2 shows how well each " +
    "place's climate has been sampled; grey marks climates never sampled (Hutchinsonian). Map 3 " +
    "shows where EcM host plant species are many but few of them have fungal records (Eltonian). " +
    "A good candidate site is unsampled, in a poorly sampled climate, and rich in host plant " +
    "species with no known fungal partners. Map 4 shows the real landscape at the chosen spot, " +
    "to help judge access by road.</p>" +
    "<p><b>How to use it:</b> maps 1–3 move together, so zoom or pan any one of them. The " +
    "cursor on one map is shown as a ring on the other two, and its climate is highlighted in the " +
    "chart below. Click a grid cell on any of maps 1–3 for a summary of that cell; map 4 then " +
    "zooms to the same grid cell.</p>" }));
  const body = el("div.sf-body");
  buildSiteFinder(body);
  sec.appendChild(body);
  main.appendChild(sec);
}

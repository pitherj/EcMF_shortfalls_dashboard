# =============================================================================
# build_site_data.R  --  Build the data files for the dashboard website
# =============================================================================
#
# WHAT THIS DOES
# --------------
# The dashboard is a static web page: it cannot run R, so everything it shows
# must be prepared in advance and saved as small files it can load. This
# script prepares those files. It reads:
#
#   1. a data_derived/ folder of analysis outputs: either the manuscript's
#      deposit (the 2026 baseline) or a dashboard run (runs/<run-id>/);
#   2. the WorldClim 2.1 climate raster for Canada, which cannot be
#      redistributed and so is read from the manuscript's local copy;
#   3. history/updates.csv and history/key_outputs.csv (the "Changes over
#      time" data; see pipeline/record_history.R).
#
# It writes everything into site/data/:
#
#   dashboard_data.js  -- window.ECM_DATA: every number and chart series, the
#                         key outputs, the update history, the sampling points,
#                         the climate-space table
#   eltonian_cells.js  -- window.ECM_ELT: which host species are predicted in
#                         each 0.5-degree grid cell, and the fungi recorded on
#                         each host (powers the "Where to sample next" summary)
#   geo.js             -- window.ECM_GEO: Canada outline, provinces, ecozones,
#                         lakes (display only)
#   rasters/*.png      -- the raster maps, already drawn in Canada Albers
#   MANIFEST.csv       -- what was read, when, and from where (provenance)
#
# ALL MAPS ARE IN CANADA ALBERS EQUAL-AREA CONIC (the manuscript's projection).
# Raster maps are re-projected here, in R; the web page then places each PNG at
# its exact Albers extent, so no re-projection happens in the browser.
#
# THE CANADA BOUNDARY AND PROVINCES (display only)
# ------------------------------------------------
# The analyses use the manuscript's GADM-based outline, which cannot be
# redistributed. For DISPLAY, the land outline and the province/territory
# borders come from Natural Earth's 1:10 million admin-1 polygons (public
# domain; package rnaturalearthhires). Three steps keep the lines aligned
# (a design decision):
#   1. the provinces are simplified with rmapshaper, which simplifies each
#      shared border once, so neighbouring provinces keep identical edges;
#   2. the Canada outline is made by merging those simplified provinces, so
#      outline and province borders share the same points;
#   3. extra points are added along every edge (at most 0.1 degree apart).
#      The browser projects each point to Albers and joins points with
#      straight lines; with too few points, long borders such as the 49th
#      parallel were drawn as straight chords instead of curves.
#
# NO van Galen et al. DATA are read or shown anywhere (a design decision).
#
# HOW TO RUN (terminal, from the ECM_dashboard folder)
# ----------
#   Rscript pipeline/build_site_data.R  <data source folder>  <WorldClim .tif>
#
# The data source folder is the one CONTAINING data_derived/. Both arguments
# are optional; the defaults are the manuscript's deposit staging folder and
# the manuscript's WorldClim file. Takes a few minutes.
# =============================================================================

suppressPackageStartupMessages({
  library(readr)
  library(dplyr)
  library(terra)
})

# ---------------------------------------------------------------------------
# 1. Locations of inputs and outputs
#    Command-line arguments win; otherwise use the default sibling folders.
# ---------------------------------------------------------------------------
args <- commandArgs(trailingOnly = TRUE)
STAGING <- if (length(args) >= 1) args[[1]] else
  normalizePath("../ECM_borealis_staging", mustWork = FALSE)
WORLDCLIM <- if (length(args) >= 2) args[[2]] else
  normalizePath("../ECM_manuscript/data_raw/climate/wc2.1_country/CAN_wc2.1_30s_bio.tif",
                mustWork = FALSE)
OUT <- normalizePath("site/data", mustWork = FALSE)
if (!file.exists("ECM_dashboard.Rproj"))
  stop("Run this from the ECM_dashboard folder (the one with ECM_dashboard.Rproj).")
source("pipeline/key_outputs.R")

DD <- file.path(STAGING, "data_derived")            # the derived-data folder
if (!dir.exists(DD)) stop("No data_derived/ folder under: ", STAGING)
dir.create(file.path(OUT, "rasters"), recursive = TRUE, showWarnings = FALSE)

message("Staging folder : ", STAGING)
message("WorldClim file : ", WORLDCLIM)
message("Output folder  : ", OUT)

# The manuscript's map projection (copied from scripts/00_helpers.R).
CRS_ALBERS <- "+proj=aea +lat_0=40 +lon_0=-96 +lat_1=50 +lat_2=70 +x_0=0 +y_0=0 +datum=NAD83 +units=m +no_defs"
ALBERS_RES <- 5000   # pixel size (metres) of the exported raster PNGs

# Small helpers --------------------------------------------------------------
# rd(): read one CSV from data_derived/, recording it in the manifest.
manifest <- list()
rd <- function(rel) {
  p <- file.path(DD, rel)
  if (!file.exists(p)) stop("Missing input: ", p)
  manifest[[length(manifest) + 1]] <<- data.frame(
    file = rel, bytes = file.size(p),
    modified = format(file.mtime(p), "%Y-%m-%d %H:%M:%S"))
  suppressWarnings(read_csv(p, show_col_types = FALSE))
}
# gv(): the value for one exact metric string in a metric/value table.
gv <- function(df, m) {
  x <- df$value[trimws(df$metric) == m]
  if (length(x) == 0) stop("Metric not found: ", m)
  suppressWarnings(as.numeric(x[[1]]))
}
# kv(): the value for one key in a values/*.csv key/label/value table.
kv <- function(df, k) {
  x <- df$value[df$key == k]
  if (length(x) == 0) stop("Key not found: ", k)
  x[[1]]
}
num <- function(x) suppressWarnings(as.numeric(x))
nice <- function(x) tools::toTitleCase(gsub("_", " ", x))

# ---------------------------------------------------------------------------
# 2. Read the summary tables
#    These are the same files the manuscript reads for its numbers, so the
#    dashboard cannot disagree with the paper.
# ---------------------------------------------------------------------------
linn  <- rd("linnean/linnean_summary.csv")
lgen  <- rd("linnean/linnean_genus_coverage.csv")
pres  <- rd("prestonian/prestonian_summary.csv")
darw  <- rd("darwinian/darwinian_summary.csv")
dsh   <- rd("darwinian/darwinian_sh_summary.csv")
dgen  <- rd("darwinian/darwinian_genus_summary.csv")
rcov  <- rd("raunkiaeran/raunkiaeran_trait_coverage.csv")
rdis  <- rd("raunkiaeran/raunkiaeran_trait_distributions.csv")
hcnt  <- rd("hutchinsonian/hutchinsonian_ecozone_sample_counts.csv")
hval  <- rd("values/hutchinsonian_values.csv")
wval  <- rd("values/wallacean_values.csv")
tab1  <- rd("tables/table_1.csv")
tab3  <- rd("tables/table_3.csv")
elts  <- rd("eltonian/eltonian_summary.csv")
egen  <- rd("eltonian/eltonian_genus_occurrence_counts.csv")
espp  <- rd("eltonian/eltonian_species_occurrence_counts.csv")
gfst  <- rd("eltonian/eltonian_sample_type_tally_canada.csv")
gbtt  <- rd("eltonian/eltonian_genbank_tissue_tally_canada.csv")
pcnf  <- rd("eltonian/eltonian_pair_confidence.csv")
psen  <- rd("eltonian/eltonian_sensitivity_confidence.csv")
hlist <- rd("eltonian/eltonian_host_list.csv")
hmval <- rd("values/host_maps_values.csv")
gfw   <- rd("checkpoints/gf_global_comparator_cheap.csv")

gbcat <- function(cat) gbtt$n[gbtt$category == cat][[1]]
pcv <- function(set, conf, col = "n_pairs")
  pcnf[[col]][pcnf$pair_set == set & pcnf$pair_confidence == conf][[1]]

# ---------------------------------------------------------------------------
# 3. Sampling points: one row per unique location x data source
#    Only coordinates the pipeline flagged as inside Canada are kept, as in the
#    manuscript. Unique raw coordinates are used (not rounded), so the counts
#    match the manuscript's 477 GlobalFungi and 1,251 GenBank locations.
# ---------------------------------------------------------------------------
emf <- read_csv(file.path(DD, "emf_canada_em_only.csv"), show_col_types = FALSE,
                col_select = c("lat", "lon", "source", "coord_in_canada"))
manifest[[length(manifest) + 1]] <- data.frame(
  file = "emf_canada_em_only.csv", bytes = file.size(file.path(DD, "emf_canada_em_only.csv")),
  modified = format(file.mtime(file.path(DD, "emf_canada_em_only.csv")), "%Y-%m-%d %H:%M:%S"))
pts <- emf |>
  filter(!is.na(lat), !is.na(lon), coord_in_canada %in% TRUE) |>
  distinct(lat, lon, source)
n_gf_loc <- sum(pts$source == "GlobalFungi")
n_gb_loc <- sum(pts$source == "GenBank")
message("Sampling locations: GlobalFungi ", n_gf_loc, ", GenBank ", n_gb_loc,
        " (manuscript: ", kv(wval, "locations_globalfungi"), " and ",
        kv(wval, "locations_genbank"), ")")

# ---------------------------------------------------------------------------
# 4. Vector layers: Canada land outline, provinces, ecozones, lakes
#    Simplified copies (about 3 km tolerance) keep the web files small. The
#    UNsimplified outline is kept in memory for masking the rasters.
# ---------------------------------------------------------------------------
prov_sf <- sf::st_as_sf(rnaturalearthhires::states10)   # loads sf so subsetting keeps geometry
prov_sf <- sf::st_make_valid(sf::st_transform(prov_sf[prov_sf$admin == "Canada", "name"], 4326))
prov <- vect(prov_sf)
canada_ll  <- aggregate(prov)                       # one polygon: Canada's land (full detail)
canada_alb <- project(canada_ll, CRS_ALBERS)        # for masking Albers rasters

# Display copies (see "THE CANADA BOUNDARY AND PROVINCES" above).
# densify_ll(): add points along every edge, at most `step` degrees apart,
# interpolating in longitude/latitude. That keeps borders that follow a
# parallel (the 49th, the 60th) exactly on that parallel.
densify_ll <- function(x, step = 0.1) {
  crs0 <- sf::st_crs(x)
  x <- sf::st_set_crs(x, NA)                        # treat lon/lat as flat x/y
  x <- sf::st_segmentize(x, dfMaxLength = step)
  sf::st_set_crs(x, crs0)
}
prov_disp <- rmapshaper::ms_simplify(prov_sf, keep = 0.04, keep_shapes = TRUE)
canada_disp <- rmapshaper::ms_dissolve(prov_disp)
prov_disp <- densify_ll(prov_disp)
canada_disp <- densify_ll(canada_disp)

eco <- makeValid(project(vect(file.path(DD, "spatial", "ecoregions_processed.gpkg")), "EPSG:4326"))
ez <- aggregate(eco, by = "ECOZONE")
ez <- intersect(ez, canada_ll)                      # drop the marine parts
ez_names <- read_csv(file.path(DD, "spatial", "ecozone_names.csv"),
                     show_col_types = FALSE, locale = locale(encoding = "latin1"))
ez$NAME <- ez_names$NAME_EN[match(ez$ECOZONE, ez_names$ECOZONE)]
ez$gf <- hcnt$gf_locations[match(ez$NAME, hcnt$ecozone)]
ez$gb <- hcnt$gb_locations[match(ez$NAME, hcnt$ecozone)]
# Official Environment Canada ecozone colours (as in Figure S4).
ecozone_colors <- c(
  "Arctic Cordillera" = "#E9F6FD", "Atlantic Maritime" = "#B2DFDB",
  "Boreal Cordillera" = "#8BBBE4", "Boreal Plains"     = "#EDF2C3",
  "Boreal Shield"     = "#99CD75", "Hudson Plains"     = "#F1EE8B",
  "Mixedwood Plains"  = "#FFE8A2", "Montane Cordillera" = "#CBE19A",
  "Northern Arctic"   = "#C1E8FA", "Pacific Maritime"  = "#44B763",
  "Prairies"          = "#FFF799", "Southern Arctic"   = "#6DCFF6",
  "Taiga Cordillera"  = "#E7D7EA", "Taiga Plains"      = "#ECEDEE",
  "Taiga Shield"      = "#BDC0C2")
ez$col <- unname(ecozone_colors[ez$NAME])

lakes <- project(vect(file.path(DD, "spatial", "lakes_canada_albers.gpkg")), "EPSG:4326")
lakes <- intersect(makeValid(lakes), canada_ll)        # keep only the Canadian part of shared lakes

# to_geojson(): (optionally) simplify a layer, add points along its edges,
# and return it as a GeoJSON text string.
to_geojson <- function(v, keep, tol = 0.03) {
  if (inherits(v, "sf")) v <- vect(v)
  if (!is.null(tol)) v <- makeValid(simplifyGeom(v, tolerance = tol))
  # Keep polygon shapes only. Simplifying very small lake pieces can collapse
  # them into stray points or lines, which the web map would draw as a
  # location pin or a sliver. Written with sf, so the polygon-only result is
  # exactly what reaches the file.
  # (st_collection_extract only filters when every shape is a collection, so
  #  everything is first converted to one; and it looks only one level deep,
  #  so it is repeated until nothing but polygons is left.)
  # Coordinates are rounded to 4 decimal places (about 10 m) HERE, before the
  # filter, because rounding at write time can collapse tiny slivers into lines.
  s <- densify_ll(sf::st_as_sf(v))
  s <- sf::st_make_valid(sf::st_set_precision(s, 1e4))
  for (i in 1:5) {
    if (all(sf::st_geometry_type(s) %in% c("POLYGON", "MULTIPOLYGON"))) break
    s <- sf::st_collection_extract(sf::st_cast(s, "GEOMETRYCOLLECTION"), "POLYGON")
  }
  stopifnot(all(sf::st_geometry_type(s) %in% c("POLYGON", "MULTIPOLYGON")))
  s <- s[!sf::st_is_empty(s), if (length(keep)) keep else character(0)]
  tmp <- tempfile(fileext = ".geojson")
  sf::st_write(s, tmp, driver = "GeoJSON", quiet = TRUE,
               layer_options = c("COORDINATE_PRECISION=4", "WRITE_BBOX=NO"))
  paste(readLines(tmp, warn = FALSE), collapse = "")
}
geo_js <- paste0(
  "// AUTO-GENERATED by pipeline/build_site_data.R -- do not edit by hand.\n",
  "window.ECM_GEO = {\n",
  "\"canada\": ", to_geojson(canada_disp, character(0), tol = NULL), ",\n",
  "\"provinces\": ", to_geojson(prov_disp, "name", tol = NULL), ",\n",
  "\"ecozones\": ", to_geojson(ez, c("NAME", "gf", "gb", "col")), ",\n",
  "\"lakes\": ", to_geojson(lakes, character(0)), "\n};\n")
writeLines(geo_js, file.path(OUT, "geo.js"))
message("geo.js written")

# ---------------------------------------------------------------------------
# 5. Raster export helper
#    Takes a lon/lat raster, re-projects it to Canada Albers with nearest-
#    neighbour resampling (so every pixel keeps its source cell's exact value),
#    clips it to Canada, colours each pixel with `colour_fun`, and writes a
#    transparent PNG. Returns the Albers extent the page needs to place it.
# ---------------------------------------------------------------------------
albers_template <- rast(ext(project(canada_alb, CRS_ALBERS)), res = ALBERS_RES,
                        crs = CRS_ALBERS)
write_albers_png <- function(r_ll, out_name, colour_fun) {
  r <- project(r_ll, albers_template, method = "near")
  r <- mask(r, canada_alb)
  v <- values(r)[, 1]
  colv <- rep(NA_character_, length(v))
  ok <- !is.na(v)
  colv[ok] <- colour_fun(v[ok])
  m <- matrix(colv, nrow = nrow(r), ncol = ncol(r), byrow = TRUE)
  png(file.path(OUT, "rasters", out_name), width = ncol(r), height = nrow(r), bg = "transparent")
  op <- par(mar = c(0, 0, 0, 0))
  plot.new(); plot.window(xlim = c(0, 1), ylim = c(0, 1), xaxs = "i", yaxs = "i")
  rasterImage(as.raster(m), 0, 0, 1, 1, interpolate = FALSE)
  par(op); dev.off()
  e <- ext(r)
  list(png = paste0("data/rasters/", out_name),
       ext = c(e$xmin, e$ymin, e$xmax, e$ymax))     # Albers metres: W, S, E, N
}
# ramp(): map values onto a 256-colour palette between zmin and zmax.
ramp <- function(pal, zmin, zmax) function(v) {
  i <- floor((v - zmin) / (zmax - zmin) * 255) + 1
  pal[pmin(pmax(i, 1), 256)]
}
strip_alpha <- function(x) substr(x, 1, 7)   # "#RRGGBBAA" -> "#RRGGBB"

rasters <- list()

# ---------------------------------------------------------------------------
# 6. Climate explorer (Hutchinsonian; replicates 20_hutchinsonian.R steps 6-8)
#    WorldClim BIO1 (mean annual temperature) and BIO12 (mean annual
#    precipitation) are averaged to ~10 arc-minute cells, clipped to Canada,
#    and binned into a 50 x 50 grid of "climate zones". Coverage of a zone is
#    the share of its Canadian cells that contain at least one sample.
#    Palettes follow Figure 3: Batlow for frequency, reversed Temps for
#    coverage, grey for zones that occur in Canada but were never sampled.
# ---------------------------------------------------------------------------
climate <- NULL
if (file.exists(WORLDCLIM)) {
  AGG <- 20L; NBIN <- 50L
  cf <- rast(WORLDCLIM); ln <- names(cf)
  clim <- cf[[c(grep("bio_?1$", ln)[1], grep("bio_?12$", ln)[1])]]
  names(clim) <- c("MAT", "MAP")
  mr <- values(clim[["MAT"]])
  if (max(abs(mr), na.rm = TRUE) > 100) clim[["MAT"]] <- clim[["MAT"]] / 10
  clim <- aggregate(clim, fact = AGG, fun = "mean", na.rm = TRUE)
  clim <- mask(crop(clim, canada_ll), canada_ll)

  cv <- values(clim)
  ok <- !is.na(cv[, "MAT"]) & !is.na(cv[, "MAP"])
  matb <- seq(min(cv[ok, "MAT"]), max(cv[ok, "MAT"]), length.out = NBIN + 1)
  mapb <- seq(min(cv[ok, "MAP"]), max(cv[ok, "MAP"]), length.out = NBIN + 1)
  xb <- yb <- rep(NA_integer_, length(ok))
  xb[ok] <- findInterval(cv[ok, "MAT"], matb, rightmost.closed = TRUE, all.inside = TRUE)
  yb[ok] <- findInterval(cv[ok, "MAP"], mapb, rightmost.closed = TRUE, all.inside = TRUE)
  binid <- ifelse(ok, (xb - 1L) * NBIN + yb, NA_integer_)   # one number per zone

  tab <- table(binid[ok])
  zone_id <- as.integer(names(tab)); zone_n <- as.integer(tab)

  # coverage of each zone for one set of sample coordinates
  cov_for <- function(df) {
    cells <- unique(cellFromXY(clim, as.matrix(df[, c("lon", "lat")])))
    cells <- cells[!is.na(cells)]; cells <- cells[ok[cells]]
    st <- table(binid[cells])
    s <- integer(length(zone_id)); names(s) <- as.character(zone_id)
    s[names(st)] <- as.integer(st)
    as.numeric(s) / zone_n
  }
  gf_xy <- distinct(pts[pts$source == "GlobalFungi", ], lat, lon)
  cb_xy <- distinct(pts, lat, lon)
  cov_gf <- cov_for(gf_xy)
  cov_cb <- cov_for(cb_xy)

  message("Climate zones: ", length(zone_id), " (manuscript ", kv(hval, "clim_zones"), "); ",
          "never sampled GF ", sum(cov_gf == 0), " (manuscript ", kv(hval, "clim_zones_unsampled_gf"), "); ",
          "never sampled GF+GB ", sum(cov_cb == 0), " (manuscript ", kv(hval, "clim_zones_unsampled_comb"), ")")

  # a lon/lat raster in which each cell holds its zone id
  zone_r <- clim[["MAT"]]; values(zone_r) <- binid
  lu <- function(vec) { names(vec) <- as.character(zone_id); vec }
  freq_lu <- lu(zone_n); gf_lu <- lu(cov_gf); cb_lu <- lu(cov_cb)

  pal_freq <- strip_alpha(colorspace::sequential_hcl(256, "Batlow"))
  pal_cov  <- strip_alpha(colorspace::divergingx_hcl(256, "Temps", rev = TRUE))
  GREY <- "#d9d9d9"
  fmax <- max(zone_n)
  # frequency uses a square-root scale so rare climates are not all one colour
  freq_col <- function(z) { v <- sqrt(freq_lu[as.character(z)]) / sqrt(fmax)
                            pal_freq[pmin(pmax(floor(v * 255) + 1, 1), 256)] }
  cov_col <- function(lu_vec) function(z) {
    v <- lu_vec[as.character(z)]
    out <- ramp(pal_cov, 0, 1)(v); out[v <= 0] <- GREY; out }

  rasters$clim_freq <- c(write_albers_png(zone_r, "clim_freq.png", freq_col),
    list(label = "Climate frequency (Canadian cells per zone)", zmin = 1, zmax = fmax,
         stops = pal_freq[seq(1, 256, length.out = 6)], scale = "sqrt"))
  rasters$clim_gf <- c(write_albers_png(zone_r, "clim_gf.png", cov_col(gf_lu)),
    list(label = "Share of zone sampled (GlobalFungi)", zmin = "0%", zmax = "100%",
         stops = pal_cov[seq(1, 256, length.out = 6)], grey = GREY))
  rasters$clim_comb <- c(write_albers_png(zone_r, "clim_comb.png", cov_col(cb_lu)),
    list(label = "Share of zone sampled (GlobalFungi + GenBank)", zmin = "0%", zmax = "100%",
         stops = pal_cov[seq(1, 256, length.out = 6)], grey = GREY))

  # zone table + a lon/lat lookup grid so the page can tell which zone the
  # cursor is over (same grid the PNGs were drawn from)
  lv <- binid; lv[is.na(lv)] <- -1L
  e <- ext(clim)
  climate <- list(
    nbin = NBIN,
    mat = list(min = matb[1], max = matb[NBIN + 1]),
    map = list(min = mapb[1], max = mapb[NBIN + 1]),
    pal_freq = pal_freq[seq(1, 256, length.out = 11)],
    pal_cov  = pal_cov[seq(1, 256, length.out = 11)],
    zones = lapply(seq_along(zone_id), function(i) list(
      id = zone_id[i],
      x = ((zone_id[i] - 1L) %/% NBIN) + 1L, y = ((zone_id[i] - 1L) %% NBIN) + 1L,
      n = zone_n[i], gf = round(cov_gf[i], 4), cb = round(cov_cb[i], 4))),
    lookup = list(west = e$xmin, north = e$ymax, cell = res(clim)[1],
                  ncol = ncol(clim), nrow = nrow(clim), bins = as.integer(lv)),
    computed = list(zones = length(zone_id), unsamp_gf = sum(cov_gf == 0),
                    unsamp_cb = sum(cov_cb == 0)))
} else {
  warning("WorldClim raster not found -- climate explorer NOT built: ", WORLDCLIM)
}

# ---------------------------------------------------------------------------
# 7. Eltonian host maps (replicates Figure 4 of 23_eltonian_host_maps.R)
#    Per 0.5-degree cell: number of EcM host species predicted present (BIEN2
#    ranges), and the share of them with root-derived EcM fungal records in
#    Canada. Two versions: higher-confidence hosts only, and all hosts. Each
#    cell is placed in one of 16 classes (4 richness x 4 proportion), coloured
#    with Figure 4's bivariate key. The class limits are read from the
#    manuscript's own values file so the classes match Figure 4 exactly.
# ---------------------------------------------------------------------------
stack <- rast(file.path(DD, "spatial", "bien_host_species_stack.tif"))
names(stack) <- gsub("_", " ", names(stack))
hmatch <- read_csv(file.path(DD, "eltonian", "eltonian_host_matching.csv"),
                   show_col_types = FALSE, col_select = c("host_clean", "matched"))
with_data <- unique(hmatch$host_clean[hmatch$matched %in% TRUE & !is.na(hmatch$host_clean)])
hc_species <- hlist$species[hlist$host_confidence == "higher"]

sum_layers <- function(sp, zero_na) {
  r <- app(stack[[which(names(stack) %in% sp)]], "sum", na.rm = FALSE)
  if (zero_na) r <- ifel(r == 0, NA, r)
  r
}
rich_all <- sum_layers(hlist$species, TRUE)
data_all <- sum_layers(intersect(with_data, hlist$species), FALSE)
rich_hc  <- sum_layers(hc_species, TRUE)
data_hc  <- sum_layers(intersect(with_data, hc_species), FALSE)

# richness limits from "1–20, 20–32, 32–44 and 44–86" -> 20, 32, 44
rc_txt <- kv(hmval, "fig4_rich_classes")
rc_num <- as.numeric(regmatches(rc_txt, gregexpr("[0-9]+", rc_txt))[[1]])
rich_lim <- unique(rc_num[2:(length(rc_num) - 1)])     # the three inner limits
prop_lim <- c(0.10, 0.25, 0.50)
message("Figure 4 richness limits: ", paste(rich_lim, collapse = ", "))

# Figure 4's 4 x 4 colour key (J. Stevens blue-red scheme, blended in CIE-Lab)
corner_lab <- colorspace::coords(as(colorspace::hex2RGB(
  c("#e8e8e8", "#c85a5a", "#64acbe", "#574249")), "LAB"))
bivar <- character(16)
for (pc in 1:4) for (rc in 1:4) {
  u <- (rc - 1) / 3; v <- (pc - 1) / 3
  lab <- (1 - u) * (1 - v) * corner_lab[1, ] + u * (1 - v) * corner_lab[2, ] +
         (1 - u) * v * corner_lab[3, ] + u * v * corner_lab[4, ]
  bivar[(pc - 1) * 4 + rc] <- colorspace::hex(colorspace::LAB(lab[1], lab[2], lab[3]), fixup = TRUE)
}
# class code = (proportion class - 1) * 4 + richness class, 1..16
class_r <- function(rich, dat) {
  prop <- clamp(dat / rich, 0, 1)
  rcl <- classify(rich, rcl = c(-Inf, rich_lim, Inf), include.lowest = TRUE, right = TRUE) + 1
  pcl <- classify(prop, rcl = c(-Inf, prop_lim, Inf), include.lowest = TRUE, right = TRUE) + 1
  (pcl - 1) * 4 + rcl
}
elt_col <- function(v) bivar[v]
rasters$elt_hc  <- write_albers_png(class_r(rich_hc, data_hc), "elt_hc.png", elt_col)
rasters$elt_all <- write_albers_png(class_r(rich_all, data_all), "elt_all.png", elt_col)

# Per-cell host lists for the "sample here" summary. Cell index = row-major
# position in the 0.5-degree grid (row 0 = northernmost).
sv <- values(stack)                                # cells x species (0/1/NA)
sp_names <- names(stack)
cells <- list()
for (i in which(rowSums(sv, na.rm = TRUE) > 0))
  cells[[as.character(i - 1L)]] <- which(sv[i, ] == 1) - 1L

# Per host species: growth form, confidence, records, and the named fungal
# species recorded on it in Canada (with the number of records and how many of
# those named this plant as the only candidate host).
sp_info <- lapply(sp_names, function(s) {
  h <- hlist[hlist$species == s, ]
  f <- espp[espp$host_species == s, ]
  f <- f[order(-f$n_occurrences), ]
  list(n = s,
       g = if (nrow(h)) h$growth_form[1] else NA,
       c = if (nrow(h)) h$host_confidence[1] else NA,
       d = s %in% with_data,
       f = unname(Map(function(a, b, c) list(gsub("_", " ", a), b, c),
                      f$fungal_species, f$n_occurrences, f$n_records_unambiguous)))
})
e <- ext(stack)
elt_js <- paste0("// AUTO-GENERATED by pipeline/build_site_data.R -- do not edit by hand.\n",
  "window.ECM_ELT = ", jsonlite::toJSON(list(
    grid = list(west = e$xmin, north = e$ymax, cell = res(stack)[1],
                ncol = ncol(stack), nrow = nrow(stack)),
    species = sp_info, cells = cells), auto_unbox = TRUE, na = "null"), ";\n")
writeLines(elt_js, file.path(OUT, "eltonian_cells.js"))
message("eltonian_cells.js written: ", length(cells), " cells, ", length(sp_names), " host species")

# ---------------------------------------------------------------------------
# 8. The numbers and chart series (window.ECM_DATA)
# ---------------------------------------------------------------------------
sh_total <- gv(linn, "Unique UNITE v10 SH codes (combined dataset, all records)")
sh_named <- gv(linn, "Named-species SH codes: total unique across GF + GenBank (regardless of coords)")
t1 <- function(r, col = "canada") tab1[[col]][tab1$row == r][[1]]
t3 <- function(lv, col) tab3[[col]][tab3$level == lv][[1]]

totals <- list(
  # --- shared / Linnean
  sh_total = sh_total, sh_named = sh_named, sh_dark = sh_total - sh_named,
  pct_named = round(100 * sh_named / sh_total, 1),
  pct_dark  = round(100 * (sh_total - sh_named) / sh_total, 1),
  sp_named  = gv(linn, "Unique named species (UNITE taxonomy, excl. _sp; combined dataset)"),
  n_genera  = gv(linn, "Unique EcM genera (combined dataset)"),
  n_genglob = gv(linn, "Known EcM genera globally (FungalTraits)"),
  ft_in_can = gv(linn, "FungalTraits EcM genera observed in Canada"),
  pct_genglob = gv(linn, "% of FungalTraits EcM genera observed in Canada"),
  gf_sh_can  = gv(linn, "GlobalFungi: unique SH codes (Canadian dataset)"),
  gf_sh_glob = gv(gfw, "EcM SH codes detected (GlobalFungi-wide, matrix presence)"),
  gf_named_pct = gv(linn, "GlobalFungi: SH codes with species-level name (% of GF Canadian SHs)"),
  gb_named_pct = gv(linn, "GenBank: SH codes with species-level name (% of GenBank Canadian SHs)"),
  gbif_rec_seq   = gv(linn, "GBIF: physical EcM specimen records — genera WITH sequence data (Canada)"),
  gbif_rec_noseq = gv(linn, "GBIF: physical EcM specimen records — genera WITHOUT sequence data (Canada)"),
  gbif_gen_noseq = gv(linn, "GBIF: EcM genera represented (genera without sequence data)"),
  # --- Wallacean (Table 1 / Table 3)
  loc_gf = n_gf_loc, loc_gb = n_gb_loc, loc_all = nrow(distinct(pts, lat, lon)),
  t1_loc_can = t1("locations"), t1_loc_glob = t1("locations", "globalfungi_wide"),
  t1_samples_can = t1("samples_with_ecm"), t1_samples_glob = t1("samples_with_ecm", "globalfungi_wide"),
  sp_med = t3("species", "med"), sp_q1 = t3("species", "q1"), sp_q3 = t3("species", "q3"),
  sp_n = t3("species", "n"), sp_lt_can = t3("species", "pct_lt_can"), sp_lt_glob = t3("species", "pct_lt_glob"),
  sh_med = t3("sh_code", "med"), sh_n = t3("sh_code", "n"),
  sh_lt_can = t3("sh_code", "pct_lt_can"), sh_lt_glob = t3("sh_code", "pct_lt_glob"),
  # --- Hutchinsonian
  clim_zones = num(kv(hval, "clim_zones")),
  clim_unsamp_gf = num(kv(hval, "clim_zones_unsampled_gf")),
  clim_unsamp_gf_pct = num(kv(hval, "clim_zones_unsampled_gf_pct")),
  clim_unsamp_cb = num(kv(hval, "clim_zones_unsampled_comb")),
  clim_unsamp_cb_pct = num(kv(hval, "clim_zones_unsampled_comb_pct")),
  clim_cells_unsamp_cb_pct = num(kv(hval, "clim_cells_unsampled_comb_pct")),
  ez_total = nrow(hcnt), ez_sampled = sum(hcnt$total_locations > 0),
  ez_ge30 = sum(hcnt$total_locations >= 30),
  # --- Eltonian
  elt_host_denom = gv(elts, "Canadian EcM host plant species (denominator: BIEN-based native list)"),
  elt_host_canada = gv(elts, "Canadian host species with >= 1 observed EcM-fungus association in Canada (paired with fungal genus)"),
  elt_host_pct = gv(elts, "% of Canadian EcM host species with any documented fungal association in Canada (paired with fungal genus)"),
  elt_host_gf_global = gv(elts, "Canadian host species recorded as hosts in GlobalFungi root samples anywhere in the world"),
  elt_host_gb_global = gv(elts, "Canadian host species recorded as hosts in GenBank EcM records anywhere in the world"),
  elt_genera_host = gv(elts, "Canadian EcM fungal genera with >= 1 documented host species in Canada"),
  elt_named_host_can  = gv(elts, "Named EcM fungal species with >= 1 documented host species (Canada scope)"),
  elt_named_host_glob = gv(elts, "Named EcM fungal species with >= 1 documented host species (global scope; GlobalFungi root + GenBank worldwide)"),
  elt_gf_samples_total = gv(elts, "GlobalFungi samples in Canada with >= 1 EcM fungal SH code detected"),
  elt_gf_host_samples = sum(gfst$n_samples),
  elt_gf_soil = sum(gfst$n_samples[gfst$sample_type == "soil"]),
  elt_gf_root = sum(gfst$n_samples[gfst$sample_type == "root"]),
  elt_gb_total = gbcat("Total EcM fungal records"),
  elt_gb_host  = gbcat("Records with host information"),
  elt_gb_root    = gbcat("Root-derived (retained for host associations)"),
  elt_gb_unknown = gbcat("Tissue provenance unknown (blank or habitat only)"),
  elt_gb_nonroot = gbcat("Demonstrably non-root (soil, rhizosphere, duff, other tissue)"),
  elt_pairs_unamb = pcv("host x named fungal species", "unambiguous"),
  elt_pairs_amb   = pcv("host x named fungal species", "ambiguous"),
  elt_pairs_unamb_pct = pcv("host x named fungal species", "unambiguous", "pct"),
  elt_sens_hosts_all   = gv(psen, "Canadian host species with >= 1 documented association (all evidence)"),
  elt_sens_hosts_unamb = gv(psen, "Canadian host species with >= 1 documented association (unambiguous evidence only)"),
  elt_sens_named_all   = gv(psen, "Named EcM fungal species with >= 1 documented host (all evidence)"),
  elt_sens_named_unamb = gv(psen, "Named EcM fungal species with >= 1 documented host (unambiguous evidence only)"),
  elt_sens_pairs_all   = gv(psen, "Host x named-species pairs (all evidence)"),
  elt_sens_pairs_unamb = gv(psen, "Host x named-species pairs (unambiguous evidence only)"),
  elt_n_mapped_hc  = num(kv(hmval, "fig4_n_mapped_hc")),
  elt_n_mapped_all = num(kv(hmval, "fig4_n_mapped_all")),
  elt_n_hc = length(hc_species),
  # --- Prestonian / Darwinian / Raunkiaeran
  pres_pct_absent = gv(pres, "% of our EcM named taxa absent from BioTIME"),
  pres_gen_pct_absent = gv(pres, "% of our EcM genera absent from BioTIME"),
  pres_studies = gv(pres, "BioTIME studies containing matched EcM taxa"),
  pres_matches = gv(pres, "BioTIME species matching our EcM species (exact)"),
  darw_pct_absent = gv(darw, "% of our EcM species absent from MycoCosm"),
  darw_genera_pct = gv(darw, "% of our EcM genera with genome data"),
  darw_genera_n = gv(darw, "EcM genera with genome data in MycoCosm"),
  darw_sp_n = gv(darw, "EcM species with genome data in MycoCosm"),
  darw_sh_pct = gv(dsh, "% of Canadian SHs with >= 1 genome"),
  darw_sh_n = gv(dsh, "Canadian SHs with >= 1 genome"),
  raunk_host_pct = rcov$pct_documented[rcov$trait == "specific_hosts"],
  raunk_morph_min = min(rcov$pct_documented[rcov$trait_class == "Morphological/structural"]),
  raunk_n = rcov$n_total[1]
)

# Key outputs (shared definition with the history; pipeline/key_outputs.R)
key <- compute_key_outputs(DD)
key_list <- setNames(lapply(seq_len(nrow(key)), function(i) as.list(key[i, ])), key$output_id)

# Update history (the "Changes over time" page). The LAST row of updates.csv
# is the update this site build represents.
upd  <- read_csv("history/updates.csv", show_col_types = FALSE, col_types = cols(.default = "c"))
hist <- read_csv("history/key_outputs.csv", show_col_types = FALSE)
current <- upd[nrow(upd), ]

bundle <- list(
  meta = list(built = format(Sys.Date()), source = basename(STAGING),  # folder name only: this file is public
              worldclim = basename(WORLDCLIM),
              update_id = current$update_id, last_update = current$data_date,
              update_label = current$label,
              version = current$version,          # dashboard version, shown in the top tile
              globalfungi_release = current$globalfungi_release,
              genbank_pulled = current$genbank_pulled),
  totals = totals,
  key = key_list,
  history = list(
    updates = lapply(seq_len(nrow(upd)), function(i) as.list(upd[i, ])),
    outputs = lapply(seq_len(nrow(hist)), function(i) as.list(hist[i, ]))),
  linnean = list(
    sh_venn = list(gf_only = gv(linn, "All SH codes: GlobalFungi only (not in GenBank)"),
                   shared  = gv(linn, "All SH codes: shared between GlobalFungi and GenBank"),
                   gb_only = gv(linn, "All SH codes: GenBank only (not in GlobalFungi)")),
    sp_venn = list(gf_only = gv(linn, "Unique named species: GlobalFungi only"),
                   shared  = gv(linn, "Unique named species: shared between GlobalFungi and GenBank"),
                   gb_only = gv(linn, "Unique named species: GenBank only"))),
  table1 = lapply(seq_len(nrow(tab1)), function(i) as.list(tab1[i, ])),
  charts = list(
    darwinian_top_genera = {
      g <- dgen[order(-dgen$n_genomes), ][seq_len(min(20, nrow(dgen))), ]
      lapply(seq_len(nrow(g)), function(i) list(label = nice(g$genus[i]), value = g$n_genomes[i])) },
    raunk_coverage = lapply(seq_len(nrow(rcov)), function(i) list(
      label = rcov$trait_label[i], class = rcov$trait_class[i],
      n_doc = rcov$n_documented[i], n_total = rcov$n_total[i], pct = rcov$pct_documented[i])),
    raunk_fruitbody = {
      f <- rdis[rdis$trait == "fruitbody_type_template", ]
      lapply(seq_len(nrow(f)), function(i) list(label = nice(f$value[i]), value = f$n_genera[i])) },
    raunk_exploration = {
      f <- rdis[rdis$trait == "ectomycorrhiza_exploration_type_template" &
                rdis$value != "(undocumented)", ]
      lapply(seq_len(nrow(f)), function(i) list(label = nice(f$value[i]), value = f$n_genera[i])) },
    hutch_ecozones = {
      h <- hcnt[order(-hcnt$density_total), ]
      lapply(seq_len(nrow(h)), function(i) list(
        label = h$ecozone[i], gf_loc = h$gf_locations[i], gb_loc = h$gb_locations[i],
        total_loc = h$total_locations[i], area_km2 = round(h$area_km2[i]),
        gf_density = round(h$density_gf[i], 2),
        gb_density = round((h$total_locations[i] - h$gf_locations[i]) / h$area_km2[i] * 1e4, 2),
        density_total = round(h$density_total[i], 2))) },
    elt_top_pairs = {
      g <- egen[order(-egen$n_occurrences), ][seq_len(min(15, nrow(egen))), ]
      lapply(seq_len(nrow(g)), function(i) list(
        label = paste0(g$host_genus[i], " × ", g$fungal_genus[i]), value = g$n_occurrences[i])) },
    elt_gb_tissue = {
      drop <- c("Total EcM fungal records", "Records with host information",
                "Root-derived (retained for host associations)",
                "Tissue provenance unknown (blank or habitat only)",
                "Demonstrably non-root (soil, rhizosphere, duff, other tissue)")
      t <- gbtt[!gbtt$category %in% drop, ]; t <- t[order(-t$n), ]
      lapply(seq_len(nrow(t)), function(i) list(label = t$category[i], value = t$n[i])) }
  ),
  bivar = list(colors = bivar, rich_lim = rich_lim, prop_lim = prop_lim, rich_text = rc_txt),
  rasters = rasters,
  climate = climate,
  map_points = unname(Map(function(a, o, s) list(a, o, s),
                          round(pts$lat, 4), round(pts$lon, 4),
                          ifelse(pts$source == "GlobalFungi", "GF", "GB")))
)

js <- paste0("// AUTO-GENERATED by pipeline/build_site_data.R -- do not edit by hand.\n",
             "window.ECM_DATA = ",
             jsonlite::toJSON(bundle, auto_unbox = TRUE, null = "null", na = "null",
                              digits = 6), ";\n")
writeLines(js, file.path(OUT, "dashboard_data.js"))

# ---------------------------------------------------------------------------
# 9. Provenance manifest
# ---------------------------------------------------------------------------
man <- do.call(rbind, manifest)
man <- rbind(data.frame(file = paste0("BUILT ", format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
                                      " from ", basename(STAGING), " + ", basename(WORLDCLIM)),
                        bytes = NA, modified = ""), man)
write_csv(man, file.path(OUT, "MANIFEST.csv"))
message("Done. Wrote dashboard_data.js, eltonian_cells.js, geo.js, ",
        length(rasters), " raster PNGs, MANIFEST.csv")

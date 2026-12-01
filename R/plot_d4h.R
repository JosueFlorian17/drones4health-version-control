#' @title Unified Cartographic and Interactive Visualization
#' @description Unified visualization function for drone rasters, grids, vector features, and comparative dual-layer analysis.
#' When comparing two layers (\code{x} and \code{y}):
#' \itemize{
#'   \item If \code{interactive = TRUE}, renders an interactive side-by-side swipe slider widget (powered by \code{mapview} and \code{leaflet.extras2}).
#'   \item If \code{interactive = FALSE} (default), outputs a publication-ready static comparative panel via \code{ggplot2} and \code{cowplot}.
#' }
#' For a single layer: \code{interactive = TRUE} produces an interactive \code{mapview} web map, while \code{interactive = FALSE} produces a static \code{ggplot2} map.
#'
#' @param x SpatRaster, SpatVector, sf, summary data.frame, or character file path to plot (or left layer in comparative mode).
#' @param y Optional SpatRaster, SpatVector, sf, or character path. Right layer for comparative visualization (e.g., comparing NDVI vs NDWI, or Pre vs Post intervention).
#' @param interactive Logical. If \code{FALSE} (default), outputs a static \code{ggplot2} plot (or dual-panel comparison if \code{y} is provided). If \code{TRUE}, outputs an interactive swipe slider (when \code{y} is provided) or interactive \code{mapview} web map (when single layer).
#' @param grid Optional SpatVector, sf, or character path to overlay grid boundaries.
#' @param houses Optional sf, data.frame, SpatVector, or character path to CSV/Excel containing house coordinates. Automatically plotted as points or polygons.
#' @param buildings Optional alias for \code{houses}. Accepts building footprint polygons (\code{sf}) or centroids.
#' @param water Optional sf, SpatVector, or character path to delineate aquatic vector breeding habitats or water bodies.
#' @param water_color Character. Fill color for water polygons (default: "#00B0FF").
#' @param houses_filter_extent Logical. If TRUE, filters houses to only those intersecting the raster extent / footprint. If FALSE (default), retains all houses.
#' @param house_color Character. Color for house points (default: "red").
#' @param house_size Numeric. Size for house points (default: 2.0).
#' @param rgb_bands Numeric vector of length 3 (e.g. c(1, 2, 3)). If x is a multi-band raster and rgb_bands is specified, renders in true/false RGB.
#' @param palette Character. Color palette name ("viridis", "magma", "terrain", "spectral") or custom color vector (default: "viridis"). For dual comparison, specifies palette for layer x.
#' @param palette_y Character. Color palette for layer y in dual comparative mode (default: "magma").
#' @param limits Numeric vector c(min, max) to fix color scale limits for layer x.
#' @param limits_y Numeric vector c(min, max) to fix color scale limits for layer y.
#' @param title Character. Custom plot title.
#' @param max_pixels Numeric. Maximum number of pixels to render before spatial aggregation (default: 500000).
#' @param zcol Character. Optional column name to color/fill spatial vector features (e.g., \code{"proximity_level"}, \code{"risk_level"}, or \code{"dist_water_m"}).
#' @param ortho SpatRaster or character path. Optional high-resolution RGB orthomosaic to render as an underlay base layer beneath grids, vectors, or point features.
#' @param general Logical. If TRUE, transforms continuous raster layers into homogeneous mosaics filled with the overall global mean value across valid pixels before plotting (default: FALSE).
#' @param bbox Logical. If \code{TRUE} (default), expands the cartographic bounding box and renders coordinate gridlines. If \code{FALSE}, fits the canvas strictly to the spatial footprint, eliminating unnecessary white margins and outer rectangular whitespace around masked buffers.
#' @return A \code{ggplot} object (if \code{interactive = FALSE}) or an interactive \code{mapview} / \code{leaflet} slider widget (if \code{interactive = TRUE}).
#' @examples
#' \donttest{
#' if (interactive()) {
#'   library(drones4health)
#'   library(terra)
#'
#'   ndvi_file <- system.file("extdata", "ndvi.tif", package = "drones4health")
#'   ndre_file <- system.file("extdata", "ndre.tif", package = "drones4health")
#'
#'   # 1. Comparative dual-indicator: interactive mapview swipe slider
#'   d4h_plot(x = ndvi_file, y = ndre_file, interactive = TRUE)
#'
#'   # 2. Comparative dual-indicator: static publication panel
#'   p_dual <- d4h_plot(x = ndvi_file, y = ndre_file, interactive = FALSE)
#'   print(p_dual)
#'
#'   # 3. Single indicator: static map
#'   p_single <- d4h_plot(x = ndvi_file, interactive = FALSE)
#'   print(p_single)
#'
#'   # 4. Homogeneous general scene baseline plot
#'   p_gen <- d4h_plot(x = ndvi_file, general = TRUE)
#'   print(p_gen)
#' }
#' }
#' @export
d4h_plot <- function(x = NULL, y = NULL, interactive = FALSE, grid = NULL, houses = NULL,
                     buildings = NULL, water = NULL, features = NULL, water_color = "#00B0FF",
                     houses_filter_extent = FALSE, house_color = "red", house_size = 2.0,
                     rgb_bands = NULL, palette = "viridis", palette_y = "magma",
                     limits = NULL, limits_y = NULL, title = NULL, max_pixels = 500000,
                     zcol = NULL, ortho = NULL, general = FALSE, bbox = TRUE,
                     scale_bar = TRUE, north_arrow = TRUE, scale_pos = "bl", north_pos = "tr",
                     scale = NULL, north = NULL, raster_in = NULL) {

  if (is.null(x) && !is.null(raster_in)) x <- raster_in
  if (!is.null(scale)) scale_bar <- scale
  if (!is.null(north)) north_arrow <- north

  # Support buffer analysis compound object (from d4h_indicator_buffer or custom list)
  buffer_poly <- NULL
  if (inherits(x, "d4h_buffer_analysis") || (is.list(x) && !inherits(x, c("sf", "SpatVector", "SpatRaster", "data.frame")))) {
    if ("buffer" %in% names(x)) buffer_poly <- x$buffer
    if (is.null(houses) && !is.null(x$houses)) houses <- x$houses
    if (is.null(grid) && !is.null(x$grid)) grid <- x$grid
    if (!is.null(x$raster)) {
      x <- x$raster
    } else if (!is.null(x$sf)) {
      x <- x$sf
    }
  }
  if (!is.null(y) && (inherits(y, "d4h_buffer_analysis") || (is.list(y) && !inherits(y, c("sf", "SpatVector", "SpatRaster", "data.frame"))))) {
    if (!is.null(y$raster)) {
      y <- y$raster
    } else if (!is.null(y$sf)) {
      y <- y$sf
    }
  }
  if (!is.null(grid) && is.list(grid) && !inherits(grid, c("sf", "SpatVector", "SpatRaster")) && !is.null(grid$sf)) {
    grid <- grid$sf
  }

  # Unpack combined features if provided (e.g. from d4h_combine_features)
  if (!is.null(features)) {
    if (inherits(features, "sf") && "feature_type" %in% names(features)) {
      if (is.null(water)) {
        w_sub <- features[features$feature_type == "Water", ]
        if (nrow(w_sub) > 0) water <- w_sub
      }
      if (is.null(houses) && is.null(buildings)) {
        b_sub <- features[features$feature_type == "Building", ]
        if (nrow(b_sub) > 0) houses <- b_sub
      }
    } else if (is.null(x)) {
      x <- features
    }
  }

  # Soporte de alias: buildings -> houses
  if (is.null(houses) && !is.null(buildings)) {
    houses <- buildings
  }

  # Soporte intuitivo si el usuario pasa el nombre de la variable temática en 'x'
  # Ej: d4h_plot(x = "dist_water_m", houses = riesgo_casas, water = agua_sam, ortho = r_rgb)
  if (is.character(x) && length(x) == 1L && !file.exists(x)) {
    if (!is.null(houses) && inherits(houses, c("sf", "data.frame", "SpatVector")) && x %in% names(houses)) {
      if (is.null(zcol)) zcol <- x
      x <- houses
      houses <- NULL
    } else if (!is.null(water) && inherits(water, c("sf", "data.frame", "SpatVector")) && x %in% names(water)) {
      if (is.null(zcol)) zcol <- x
      x <- water
      water <- NULL
    } else if (!is.null(ortho)) {
      if (is.null(zcol)) zcol <- x
      x <- ortho
    }
  }

  if (is.null(x)) {
    if (!is.null(houses)) {
      x <- houses
      houses <- NULL
    } else if (!is.null(water)) {
      x <- water
      water <- NULL
    } else if (!is.null(ortho)) {
      x <- ortho
    } else {
      stop("You must provide at least one layer to visualize ('x', 'houses', 'buildings', 'water' or 'ortho').", call. = FALSE)
    }
  }

  # If general = TRUE, convert raster layers to homogeneous scene mean mosaic
  if (isTRUE(general)) {
    .make_general_mosaic <- function(item) {
      if (is.null(item)) return(NULL)
      r_obj <- .ensure_raster(item, mask_zeros = FALSE)
      m_val <- as.numeric(terra::global(r_obj, "mean", na.rm = TRUE)[, 1])
      r_out <- terra::ifel(!is.na(r_obj) & r_obj != 0, m_val, NA)
      names(r_out) <- paste0(names(r_obj), "_mean")
      r_out
    }
    x <- .make_general_mosaic(x)
    if (!is.null(y)) {
      y <- .make_general_mosaic(y)
    }
    if (is.null(title)) {
      title <- paste0("General Scene Mean Baseline (", names(x)[1], ")")
    }
  }

  # Limites inteligentes por defecto para indices normalizados y de vegetacion
  .detect_default_limits <- function(obj) {
    nm <- ""
    if (inherits(obj, "SpatRaster")) {
      nm <- tolower(names(obj[[1]])[1])
    } else if (is.character(obj) && length(obj) == 1L) {
      nm <- tolower(basename(obj))
    }
    if (nzchar(nm)) {
      if (grepl("ndvi|savi|gndvi|ndre|vari|evi", nm)) {
        return(c(-0.1, 0.9))
      } else if (grepl("ndwi|mndwi|ndbi", nm)) {
        return(c(-0.5, 0.8))
      }
    }
    NULL
  }

  if (is.null(limits)) {
    limits <- .detect_default_limits(x)
  }
  if (is.null(limits_y) && !is.null(y)) {
    limits_y <- .detect_default_limits(y)
  }

  # ============================================================================
  # MODO 1: COMPARACION DE DOS INDICADORES (x e y presentes)
  # ============================================================================
  if (!is.null(y)) {
    if (isTRUE(interactive)) {
      # MODO INTERACTIVO: SLIDER COMPARATIVO ROBUSTO CON LEAFLET.EXTRAS2 WRAPPED EN MAPVIEW
      if (!requireNamespace("leaflet", quietly = TRUE) || !requireNamespace("leaflet.extras2", quietly = TRUE) || !requireNamespace("raster", quietly = TRUE)) {
        stop("For interactive swipe slider ('interactive = TRUE'), install leaflet, leaflet.extras2, and raster: install.packages(c('leaflet', 'leaflet.extras2', 'raster'))", call. = FALSE)
      }

      # Auto-rasterizar si x o y son capas vectoriales sf / SpatVector
      if (inherits(x, c("sf", "SpatVector")) || inherits(y, c("sf", "SpatVector"))) {
        r_ref <- if (!is.null(ortho)) .ensure_raster(ortho, mask_zeros = FALSE) else NULL
        if (is.null(r_ref)) {
          ext_b <- if (inherits(x, c("sf", "SpatVector"))) terra::ext(terra::vect(x)) else terra::ext(x)
          crs_b <- if (inherits(x, c("sf", "SpatVector"))) sf::st_crs(x)$wkt else terra::crs(x)
          r_ref <- terra::rast(ext_b, nrows = 600, ncols = 600, crs = crs_b)
        }
        field_x <- if (!is.null(zcol) && inherits(x, c("sf", "data.frame")) && zcol %in% names(x)) zcol else 1
        field_y <- if (!is.null(zcol) && inherits(y, c("sf", "data.frame")) && zcol %in% names(y)) zcol else 1
        if (inherits(x, c("sf", "SpatVector"))) {
          x <- terra::rasterize(terra::vect(x), r_ref[[1]], field = field_x, background = NA)
          names(x) <- if (is.null(title)) "Layer 1" else title
        }
        if (inherits(y, c("sf", "SpatVector"))) {
          y <- terra::rasterize(terra::vect(y), r_ref[[1]], field = field_y, background = NA)
          names(y) <- "Layer 2"
        }
      }

      # 1. Preparar capas raster
      r_x <- .ensure_raster(x, mask_zeros = FALSE)
      r_y <- .ensure_raster(y, mask_zeros = FALSE)

      name_x <- if (!is.null(title)) title else if (is.character(x) && length(x) == 1L) tools::file_path_sans_ext(basename(x)) else names(r_x)[1]
      name_y <- if (is.character(y) && length(y) == 1L) tools::file_path_sans_ext(basename(y)) else names(r_y)[1]

      # 2. Re-alinear y muestrear de forma segura para visualizacion web fluida
      .prep_interactive_raster <- function(r_in, max_px) {
        r_in[is.nan(r_in) | is.infinite(r_in) | r_in == 0] <- NA
        tot <- terra::ncell(r_in)
        if (tot > max_px) {
          fact <- ceiling(sqrt(tot / max_px))
          r_in <- terra::aggregate(r_in, fact = fact, fun = "mean", na.rm = TRUE)
        }
        if (!is.na(terra::crs(r_in)) && terra::crs(r_in) != "") {
          r_in <- terra::project(r_in, "EPSG:3857", method = "bilinear")
        }
        r_rast <- raster::raster(r_in)
        if (raster::ncell(r_rast) > 400000) {
          r_rast <- raster::sampleRegular(r_rast, size = 400000, asRaster = TRUE)
        }
        r_rast
      }

      rx_prep <- .prep_interactive_raster(r_x, max_pixels)
      ry_prep <- .prep_interactive_raster(r_y, max_pixels)

      # 3. Construir paletas de color Leaflet (alineadas con d4h_plot estatico)
      .calc_swipe_breaks <- function(lim, n = 5) {
        if (is.null(lim) || length(lim) < 2) return(5)
        b <- scales::breaks_extended(n = n)(lim)
        b <- b[b >= lim[1] & b <= lim[2]]
        if (length(b) < 2) b <- pretty(lim, n = n)
        diffs <- round(diff(b), 6)
        if (length(unique(diffs)) > 1) {
          step <- min(diffs)
          b <- seq(min(b), max(b), by = step)
        }
        if (length(b) >= 2) b else 5
      }

      .build_pal <- function(pal_name, r_layer, custom_lims) {
        vals <- raster::values(r_layer)
        vals_fin <- vals[!is.na(vals) & is.finite(vals)]
        rng <- if (!is.null(custom_lims)) custom_lims else stats::quantile(vals_fin, probs = c(0.02, 0.98), na.rm = TRUE)
        if (rng[1] == rng[2]) rng <- c(rng[1] - 0.5, rng[2] + 0.5)

        leaflet_pal <- if (pal_name == "viridis") {
          "viridis"
        } else if (pal_name == "magma") {
          "magma"
        } else if (pal_name == "spectral") {
          "Spectral"
        } else if (pal_name == "terrain") {
          grDevices::terrain.colors(10)
        } else if (length(pal_name) > 1) {
          pal_name
        } else {
          "viridis"
        }

        list(
          fn     = leaflet::colorNumeric(palette = leaflet_pal, domain = c(rng[1] - 1e-4, rng[2] + 1e-4), na.color = "transparent"),
          fn_rev = leaflet::colorNumeric(palette = leaflet_pal, domain = rng, reverse = TRUE, na.color = "transparent"),
          rng    = rng,
          bins   = .calc_swipe_breaks(rng, n = 5)
        )
      }

      pal_x_info <- .build_pal(palette, rx_prep, limits)
      pal_y_info <- .build_pal(palette_y, ry_prep, limits_y)

      rx_prep <- raster::clamp(rx_prep, lower = pal_x_info$rng[1], upper = pal_x_info$rng[2])
      ry_prep <- raster::clamp(ry_prep, lower = pal_y_info$rng[1], upper = pal_y_info$rng[2])

      # 4. Crear mapa interactivo con control sidebyside y panes separados
      m <- leaflet::leaflet() |>
        leaflet::addMapPane("leftPane", zIndex = 410) |>
        leaflet::addMapPane("rightPane", zIndex = 420) |>
        leaflet::addProviderTiles("Esri.WorldImagery", group = "Satellite") |>
        leaflet::addProviderTiles("CartoDB.Positron", group = "CartoDB") |>
        leaflet::addLayersControl(baseGroups = c("Satellite", "CartoDB"), position = "topright") |>
        leaflet::addRasterImage(
          rx_prep,
          colors = pal_x_info$fn,
          layerId = "left_layer",
          group = name_x,
          project = FALSE,
          options = leaflet::gridOptions(pane = "leftPane")
        ) |>
        leaflet::addRasterImage(
          ry_prep,
          colors = pal_y_info$fn,
          layerId = "right_layer",
          group = name_y,
          project = FALSE,
          options = leaflet::gridOptions(pane = "rightPane")
        ) |>
        leaflet.extras2::addSidebyside(
          layerId = "swipe_slider",
          leftId = "left_layer",
          rightId = "right_layer"
        ) |>
        leaflet::addLegend(
          pal       = pal_x_info$fn_rev,
          values    = pal_x_info$rng,
          bins      = pal_x_info$bins,
          labFormat = leaflet::labelFormat(transform = function(val) sort(val, decreasing = TRUE)),
          na.label  = NULL,
          title     = paste0(name_x, " (Left)"),
          opacity   = 1,
          position  = "bottomleft"
        ) |>
        leaflet::addLegend(
          pal       = pal_y_info$fn_rev,
          values    = pal_y_info$rng,
          bins      = pal_y_info$bins,
          labFormat = leaflet::labelFormat(transform = function(val) sort(val, decreasing = TRUE)),
          na.label  = NULL,
          title     = paste0(name_y, " (Right)"),
          opacity   = 1,
          position  = "bottomright"
        )

      # JS Hook para reconectar y sincronizar el swipe en el cliente
      js_hook <- htmlwidgets::JS(
        "function(el, x) {",
        "  var map = this;",
        "  var leftLayer = map.layerManager.getLayer('image', 'left_layer');",
        "  var rightLayer = map.layerManager.getLayer('image', 'right_layer');",
        "  var ctrl = map.controls.get('swipe_slider');",
        "  if (ctrl) {",
        "    if (leftLayer) ctrl.setLeftLayers(leftLayer);",
        "    if (rightLayer) ctrl.setRightLayers(rightLayer);",
        "  }",
        "}"
      )
      m <- htmlwidgets::onRender(m, js_hook)

      # Superposicion opcional de agua, grilla o casas
      if (!is.null(water)) {
        sf_water <- if (inherits(water, "SpatVector")) sf::st_as_sf(water) else if (inherits(water, "sf")) water else sf::st_read(water, quiet = TRUE)
        sf_w_wgs <- sf::st_transform(sf_water, 4326)
        m <- m |> leaflet::addPolygons(data = sf_w_wgs, fillColor = water_color, color = "#01579B", fillOpacity = 0.65, weight = 1.2)
      }

      if (!is.null(grid)) {
        sf_grid <- if (inherits(grid, "SpatVector")) sf::st_as_sf(grid) else if (inherits(grid, "sf")) grid else sf::st_read(grid, quiet = TRUE)
        sf_grid_wgs <- sf::st_transform(sf_grid, 4326)
        m <- m |> leaflet::addPolygons(data = sf_grid_wgs, color = "black", weight = 1.2, fill = FALSE, opacity = 0.85)
      }

      if (!is.null(houses)) {
        sf_h <- .d4h_prepare_houses_sf(houses, r_x, houses_filter_extent)
        sf_h_wgs <- sf::st_transform(sf_h, 4326)
        m <- m |> leaflet::addCircleMarkers(data = sf_h_wgs, color = house_color, radius = house_size * 2, fillOpacity = 0.9)
      }

      # Retornar objeto clase mapview
      if (requireNamespace("mapview", quietly = TRUE)) {
        return(methods::new("mapview", object = list(), map = m))
      } else {
        return(m)
      }

    } else {
      # MODO ESTATICO: PANEL COMPARATIVO SIDE-BY-SIDE VIA GGPLOT2
      name_x <- if (is.character(x) && length(x) == 1L) tools::file_path_sans_ext(basename(x)) else "Layer X"
      name_y <- if (is.character(y) && length(y) == 1L) tools::file_path_sans_ext(basename(y)) else "Layer Y"

      if (inherits(x, "SpatRaster")) name_x <- names(x)[1]
      if (inherits(y, "SpatRaster")) name_y <- names(y)[1]
      if (inherits(x, c("sf", "SpatVector"))) name_x <- if (!is.null(title)) title else "Spectral"
      if (inherits(y, c("sf", "SpatVector"))) name_y <- "SAM"

      p1 <- d4h_plot(
        x                    = x,
        interactive          = FALSE,
        grid                 = grid,
        houses               = houses,
        water                = water,
        water_color          = water_color,
        houses_filter_extent = houses_filter_extent,
        house_color          = house_color,
        house_size           = house_size,
        palette              = palette,
        limits               = limits,
        title                = name_x,
        zcol                 = zcol,
        ortho                = ortho,
        max_pixels           = max_pixels,
        bbox                 = bbox,
        scale_bar            = scale_bar,
        north_arrow          = north_arrow,
        scale_pos            = scale_pos,
        north_pos            = north_pos
      )

      p2 <- d4h_plot(
        x                    = y,
        interactive          = FALSE,
        grid                 = grid,
        houses               = houses,
        water                = water,
        water_color          = water_color,
        houses_filter_extent = houses_filter_extent,
        house_color          = house_color,
        house_size           = house_size,
        palette              = palette_y,
        limits               = limits_y,
        title                = name_y,
        zcol                 = zcol,
        ortho                = ortho,
        max_pixels           = max_pixels,
        bbox                 = bbox,
        scale_bar            = scale_bar,
        north_arrow          = north_arrow,
        scale_pos            = scale_pos,
        north_pos            = north_pos
      )

      p_combined <- if (requireNamespace("cowplot", quietly = TRUE)) {
        cowplot::plot_grid(p1, p2, ncol = 2, align = "hv")
      } else if (requireNamespace("gridExtra", quietly = TRUE)) {
        gridExtra::grid.arrange(p1, p2, ncol = 2)
      } else {
        warning("Packages 'cowplot' or 'gridExtra' recommended for multi-panel static plots.", call. = FALSE)
        p1
      }

      if (!is.null(title)) {
        p_combined <- if (requireNamespace("cowplot", quietly = TRUE)) {
          title_p <- cowplot::ggdraw() + cowplot::draw_label(title, fontface = "bold", size = 13, hjust = 0.5)
          cowplot::plot_grid(title_p, p_combined, ncol = 1, rel_heights = c(0.1, 1))
        } else {
          p_combined
        }
      }

      return(p_combined)
    }
  }

  # ============================================================================
  # MODO 2: VISUALIZACION DE UNA SOLA CAPA
  # ============================================================================
  # 1. Resolver entrada si es ruta de archivo
  if (is.character(x) && length(x) == 1L) {
    if (!file.exists(x)) stop(paste("File not found:", x), call. = FALSE)
    x <- terra::rast(x)
  }

  # Helper to compute aligned, nicely rounded breaks across static & interactive legends
  .calc_shared_breaks <- function(lim, n = 5) {
    if (is.null(lim) || length(lim) < 2) return(NULL)
    b <- scales::breaks_extended(n = n)(lim)
    b <- b[b >= lim[1] & b <= lim[2]]
    if (length(b) < 2) b <- pretty(lim, n = n)
    diffs <- round(diff(b), 6)
    if (length(unique(diffs)) > 1) {
      step <- min(diffs)
      b <- seq(min(b), max(b), by = step)
    }
    b
  }

  shared_breaks <- if (!is.null(limits)) .calc_shared_breaks(limits, n = 5) else NULL

  # Submodo 2A: Interactivo para una sola capa (mapview)
  if (isTRUE(interactive)) {
    if (!requireNamespace("mapview", quietly = TRUE) || !requireNamespace("raster", quietly = TRUE)) {
      stop("For interactive visualization ('interactive = TRUE'), install mapview and raster: install.packages(c('mapview', 'raster'))", call. = FALSE)
    }

    if (requireNamespace("mapview", quietly = TRUE)) {
      mapview::mapviewOptions(na.color = "transparent")
    }

    col_fun <- if (palette == "viridis") {
      viridisLite::viridis
    } else if (palette == "magma") {
      viridisLite::magma
    } else if (tolower(palette) %in% c("spectral", "rdylgn")) {
      grDevices::colorRampPalette(c("#d73027", "#f46d43", "#fdae61", "#fee08b", "#ffffbf", "#d9ef8b", "#a6d96a", "#66bd63", "#1a9850", "#006837"))
    } else if (palette == "terrain") {
      grDevices::terrain.colors
    } else if (is.character(palette) && length(palette) > 1) {
      grDevices::colorRampPalette(palette)
    } else {
      viridisLite::viridis
    }

    col_name_leaflet <- if (palette %in% c("viridis", "magma", "inferno", "plasma", "cividis")) {
      palette
    } else if (tolower(palette) %in% c("spectral", "rdylgn")) {
      c("#d73027", "#f46d43", "#fdae61", "#fee08b", "#ffffbf", "#d9ef8b", "#a6d96a", "#66bd63", "#1a9850", "#006837")
    } else if (is.character(palette) && length(palette) > 1) {
      palette
    } else {
      "viridis"
    }

    m <- if (inherits(x, "SpatRaster")) {
      r_work <- x[[1]]
      var_name <- if (!is.null(title)) title else names(r_work)[1]
      var_name <- gsub("[/\\\\:*?\"<>|]", "_", var_name)
      if (is.null(var_name) || nchar(trimws(var_name)) == 0L) var_name <- "Raster_Layer"
      r_work[is.nan(r_work) | is.infinite(r_work) | r_work == 0] <- NA

      total_cells <- terra::ncell(r_work)
      if (total_cells > max_pixels) {
        agg_fact <- ceiling(sqrt(total_cells / max_pixels))
        r_work <- terra::aggregate(r_work, fact = agg_fact, fun = "mean", na.rm = TRUE)
      }
      clean_basemaps <- c("Esri.WorldImagery", "CartoDB.Positron")
      r_raster <- raster::raster(r_work)
      names(r_raster) <- gsub("[/\\\\:*?\"<>|]", "_", names(r_raster))
      eff_lim <- limits
      if (is.null(eff_lim)) {
        r_vals <- raster::values(r_raster)
        r_vals <- r_vals[is.finite(r_vals)]
        if (length(r_vals) > 0) eff_lim <- range(r_vals, na.rm = TRUE)
      }
      eff_breaks <- if (!is.null(shared_breaks)) shared_breaks else if (!is.null(eff_lim)) .calc_shared_breaks(eff_lim, n = 5) else NULL
      if (!is.null(eff_lim) && diff(eff_lim) > 0) {
        at_vals <- seq(eff_lim[1], eff_lim[2], length.out = 30)
        mv <- mapview::mapview(r_raster, col.regions = col_fun, layer.name = var_name, at = at_vals, na.color = "transparent", legend = FALSE, map.types = clean_basemaps)
        pal_rev <- leaflet::colorNumeric(col_name_leaflet, domain = eff_lim, reverse = TRUE)
        mv@map <- leaflet::addLegend(
          mv@map,
          pal = pal_rev,
          values = eff_lim,
          bins = if (!is.null(eff_breaks)) eff_breaks else 5,
          labFormat = leaflet::labelFormat(transform = function(val) sort(val, decreasing = TRUE)),
          na.label = NULL,
          title = var_name,
          position = "topright",
          opacity = 1
        )
        mv
      } else {
        mapview::mapview(r_raster, col.regions = col_fun, layer.name = var_name, na.color = "transparent", map.types = clean_basemaps)
      }
    } else if (inherits(x, "SpatVector") || inherits(x, "sf")) {
      clean_basemaps <- c("Esri.WorldImagery", "CartoDB.Positron")
      sf_x <- if (inherits(x, "SpatVector")) sf::st_as_sf(x) else x
      fill_c <- if (!is.null(zcol)) {
        zcol
      } else {
        mean_cols <- grep("(_mean|_media)$", names(sf_x), value = TRUE)
        if (length(mean_cols) > 0) {
          mean_cols[1]
        } else if ("surveillance_priority" %in% names(sf_x)) {
          "surveillance_priority"
        } else if ("proximity_level" %in% names(sf_x)) {
          "proximity_level"
        } else if ("risk_level" %in% names(sf_x)) {
          "risk_level"
        } else if ("proximity_score" %in% names(sf_x)) {
          "proximity_score"
        } else {
          num_cols <- names(sf_x)[sapply(sf_x, is.numeric)]
          ign_cols <- c("id", "grid_id", "row", "col", "area_m2", "centroid_x", "centroid_y", "pixeles",
                        names(sf_x)[grepl("_pixeles$", names(sf_x))])
          cand <- setdiff(num_cols, ign_cols)
          if (length(cand) > 0) cand[1] else num_cols[1]
        }
      }

      layer_lbl <- if (!is.null(title)) gsub("[/\\\\:*?\"<>|]", "_", title) else if (!is.null(fill_c)) fill_c else "Spatial_Layer"
      if (!is.null(fill_c) && !is.na(fill_c) && fill_c %in% names(sf_x)) {
        if (is.numeric(sf_x[[fill_c]])) {
          eff_lim <- limits
          if (is.null(eff_lim)) {
            v_fin <- sf_x[[fill_c]][is.finite(sf_x[[fill_c]])]
            if (length(v_fin) > 0) eff_lim <- range(v_fin, na.rm = TRUE)
          }
          eff_breaks <- if (!is.null(shared_breaks)) shared_breaks else if (!is.null(eff_lim)) .calc_shared_breaks(eff_lim, n = 5) else NULL
          if (!is.null(eff_lim) && diff(eff_lim) > 0) {
            at_vals <- seq(eff_lim[1], eff_lim[2], length.out = 30)
            mv <- mapview::mapview(sf_x, zcol = fill_c, col.regions = col_fun, at = at_vals, alpha.regions = 0.65, layer.name = layer_lbl, legend = FALSE, map.types = clean_basemaps)
            pal_rev <- leaflet::colorNumeric(col_name_leaflet, domain = eff_lim, reverse = TRUE)
            mv@map <- leaflet::addLegend(
              mv@map,
              pal = pal_rev,
              values = eff_lim,
              bins = if (!is.null(eff_breaks)) eff_breaks else 5,
              labFormat = leaflet::labelFormat(transform = function(val) sort(val, decreasing = TRUE)),
              na.label = NULL,
              title = layer_lbl,
              position = "topright",
              opacity = 1
            )
            mv
          } else {
            mapview::mapview(sf_x, zcol = fill_c, col.regions = col_fun, alpha.regions = 0.65, layer.name = layer_lbl, map.types = clean_basemaps)
          }
        } else {
          mapview::mapview(sf_x, zcol = fill_c, col.regions = col_fun, alpha.regions = 0.65, layer.name = layer_lbl, map.types = clean_basemaps)
        }
      } else {
        mapview::mapview(sf_x, layer.name = layer_lbl, map.types = clean_basemaps)
      }
    } else {
      stop("Interactive mapview requires a SpatRaster, SpatVector, or sf object.", call. = FALSE)
    }

    if (!is.null(ortho)) {
      r_ortho <- if (is.character(ortho)) terra::rast(ortho) else ortho
      if (terra::ncell(r_ortho) > max_pixels) {
        fact <- ceiling(sqrt(terra::ncell(r_ortho) / max_pixels))
        r_ortho <- terra::aggregate(r_ortho, fact = fact, fun = "mean", na.rm = TRUE)
      }
      if (terra::nlyr(r_ortho) >= 3) {
        rb <- raster::brick(r_ortho[[1:3]])
        m <- mapview::viewRGB(rb, 1, 2, 3, layer.name = "Orthomosaic (RGB)", map.types = clean_basemaps) + m
      } else {
        r_single <- raster::raster(r_ortho[[1]])
        m <- mapview::mapview(r_single, layer.name = "Orthomosaic", map.types = clean_basemaps) + m
      }
    }

    if (!is.null(water)) {
      sf_w <- if (inherits(water, "SpatVector")) sf::st_as_sf(water) else if (inherits(water, "sf")) water else sf::st_read(water, quiet = TRUE)
      m <- m + mapview::mapview(sf_w, col.regions = water_color, color = "#01579B", alpha.regions = 0.65, layer.name = "Water Bodies", map.types = clean_basemaps)
    }

    if (!is.null(grid)) {
      sf_grid <- if (inherits(grid, "SpatVector")) sf::st_as_sf(grid) else if (inherits(grid, "sf")) grid else sf::st_read(grid, quiet = TRUE)
      m <- m + mapview::mapview(sf_grid, color = "black", alpha.regions = 0, lwd = 1.2, layer.name = "Grid", map.types = clean_basemaps)
    }

    if (!is.null(houses)) {
      sf_h <- .d4h_prepare_houses_sf(houses, x, houses_filter_extent)
      has_prox <- any(c("proximity_level", "risk_level") %in% names(sf_h))
      if (has_prox) {
        col_prox <- if ("proximity_level" %in% names(sf_h)) "proximity_level" else "risk_level"
        m <- m + mapview::mapview(sf_h, zcol = col_prox, cex = house_size * 2.5, layer.name = "Household Priority",
                                  col.regions = c("#d90429", "#f48c06", "#ffd166", "#2b9348"), map.types = clean_basemaps)
      } else {
        m <- m + mapview::mapview(sf_h, col.regions = house_color, cex = house_size * 2, layer.name = "Houses", map.types = clean_basemaps)
      }
    }

    if (!is.null(buffer_poly)) {
      sf_b <- if (inherits(buffer_poly, "SpatVector")) sf::st_as_sf(buffer_poly) else buffer_poly
      m <- m + mapview::mapview(sf_b, color = "black", alpha.regions = 0, lwd = 2.0, layer.name = "Buffer Boundary", map.types = clean_basemaps)
    }

    return(m)
  }

  # Submodo 2B: Estatico para una sola capa (ggplot2)
  p <- ggplot2::ggplot()

  if (inherits(x, "SpatRaster")) {
    if (!requireNamespace("tidyterra", quietly = TRUE)) {
      stop("Package 'tidyterra' is required for static raster plotting with ggplot2.", call. = FALSE)
    }

    # Underlay high-resolution orthomosaic beneath continuous raster if provided
    if (!is.null(ortho)) {
      r_ortho <- if (is.character(ortho)) terra::rast(ortho) else ortho
      if (terra::ncell(r_ortho) > max_pixels) {
        fact <- ceiling(sqrt(terra::ncell(r_ortho) / max_pixels))
        r_ortho <- terra::aggregate(r_ortho, fact = fact, fun = "mean", na.rm = TRUE)
      }
      if (terra::nlyr(r_ortho) >= 3) {
        p <- p + tidyterra::geom_spatraster_rgb(data = r_ortho, r = 1, g = 2, b = 3)
      } else {
        p <- p + tidyterra::geom_spatraster(data = r_ortho[[1]])
      }
    }

    # Case A: True/False Color RGB
    if (!is.null(rgb_bands) && length(rgb_bands) >= 3) {
      p <- p + tidyterra::geom_spatraster_rgb(data = x, r = rgb_bands[1], g = rgb_bands[2], b = rgb_bands[3])
    } else {
      # Case B: Continuous Single-Band
      r_work <- x[[1]]
      var_name <- names(r_work)[1]
      r_work[is.nan(r_work) | is.infinite(r_work) | r_work == 0] <- NA

      p <- p + tidyterra::geom_spatraster(data = r_work)

      static_breaks <- if (!is.null(shared_breaks)) shared_breaks else ggplot2::waiver()

      if (palette == "viridis") {
        p <- p + ggplot2::scale_fill_viridis_c(name = var_name, option = "viridis", na.value = "transparent", limits = limits, breaks = static_breaks, oob = scales::squish)
      } else if (palette == "magma") {
        p <- p + ggplot2::scale_fill_viridis_c(name = var_name, option = "magma", na.value = "transparent", limits = limits, breaks = static_breaks, oob = scales::squish)
      } else if (palette == "spectral") {
        p <- p + ggplot2::scale_fill_gradientn(
          name = var_name,
          colors = c("#9e0142", "#d53e4f", "#f46d43", "#fdae61", "#fee08b", "#ffffbf", "#e6f598", "#abdda4", "#66c2a5", "#3288bd", "#5e4fa2"),
          na.value = "transparent",
          limits = limits,
          breaks = static_breaks,
          oob = scales::squish
        )
      } else if (palette == "terrain") {
        p <- p + ggplot2::scale_fill_gradientn(name = var_name, colors = grDevices::terrain.colors(10), na.value = "transparent", limits = limits, breaks = static_breaks, oob = scales::squish)
      } else if (is.character(palette) && length(palette) > 1) {
        p <- p + ggplot2::scale_fill_gradientn(name = var_name, colors = palette, na.value = "transparent", limits = limits, breaks = static_breaks, oob = scales::squish)
      } else {
        p <- p + ggplot2::scale_fill_viridis_c(name = var_name, option = "viridis", na.value = "transparent", limits = limits, breaks = static_breaks, oob = scales::squish)
      }
    }

    # Overlay optional grid
    if (!is.null(grid)) {
      sf_grid <- if (inherits(grid, "SpatVector")) sf::st_as_sf(grid) else if (inherits(grid, "sf")) grid else sf::st_read(grid, quiet = TRUE)
      p <- p + ggplot2::geom_sf(data = sf_grid, fill = NA, color = "black", linewidth = 0.3)
    }

  } else if (inherits(x, "SpatVector") || inherits(x, "sf")) {
    sf_obj <- if (inherits(x, "SpatVector")) sf::st_as_sf(x) else x

    # Underlay high-resolution orthomosaic if provided
    has_ortho <- FALSE
    if (!is.null(ortho)) {
      r_ortho <- if (is.character(ortho)) terra::rast(ortho) else ortho
      if (terra::ncell(r_ortho) > max_pixels) {
        fact <- ceiling(sqrt(terra::ncell(r_ortho) / max_pixels))
        r_ortho <- terra::aggregate(r_ortho, fact = fact, fun = "mean", na.rm = TRUE)
      }
      if (requireNamespace("tidyterra", quietly = TRUE)) {
        if (terra::nlyr(r_ortho) >= 3) {
          p <- p + tidyterra::geom_spatraster_rgb(data = r_ortho, r = 1, g = 2, b = 3)
        } else {
          p <- p + tidyterra::geom_spatraster(data = r_ortho[[1]])
        }
        has_ortho <- TRUE
      }
    }

    # Underlay optional water bodies beneath house/grid features
    if (!is.null(water)) {
      sf_water <- if (inherits(water, "SpatVector")) sf::st_as_sf(water) else if (inherits(water, "sf")) water else sf::st_read(water, quiet = TRUE)
      p <- p + ggplot2::geom_sf(data = sf_water, fill = water_color, color = "#01579B", alpha = 0.65, linewidth = 0.3)
    }

    fill_col <- if (!is.null(zcol)) {
      zcol
    } else {
      mean_cols <- grep("(_mean|_media)$", names(sf_obj), value = TRUE)
      if (length(mean_cols) > 0) {
        mean_cols[1]
      } else if ("surveillance_priority" %in% names(sf_obj)) {
        "surveillance_priority"
      } else if ("proximity_level" %in% names(sf_obj)) {
        "proximity_level"
      } else if ("risk_level" %in% names(sf_obj)) {
        "risk_level"
      } else if ("proximity_score" %in% names(sf_obj)) {
        "proximity_score"
      } else {
        num_cols <- names(sf_obj)[sapply(sf_obj, is.numeric)]
        ign_cols <- c("id", "grid_id", "row", "col", "area_m2", "centroid_x", "centroid_y", "pixeles",
                      names(sf_obj)[grepl("_pixeles$", names(sf_obj))])
        cand <- setdiff(num_cols, ign_cols)
        if (length(cand) > 0) cand[1] else num_cols[1]
      }
    }

    poly_alpha <- if (has_ortho) 0.85 else 0.95

    if (!is.null(fill_col) && !is.na(fill_col) && fill_col %in% names(sf_obj)) {
      if (fill_col %in% c("proximity_level", "risk_level")) {
        p <- p +
          ggplot2::geom_sf(data = sf_obj, ggplot2::aes(fill = .data[[fill_col]]), color = "black", linewidth = 0.25, alpha = poly_alpha) +
          ggplot2::scale_fill_manual(
            name = if (!is.null(title)) title else "Surveillance Priority\n(Proximity to Water)",
            values = c(
              "Critical (<50m)"     = "#D50000",
              "Critico (<50m)"      = "#D50000",
              "High (50-100m)"      = "#FF6D00",
              "Alto (50-100m)"      = "#FF6D00",
              "Moderate (100-200m)" = "#FFD600",
              "Moderado (100-200m)" = "#FFD600",
              "Low (>200m)"         = "#00E676",
              "Bajo (>200m)"        = "#00E676"
            ),
            drop = FALSE
          )
      } else if (is.numeric(sf_obj[[fill_col]])) {
        legend_name <- if (!is.null(title)) title else if (grepl("ndvi", fill_col, ignore.case = TRUE)) "Mean NDVI" else fill_col
        p <- p +
          ggplot2::geom_sf(data = sf_obj, ggplot2::aes(fill = .data[[fill_col]]), color = "grey40", linewidth = 0.25, alpha = poly_alpha)

        static_breaks <- if (!is.null(shared_breaks)) shared_breaks else ggplot2::waiver()

        if (tolower(palette) %in% c("rdylgn", "spectral")) {
          p <- p + ggplot2::scale_fill_gradientn(
            name   = legend_name,
            colors = c("#d73027", "#f46d43", "#fdae61", "#fee08b", "#ffffbf", "#d9ef8b", "#a6d96a", "#66bd63", "#1a9850", "#006837"),
            limits = if (!is.null(limits)) limits else c(-0.5, 1.0),
            breaks = if (!is.null(shared_breaks)) shared_breaks else c(-0.5, 0.0, 0.5, 1.0),
            na.value = "transparent",
            oob = scales::squish
          )
        } else if (palette %in% c("magma", "inferno", "plasma", "viridis", "cividis", "rocket", "mako", "turbo")) {
          p <- p + ggplot2::scale_fill_viridis_c(name = legend_name, option = palette, na.value = "transparent", limits = limits, breaks = static_breaks, oob = scales::squish)
        } else if (length(palette) > 1) {
          p <- p + ggplot2::scale_fill_gradientn(name = legend_name, colors = palette, limits = limits, breaks = static_breaks, na.value = "transparent", oob = scales::squish)
        } else {
          p <- p + ggplot2::scale_fill_viridis_c(name = legend_name, option = "viridis", na.value = "transparent", limits = limits, breaks = static_breaks, oob = scales::squish)
        }
      } else {
        p <- p +
          ggplot2::geom_sf(data = sf_obj, ggplot2::aes(fill = .data[[fill_col]]), color = "grey35", linewidth = 0.25, alpha = poly_alpha) +
          ggplot2::scale_fill_viridis_d(name = if (!is.null(title)) title else fill_col, option = palette)
      }
    } else {
      p <- p + ggplot2::geom_sf(data = sf_obj, fill = "lightblue", color = "grey30", linewidth = 0.25, alpha = poly_alpha)
    }

  } else if (is.data.frame(x)) {
    if (!"indicator" %in% names(x) || !"mean" %in% names(x)) {
      stop("Data frame summary must contain columns 'indicator' and 'mean'.", call. = FALSE)
    }
    has_quantiles <- all(c("q25", "q75") %in% names(x))

    p <- ggplot2::ggplot(x, ggplot2::aes(x = .data[["indicator"]], y = .data[["mean"]], fill = .data[["indicator"]])) +
      ggplot2::geom_col(width = 0.6, alpha = 0.85)

    if (has_quantiles) {
      p <- p + ggplot2::geom_errorbar(ggplot2::aes(ymin = .data[["q25"]], ymax = .data[["q75"]]), width = 0.2, color = "black")
    }

    p <- p +
      ggplot2::scale_fill_viridis_d(option = "viridis") +
      ggplot2::theme_minimal() +
      ggplot2::theme(
        legend.position = "none",
        axis.title.x = ggplot2::element_blank(),
        panel.grid.minor = ggplot2::element_blank()
      ) +
      ggplot2::labs(
        title = if (!is.null(title)) title else "Global Mosaic Indicator Summary",
        subtitle = if (has_quantiles) "Mean with Interquartile Range (Q25 - Q75)" else "Mean value",
        y = "Mean Value"
      )

    return(p)

  } else {
    stop("'x' must be a SpatRaster, SpatVector, sf object, summary data.frame, or valid file path.", call. = FALSE)
  }

  # Overlay optional water bodies if x was a raster
  if (!is.null(water) && !inherits(x, c("SpatVector", "sf"))) {
    sf_water <- if (inherits(water, "SpatVector")) sf::st_as_sf(water) else if (inherits(water, "sf")) water else sf::st_read(water, quiet = TRUE)
    p <- p + ggplot2::geom_sf(data = sf_water, fill = water_color, color = "#01579B", alpha = 0.65, linewidth = 0.3)
  }

  # Overlay buffer boundary if present
  if (!is.null(buffer_poly)) {
    sf_b <- if (inherits(buffer_poly, "SpatVector")) sf::st_as_sf(buffer_poly) else buffer_poly
    p <- p + ggplot2::geom_sf(data = sf_b, fill = NA, color = "black", linetype = "dashed", linewidth = 0.65)
  }

  # Overlay optional houses
  if (!is.null(houses)) {
    sf_houses <- .d4h_prepare_houses_sf(houses, x, houses_filter_extent)
    has_prox <- any(c("proximity_level", "risk_level") %in% names(sf_houses))
    if (has_prox) {
      col_prox <- if ("proximity_level" %in% names(sf_houses)) "proximity_level" else "risk_level"
      p <- p +
        ggplot2::geom_sf(data = sf_houses, ggplot2::aes(color = .data[[col_prox]]), size = house_size, alpha = 0.95) +
        ggplot2::scale_color_manual(
          name = "Epidemiological Priority",
          values = c(
            "Critical (<50m)"     = "#d90429",
            "Critico (<50m)"      = "#d90429",
            "High (50-100m)"      = "#f48c06",
            "Alto (50-100m)"      = "#f48c06",
            "Moderate (100-200m)" = "#ffd166",
            "Moderado (100-200m)" = "#ffd166",
            "Low (>200m)"         = "#2b9348",
            "Bajo (>200m)"        = "#2b9348",
            "Distal (>200m)"      = "#2b9348",
            "Immediate Proximity (<50m)" = "#d90429",
            "High Proximity (50-100m)" = "#f48c06",
            "Moderate Proximity (100-200m)" = "#ffd166"
          ),
          drop = FALSE
        )
    } else {
      p <- p +
        ggplot2::geom_sf(data = sf_houses, color = house_color, size = house_size, shape = 21, fill = house_color, alpha = 0.9)
    }
  }

  p <- p +
    ggplot2::coord_sf(expand = isTRUE(bbox)) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      panel.grid = if (isTRUE(bbox)) ggplot2::element_line(color = "grey90", linewidth = 0.2) else ggplot2::element_blank(),
      axis.title = ggplot2::element_blank(),
      panel.background = ggplot2::element_rect(fill = "transparent", color = NA),
      plot.background = ggplot2::element_rect(fill = "transparent", color = NA)
    )

  # Adicionar escala metrica y norte cartografico en modo estatico
  if (inherits(x, c("SpatRaster", "SpatVector", "sf"))) {
    if (isTRUE(scale_bar) && requireNamespace("ggspatial", quietly = TRUE)) {
      p <- p + ggspatial::annotation_scale(
        location   = scale_pos,
        width_hint = 0.22,
        style      = "bar",
        text_cex   = 0.72,
        pad_x      = ggplot2::unit(0.5, "cm"),
        pad_y      = ggplot2::unit(0.5, "cm")
      )
    }
    if (isTRUE(north_arrow) && requireNamespace("ggspatial", quietly = TRUE)) {
      p <- p + ggspatial::annotation_north_arrow(
        location    = north_pos,
        which_north = "true",
        pad_x       = ggplot2::unit(0.5, "cm"),
        pad_y       = ggplot2::unit(0.5, "cm"),
        style       = ggspatial::north_arrow_fancy_orienteering(text_size = 7)
      )
    }
  }

  if (!is.null(title)) p <- p + ggplot2::labs(title = title)

  p
}

# Helper interno para procesar coordenadas de casas
.d4h_prepare_houses_sf <- function(houses, ref_layer, filter_extent = FALSE) {
  sf_houses <- if (is.character(houses) && length(houses) == 1L) {
    if (grepl("\\.(xlsx|xls)$", houses, ignore.case = TRUE)) {
      if (!requireNamespace("readxl", quietly = TRUE)) {
        stop("Package 'readxl' is required to read Excel house coordinate files.", call. = FALSE)
      }
      df_h <- as.data.frame(readxl::read_excel(houses))
      lon_col <- grep("^(lon|lng|long|longitude|x)$", names(df_h), ignore.case = TRUE, value = TRUE)[1]
      lat_col <- grep("^(lat|latitude|y)$", names(df_h), ignore.case = TRUE, value = TRUE)[1]
      if (is.na(lon_col) || is.na(lat_col)) {
        stop("Excel file does not contain recognizable coordinate columns (lon/lat or x/y).", call. = FALSE)
      }
      is_ll <- all(abs(df_h[[lon_col]]) <= 180, na.rm = TRUE) && all(abs(df_h[[lat_col]]) <= 90, na.rm = TRUE)
      init_crs <- if (is_ll) 4326 else terra::crs(ref_layer)
      sf::st_as_sf(df_h, coords = c(lon_col, lat_col), crs = init_crs)
    } else if (grepl("\\.csv$", houses, ignore.case = TRUE)) {
      df_h <- utils::read.csv(houses)
      lon_col <- grep("^(lon|lng|long|longitude|x)$", names(df_h), ignore.case = TRUE, value = TRUE)[1]
      lat_col <- grep("^(lat|latitude|y)$", names(df_h), ignore.case = TRUE, value = TRUE)[1]
      if (is.na(lon_col) || is.na(lat_col)) {
        stop("CSV file does not contain recognizable coordinate columns (lon/lat or x/y).", call. = FALSE)
      }
      is_ll <- all(abs(df_h[[lon_col]]) <= 180, na.rm = TRUE) && all(abs(df_h[[lat_col]]) <= 90, na.rm = TRUE)
      init_crs <- if (is_ll) 4326 else terra::crs(ref_layer)
      sf::st_as_sf(df_h, coords = c(lon_col, lat_col), crs = init_crs)
    } else {
      terra::vect(houses)
    }
  } else if (is.data.frame(houses) && !inherits(houses, "sf")) {
    lon_col <- grep("^(lon|lng|long|longitude|x)$", names(houses), ignore.case = TRUE, value = TRUE)[1]
    lat_col <- grep("^(lat|latitude|y)$", names(houses), ignore.case = TRUE, value = TRUE)[1]
    if (is.na(lon_col) || is.na(lat_col)) {
      stop("data.frame does not contain recognizable coordinate columns (lon/lat or x/y).", call. = FALSE)
    }
    is_ll <- all(abs(houses[[lon_col]]) <= 180, na.rm = TRUE) && all(abs(houses[[lat_col]]) <= 90, na.rm = TRUE)
    init_crs <- if (is_ll) 4326 else terra::crs(ref_layer)
    sf::st_as_sf(houses, coords = c(lon_col, lat_col), crs = init_crs)
  } else if (inherits(houses, "SpatVector")) {
    sf::st_as_sf(houses)
  } else if (inherits(houses, "sf")) {
    houses
  } else {
    stop("'houses' must be an sf, SpatVector, data.frame, or path to a CSV/Excel file.", call. = FALSE)
  }

  if (inherits(ref_layer, "SpatRaster") || inherits(ref_layer, "SpatVector")) {
    target_crs <- sf::st_crs(terra::crs(ref_layer))
    if (!is.na(target_crs) && sf::st_crs(sf_houses) != target_crs) {
      sf_houses <- sf::st_transform(sf_houses, target_crs)
    }
    if (isTRUE(filter_extent)) {
      ext_poly <- sf::st_as_sfc(sf::st_bbox(terra::ext(ref_layer), crs = target_crs))
      sf_houses <- sf::st_filter(sf_houses, ext_poly)
    }
  } else if (inherits(ref_layer, "sf")) {
    target_crs <- sf::st_crs(ref_layer)
    if (!is.na(target_crs) && sf::st_crs(sf_houses) != target_crs) {
      sf_houses <- sf::st_transform(sf_houses, target_crs)
    }
    if (isTRUE(filter_extent)) {
      ext_poly <- sf::st_as_sfc(sf::st_bbox(ref_layer))
      sf_houses <- sf::st_filter(sf_houses, ext_poly)
    }
  }

  sf_houses
}

from __future__ import annotations

import math
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any

import geopandas as gpd
import numpy as np
import rasterio
from pyproj import Geod, Transformer
from rasterio.errors import RasterioIOError
from rasterio.mask import mask
from rasterio.warp import Resampling, reproject
from shapely.geometry import Polygon, box, mapping

EARTH_RADIUS_M = 6371008.8
GEOD = Geod(ellps="WGS84")

MIN_RELIABLE_AREA_SQ_M = 900.0  # 30m x 30m Hansen pixel footprint (0.09 ha)
MIN_COVERAGE_PCT = 90.0

ESA_2020_BASE = (
    "https://esa-worldcover.s3.eu-central-1.amazonaws.com/v100/2020/map"
)
ESA_2021_BASE = (
    "https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map"
)
HANSEN_GFC_BASE = (
    "https://storage.googleapis.com/earthenginepartners-hansen/GFC-2024-v1.12"
)

ESA_CLASS_LABELS: dict[int, str] = {
    10: "Tree cover",
    20: "Shrubland",
    30: "Grassland",
    40: "Cropland",
    50: "Built-up",
    60: "Bare / sparse vegetation",
    70: "Snow and ice",
    80: "Permanent water bodies",
    90: "Herbaceous wetland",
    95: "Mangroves",
    100: "Moss and lichen",
}


@dataclass(frozen=True)
class PolygonValidationResult:
    valid: bool
    polygon: Polygon | None
    area_sq_m: float
    perimeter_m: float
    reason: str | None = None


def validate_and_build_polygon(coords: list[tuple[float, float]]) -> PolygonValidationResult:
    """Validate (lat, lon) coordinates with Shapely & GeoPandas and compute WGS84 geodesic area."""
    if len(coords) < 3:
        return PolygonValidationResult(
            valid=False,
            polygon=None,
            area_sq_m=0.0,
            perimeter_m=0.0,
            reason="At least 3 GPS boundary vertices are required for geospatial analysis.",
        )

    lon_lat: list[tuple[float, float]] = []
    for lat, lon in coords:
        if not (-90.0 <= lat <= 90.0) or not (-180.0 <= lon <= 180.0):
            return PolygonValidationResult(
                valid=False,
                polygon=None,
                area_sq_m=0.0,
                perimeter_m=0.0,
                reason=f"Invalid WGS84 coordinate ({lat}, {lon}).",
            )
        lon_lat.append((float(lon), float(lat)))

    if lon_lat[0] != lon_lat[-1]:
        lon_lat.append(lon_lat[0])

    geom = Polygon(lon_lat)
    if not geom.is_valid or geom.is_empty:
        return PolygonValidationResult(
            valid=False,
            polygon=None,
            area_sq_m=0.0,
            perimeter_m=0.0,
            reason="Farm boundary polygon is self-intersecting or geometrically invalid.",
        )

    gdf = gpd.GeoDataFrame(geometry=[geom], crs="EPSG:4326")
    signed_area, perimeter_m = GEOD.geometry_area_perimeter(gdf.geometry.iloc[0])
    area_sq_m = abs(float(signed_area))
    if area_sq_m <= 0.0:
        return PolygonValidationResult(
            valid=False,
            polygon=None,
            area_sq_m=0.0,
            perimeter_m=0.0,
            reason="Farm boundary polygon encloses zero area.",
        )

    return PolygonValidationResult(
        valid=True,
        polygon=geom,
        area_sq_m=area_sq_m,
        perimeter_m=abs(float(perimeter_m)),
    )


def esa_worldcover_tile_ids(bounds: tuple[float, float, float, float]) -> list[str]:
    """Return 3x3 deg ESA WorldCover tile IDs (lower-left origin) intersecting (min_lon, min_lat, max_lon, max_lat)."""
    min_lon, min_lat, max_lon, max_lat = bounds
    max_lon_adj = max_lon - 1e-9 if max_lon > min_lon else max_lon
    max_lat_adj = max_lat - 1e-9 if max_lat > min_lat else max_lat

    start_lat = math.floor(min_lat / 3.0) * 3
    end_lat = math.floor(max_lat_adj / 3.0) * 3
    start_lon = math.floor(min_lon / 3.0) * 3
    end_lon = math.floor(max_lon_adj / 3.0) * 3

    tiles: list[str] = []
    for lat_bl in range(start_lat, end_lat + 1, 3):
        lat_hemi = "N" if lat_bl >= 0 else "S"
        for lon_bl in range(start_lon, end_lon + 1, 3):
            lon_hemi = "E" if lon_bl >= 0 else "W"
            tiles.append(f"{lat_hemi}{abs(lat_bl):02d}{lon_hemi}{abs(lon_bl):03d}")
    return tiles


def hansen_gfc_tile_ids(bounds: tuple[float, float, float, float]) -> list[str]:
    """Return 10x10 deg Hansen GFC tile IDs (top-left origin) intersecting (min_lon, min_lat, max_lon, max_lat)."""
    min_lon, min_lat, max_lon, max_lat = bounds
    max_lon_adj = max_lon - 1e-9 if max_lon > min_lon else max_lon
    max_lat_adj = max_lat - 1e-9 if max_lat > min_lat else max_lat

    start_lat = math.ceil((min_lat + 1e-9) / 10.0) * 10
    end_lat = math.ceil(max_lat_adj / 10.0) * 10
    if start_lat > end_lat:
        start_lat, end_lat = end_lat, start_lat

    start_lon = math.floor(min_lon / 10.0) * 10
    end_lon = math.floor(max_lon_adj / 10.0) * 10

    tiles: list[str] = []
    for lat_tl in range(start_lat, end_lat + 1, 10):
        lat_hemi = "N" if lat_tl >= 0 else "S"
        for lon_tl in range(start_lon, end_lon + 1, 10):
            lon_hemi = "E" if lon_tl >= 0 else "W"
            tiles.append(f"{abs(lat_tl):02d}{lat_hemi}_{abs(lon_tl):03d}{lon_hemi}")
    return tiles


def transform_polygon_to_crs(polygon_wgs84: Polygon, target_crs: Any) -> Polygon:
    """Explicitly transform a WGS84 (EPSG:4326) Shapely polygon into `target_crs`."""
    if target_crs is None:
        raise RasterioIOError("Raster dataset does not declare a valid CRS.")
    epsg = target_crs.to_epsg() if hasattr(target_crs, "to_epsg") else None
    if epsg == 4326:
        return polygon_wgs84
    return gpd.GeoSeries([polygon_wgs84], crs="EPSG:4326").to_crs(target_crs).iloc[0]


def _pixel_area_grid_sq_m(
    transform: rasterio.Affine,
    height: int,
    width: int,
    raster_crs: Any = None,
) -> np.ndarray:
    """Compute pixel area (m^2) accounting for geographic vs projected CRS."""
    if raster_crs is not None and getattr(raster_crs, "is_projected", False):
        cell_area = abs(float(transform.a) * float(transform.e))
        return np.full((height, width), cell_area, dtype=np.float64)

    dlon_rad = math.radians(abs(transform.a))
    dlat_deg = abs(transform.e)
    rows = np.arange(height, dtype=np.float64)
    lat_top = transform.f + rows * transform.e
    lat_bot = lat_top - dlat_deg
    sin_diff = np.abs(np.sin(np.radians(lat_top)) - np.sin(np.radians(lat_bot)))
    row_areas = (EARTH_RADIUS_M ** 2) * dlon_rad * sin_diff
    return np.repeat(row_areas[:, np.newaxis], width, axis=1)


def _cell_bounds(
    transform: rasterio.Affine,
    row: int,
    col: int,
    raster_crs: Any = None,
) -> list[list[float]]:
    """Return [lat, lon] SW and NE corners in EPSG:4326 for a raster pixel."""
    min_x = transform.c + col * transform.a
    max_x = min_x + transform.a
    max_y = transform.f + row * transform.e
    min_y = max_y + transform.e

    if raster_crs is not None and (
        not hasattr(raster_crs, "to_epsg") or raster_crs.to_epsg() != 4326
    ):
        transformer = Transformer.from_crs(raster_crs, "EPSG:4326", always_xy=True)
        min_lon, min_lat = transformer.transform(min_x, min_y)
        max_lon, max_lat = transformer.transform(max_x, max_y)
    else:
        min_lon, min_lat, max_lon, max_lat = min_x, min_y, max_x, max_y

    return [
        [round(min_lat, 7), round(min_lon, 7)],
        [round(max_lat, 7), round(max_lon, 7)],
    ]


def _read_masked_cog(
    url: str,
    polygon_wgs84: Polygon,
    nodata_fill: int = 255,
) -> tuple[np.ndarray, rasterio.Affine, Any]:
    """Open a remote GeoTIFF/COG via /vsicurl/, validate & transform CRS, and clip to `polygon_wgs84`."""
    vsicurl_path = f"/vsicurl/{url}"
    with rasterio.Env(
        GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR",
        CPL_VSIL_CURL_ALLOWED_EXTENSIONS=".tif",
        GDAL_HTTP_TIMEOUT="20",
        GDAL_HTTP_CONNECTTIMEOUT="10",
    ):
        with rasterio.open(vsicurl_path) as src:
            if src.crs is None:
                raise RasterioIOError(f"Missing CRS metadata in raster: {url}")
            projected_poly = transform_polygon_to_crs(polygon_wgs84, src.crs)
            tile_box = box(*src.bounds)
            clipped = projected_poly.intersection(tile_box)
            if clipped.is_empty:
                return np.empty((0, 0), dtype=np.uint8), src.transform, src.crs
            arr, out_transform = mask(
                src,
                [mapping(clipped)],
                crop=True,
                all_touched=False,
                filled=True,
                nodata=nodata_fill,
            )
            band = arr[0]
            if np.all(band == nodata_fill):
                arr, out_transform = mask(
                    src,
                    [mapping(clipped)],
                    crop=True,
                    all_touched=True,
                    filled=True,
                    nodata=nodata_fill,
                )
                band = arr[0]
            return band, out_transform, src.crs


def _extract_esa_worldcover(
    polygon: Polygon,
    year: int,
    version: str,
    tile_ids: list[str],
    collect_tree_cells: bool = False,
    max_cells: int = 120,
) -> dict[str, Any]:
    base_url = ESA_2020_BASE if year == 2020 else ESA_2021_BASE
    class_area_sq_m: dict[int, float] = {}
    valid_area_sq_m = 0.0
    nodata_area_sq_m = 0.0
    tree_cells: list[dict[str, Any]] = []
    errors: list[str] = []
    tiles_data: list[dict[str, Any]] = []
    crs_labels: set[str] = set()

    for tile in tile_ids:
        url = f"{base_url}/ESA_WorldCover_10m_{year}_{version}_{tile}_Map.tif"
        try:
            band, transform, crs = _read_masked_cog(url, polygon, nodata_fill=255)
        except RasterioIOError as exc:
            errors.append(f"ESA {year} tile {tile}: {exc}")
            continue
        if band.size == 0:
            continue

        crs_labels.add(str(crs))
        areas = _pixel_area_grid_sq_m(transform, band.shape[0], band.shape[1], crs)
        inside = band != 255
        nodata_mask = inside & (band == 0)
        valid_mask = inside & (band != 0)

        nodata_area_sq_m += float(areas[nodata_mask].sum())
        valid_area_sq_m += float(areas[valid_mask].sum())

        tiles_data.append(
            {
                "band": band,
                "transform": transform,
                "crs": crs,
            }
        )

        for cls_val in np.unique(band[valid_mask]):
            cls_int = int(cls_val)
            cls_area = float(areas[valid_mask & (band == cls_int)].sum())
            class_area_sq_m[cls_int] = class_area_sq_m.get(cls_int, 0.0) + cls_area

        if collect_tree_cells and len(tree_cells) < max_cells:
            tree_rows, tree_cols = np.where(valid_mask & ((band == 10) | (band == 95)))
            step = max(1, len(tree_rows) // max(1, max_cells - len(tree_cells)))
            for r, c in zip(tree_rows[::step], tree_cols[::step]):
                if len(tree_cells) >= max_cells:
                    break
                tree_cells.append(
                    {
                        "bounds": _cell_bounds(transform, int(r), int(c), crs),
                        "kind": "historical_tree_cover",
                        "year": year,
                        "dataset": f"ESA WorldCover {year} ({version})",
                    }
                )

    total_observed = valid_area_sq_m + nodata_area_sq_m
    coverage_pct = (valid_area_sq_m / total_observed * 100.0) if total_observed > 0 else 0.0

    breakdown = []
    for cls_int, cls_area in sorted(class_area_sq_m.items(), key=lambda kv: kv[1], reverse=True):
        pct = (cls_area / valid_area_sq_m * 100.0) if valid_area_sq_m > 0 else 0.0
        breakdown.append(
            {
                "code": cls_int,
                "label": ESA_CLASS_LABELS.get(cls_int, f"Class {cls_int}"),
                "areaSqM": round(cls_area, 2),
                "areaHa": round(cls_area / 10000.0, 4),
                "percentage": round(pct, 2),
            }
        )

    tree_area = class_area_sq_m.get(10, 0.0) + class_area_sq_m.get(95, 0.0)
    cropland_area = class_area_sq_m.get(40, 0.0)

    return {
        "valid_area_sq_m": valid_area_sq_m,
        "coverage_pct": coverage_pct,
        "tree_area_sq_m": tree_area,
        "cropland_area_sq_m": cropland_area,
        "breakdown": breakdown,
        "tree_cells": tree_cells,
        "errors": errors,
        "tiles_data": tiles_data,
        "crs": sorted(crs_labels),
    }


def _reproject_esa_to_hansen_grid(
    esa_tiles_data: list[dict[str, Any]],
    hansen_shape: tuple[int, int],
    hansen_transform: rasterio.Affine,
    hansen_crs: Any,
) -> np.ndarray | None:
    """Reproject & align ESA WorldCover 2020 (10m) onto a Hansen 30m pixel window using mode resampling."""
    if not esa_tiles_data:
        return None
    aligned = np.full(hansen_shape, 255, dtype=np.uint8)
    for tile_info in esa_tiles_data:
        dst = np.full(hansen_shape, 255, dtype=np.uint8)
        reproject(
            source=tile_info["band"],
            destination=dst,
            src_transform=tile_info["transform"],
            src_crs=tile_info["crs"],
            dst_transform=hansen_transform,
            dst_crs=hansen_crs,
            src_nodata=255,
            dst_nodata=255,
            resampling=Resampling.mode,
        )
        valid_dst = (dst != 255) & (aligned == 255)
        aligned[valid_dst] = dst[valid_dst]
    return aligned


def _extract_hansen_gfc(
    polygon: Polygon,
    tile_ids: list[str],
    esa_2020_tiles_data: list[dict[str, Any]] | None = None,
    max_cells: int = 150,
) -> dict[str, Any]:
    valid_area_sq_m = 0.0
    nodata_area_sq_m = 0.0
    pre_2020_forest_area_sq_m = 0.0
    confirmed_post_2020_loss_sq_m = 0.0
    uncertain_post_2020_loss_sq_m = 0.0
    loss_by_year_sq_m: dict[str, float] = {"2021": 0.0, "2022": 0.0, "2023": 0.0, "2024": 0.0}
    loss_crosstab_sq_m: dict[str, float] = {
        "treeCover": 0.0,
        "mangroves": 0.0,
        "cropland": 0.0,
        "otherLandCover": 0.0,
        "unclassified": 0.0,
    }
    loss_cells: list[dict[str, Any]] = []
    errors: list[str] = []
    crs_labels: set[str] = set()

    for tile in tile_ids:
        tc_url = f"{HANSEN_GFC_BASE}/Hansen_GFC-2024-v1.12_treecover2000_{tile}.tif"
        ly_url = f"{HANSEN_GFC_BASE}/Hansen_GFC-2024-v1.12_lossyear_{tile}.tif"
        dm_url = f"{HANSEN_GFC_BASE}/Hansen_GFC-2024-v1.12_datamask_{tile}.tif"
        try:
            tc_band, transform, tc_crs = _read_masked_cog(tc_url, polygon, nodata_fill=255)
            ly_band, _, _ = _read_masked_cog(ly_url, polygon, nodata_fill=255)
            dm_band, _, _ = _read_masked_cog(dm_url, polygon, nodata_fill=255)
        except RasterioIOError as exc:
            errors.append(f"Hansen GFC v1.12 tile {tile}: {exc}")
            continue

        if tc_band.size == 0 or ly_band.size == 0 or dm_band.size == 0:
            continue
        if tc_band.shape != ly_band.shape or tc_band.shape != dm_band.shape:
            errors.append(f"Hansen GFC v1.12 tile {tile}: raster shape mismatch")
            continue

        crs_labels.add(str(tc_crs))
        areas = _pixel_area_grid_sq_m(transform, tc_band.shape[0], tc_band.shape[1], tc_crs)
        inside = (tc_band != 255) & (ly_band != 255) & (dm_band != 255)
        nodata_mask = inside & (dm_band == 0)
        valid_mask = inside & (dm_band != 0)

        nodata_area_sq_m += float(areas[nodata_mask].sum())
        valid_area_sq_m += float(areas[valid_mask].sum())

        canopy_2000_ge10 = valid_mask & (tc_band >= 10)
        standing_at_2020 = canopy_2000_ge10 & ((ly_band == 0) | (ly_band >= 21))
        pre_2020_forest_area_sq_m += float(areas[standing_at_2020].sum())

        post_2020_mask = valid_mask & (ly_band >= 21) & (ly_band <= 24)
        confirmed_loss = post_2020_mask & (tc_band >= 10)
        uncertain_loss = post_2020_mask & (tc_band < 10)

        confirmed_post_2020_loss_sq_m += float(areas[confirmed_loss].sum())
        uncertain_post_2020_loss_sq_m += float(areas[uncertain_loss].sum())

        for yr_code, yr_label in ((21, "2021"), (22, "2022"), (23, "2023"), (24, "2024")):
            yr_mask = confirmed_loss & (ly_band == yr_code)
            if np.any(yr_mask):
                loss_by_year_sq_m[yr_label] += float(areas[yr_mask].sum())

        # Cross-tabulate Hansen post-2020 loss pixels against ESA WorldCover 2020 baseline classes
        esa_aligned = None
        if np.any(confirmed_loss) and esa_2020_tiles_data:
            esa_aligned = _reproject_esa_to_hansen_grid(
                esa_2020_tiles_data, tc_band.shape, transform, tc_crs
            )

        if np.any(confirmed_loss):
            if esa_aligned is not None:
                tc_hit = confirmed_loss & (esa_aligned == 10)
                mg_hit = confirmed_loss & (esa_aligned == 95)
                cr_hit = confirmed_loss & (esa_aligned == 40)
                un_hit = confirmed_loss & ((esa_aligned == 255) | (esa_aligned == 0))
                ot_hit = confirmed_loss & (~(tc_hit | mg_hit | cr_hit | un_hit))

                loss_crosstab_sq_m["treeCover"] += float(areas[tc_hit].sum())
                loss_crosstab_sq_m["mangroves"] += float(areas[mg_hit].sum())
                loss_crosstab_sq_m["cropland"] += float(areas[cr_hit].sum())
                loss_crosstab_sq_m["otherLandCover"] += float(areas[ot_hit].sum())
                loss_crosstab_sq_m["unclassified"] += float(areas[un_hit].sum())
            else:
                loss_crosstab_sq_m["unclassified"] += float(areas[confirmed_loss].sum())

        if len(loss_cells) < max_cells:
            c_rows, c_cols = np.where(confirmed_loss)
            for r, c in zip(c_rows, c_cols):
                if len(loss_cells) >= max_cells:
                    break
                yr_val = 2000 + int(ly_band[r, c])
                esa_code = int(esa_aligned[r, c]) if esa_aligned is not None else None
                esa_label = (
                    ESA_CLASS_LABELS.get(esa_code, "Unclassified")
                    if esa_code is not None and esa_code not in (0, 255)
                    else None
                )
                loss_cells.append(
                    {
                        "bounds": _cell_bounds(transform, int(r), int(c), tc_crs),
                        "kind": "post_2020_loss",
                        "year": yr_val,
                        "dataset": (
                            f"UMD Hansen GFC v1.12 (lossyear {yr_val}; ESA 2020: {esa_label})"
                            if esa_label
                            else f"UMD Hansen GFC v1.12 (lossyear {yr_val})"
                        ),
                    }
                )
            u_rows, u_cols = np.where(uncertain_loss)
            for r, c in zip(u_rows, u_cols):
                if len(loss_cells) >= max_cells:
                    break
                yr_val = 2000 + int(ly_band[r, c])
                loss_cells.append(
                    {
                        "bounds": _cell_bounds(transform, int(r), int(c), tc_crs),
                        "kind": "uncertain_loss",
                        "year": yr_val,
                        "dataset": "UMD Hansen GFC v1.12 (canopy <10%)",
                    }
                )

    total_observed = valid_area_sq_m + nodata_area_sq_m
    coverage_pct = (valid_area_sq_m / total_observed * 100.0) if total_observed > 0 else 0.0

    return {
        "valid_area_sq_m": valid_area_sq_m,
        "coverage_pct": coverage_pct,
        "pre_2020_forest_area_sq_m": pre_2020_forest_area_sq_m,
        "confirmed_post_2020_loss_sq_m": confirmed_post_2020_loss_sq_m,
        "uncertain_post_2020_loss_sq_m": uncertain_post_2020_loss_sq_m,
        "loss_by_year_sq_m": loss_by_year_sq_m,
        "loss_crosstab_sq_m": loss_crosstab_sq_m,
        "loss_cells": loss_cells,
        "errors": errors,
        "crs": sorted(crs_labels),
    }


def _dataset_metadata() -> list[dict[str, str]]:
    return [
        {
            "name": "UMD Hansen Global Forest Change v1.12",
            "referenceYear": "2000 baseline; annual loss 2001–2024 (post-cutoff: 2021–2024)",
            "resolution": "~30 m (0.00025 deg WGS84)",
            "license": "CC-BY 4.0 (Hansen et al., Science 2013 / GLAD UMD)",
            "sourceUrl": "https://glad.umd.edu/dataset/global-forest-change",
            "limitations": (
                "Detects stand-replacement loss of vegetation >5 m regardless of cause "
                "(does not distinguish natural forest conversion from plantation harvesting "
                "or shade-tree renovation); coverage ends at 2024."
            ),
        },
        {
            "name": "ESA WorldCover 2020 (v100) & 2021 (v200)",
            "referenceYear": "2020 (EUDR Dec 31, 2020 cutoff baseline) & 2021",
            "resolution": "10 m (Sentinel-1 & Sentinel-2)",
            "license": "CC-BY 4.0 (ESA WorldCover consortium / Copernicus)",
            "sourceUrl": "https://esa-worldcover.org/",
            "limitations": (
                "Tree cover (Class 10) includes all woody vegetation >=10% cover, including "
                "agroforestry and tree crops; v100 (2020) and v200 (2021) use different "
                "classification algorithms so direct 2020-vs-2021 pixel differencing is indicative only."
            ),
        },
    ]


def analyze_farm_polygon(farm_id: str, coords: list[tuple[float, float]]) -> dict[str, Any]:
    """Run real satellite historical forest cover & post-2020 deforestation assessment."""
    now_iso = datetime.now(timezone.utc).isoformat()
    validation = validate_and_build_polygon(coords)

    if not validation.valid or validation.polygon is None:
        return {
            "farmId": farm_id,
            "analyzedAt": now_iso,
            "totalFarmAreaSqM": round(validation.area_sq_m, 2),
            "totalFarmAreaHa": round(validation.area_sq_m / 10000.0, 4),
            "historicalForestAreaSqM": None,
            "historicalForestAreaHa": None,
            "historicalForestPct": None,
            "croplandAreaSqM": None,
            "croplandPct": None,
            "post2020LossDetected": None,
            "affectedAreaSqM": None,
            "affectedAreaHa": None,
            "affectedPercentage": None,
            "lossByYearHa": {},
            "lossCrossTab": {},
            "eudrOutcome": "yellow",
            "statusHeadline": "Insufficient data or uncertain classification. Manual verification required.",
            "statusReason": validation.reason or "Invalid farm boundary polygon.",
            "confidence": "Unavailable",
            "limitations": [
                "Valid WGS84 polygon geometry with >=3 vertices is required before raster extraction.",
            ],
            "eudrDisclaimer": (
                "Preliminary assessment could not be completed. Missing or invalid geometry "
                "cannot be treated as zero deforestation."
            ),
            "esa2020Breakdown": [],
            "esa2021Breakdown": [],
            "observationCells": [],
            "datasets": _dataset_metadata(),
            "coveragePct": 0.0,
            "coverageBreakdown": {"esa2020Pct": 0.0, "esa2021Pct": 0.0, "hansenPct": 0.0},
            "crsVerified": [],
        }

    polygon = validation.polygon
    area_sq_m = validation.area_sq_m
    area_ha = area_sq_m / 10000.0

    if area_sq_m < MIN_RELIABLE_AREA_SQ_M:
        return {
            "farmId": farm_id,
            "analyzedAt": now_iso,
            "totalFarmAreaSqM": round(area_sq_m, 2),
            "totalFarmAreaHa": round(area_ha, 4),
            "historicalForestAreaSqM": None,
            "historicalForestAreaHa": None,
            "historicalForestPct": None,
            "croplandAreaSqM": None,
            "croplandPct": None,
            "post2020LossDetected": None,
            "affectedAreaSqM": None,
            "affectedAreaHa": None,
            "affectedPercentage": None,
            "lossByYearHa": {},
            "lossCrossTab": {},
            "eudrOutcome": "yellow",
            "statusHeadline": "Insufficient data or uncertain classification. Manual verification required.",
            "statusReason": (
                f"Insufficient spatial resolution: mapped farm area ({area_sq_m:.0f} m²) "
                "is smaller than a single 30 m × 30 m (900 m²) Hansen GFC pixel."
            ),
            "confidence": "Low (Below 30 m sensor resolution)",
            "limitations": [
                "Parcel area < 0.09 ha cannot be reliably resolved by 30 m Landsat-derived forest loss rasters.",
                "Manual field verification or high-resolution (<2 m) historical imagery is required.",
            ],
            "eudrDisclaimer": (
                "Preliminary assessment inconclusive due to spatial resolution limits. "
                "Never classified as zero deforestation."
            ),
            "esa2020Breakdown": [],
            "esa2021Breakdown": [],
            "observationCells": [],
            "datasets": _dataset_metadata(),
            "coveragePct": 0.0,
            "coverageBreakdown": {"esa2020Pct": 0.0, "esa2021Pct": 0.0, "hansenPct": 0.0},
            "crsVerified": [],
        }

    esa_tiles = esa_worldcover_tile_ids(polygon.bounds)
    hansen_tiles = hansen_gfc_tile_ids(polygon.bounds)

    esa_2020 = _extract_esa_worldcover(
        polygon, year=2020, version="v100", tile_ids=esa_tiles, collect_tree_cells=True
    )
    esa_2021 = _extract_esa_worldcover(
        polygon, year=2021, version="v200", tile_ids=esa_tiles, collect_tree_cells=False
    )
    hansen = _extract_hansen_gfc(
        polygon,
        tile_ids=hansen_tiles,
        esa_2020_tiles_data=esa_2020.get("tiles_data"),
    )

    core_errors = esa_2020["errors"] + hansen["errors"]
    esa_2021_errors = esa_2021.get("errors", [])
    min_core_cov = min(esa_2020["coverage_pct"], hansen["coverage_pct"])
    overall_cov = min(min_core_cov, esa_2021.get("coverage_pct", 0.0))

    crs_verified = sorted(
        set(esa_2020.get("crs", []))
        | set(esa_2021.get("crs", []))
        | set(hansen.get("crs", []))
    )

    coverage_breakdown = {
        "esa2020Pct": round(float(esa_2020["coverage_pct"]), 2),
        "esa2021Pct": round(float(esa_2021.get("coverage_pct", 0.0)), 2),
        "hansenPct": round(float(hansen["coverage_pct"]), 2),
    }

    esa_valid = esa_2020["valid_area_sq_m"]
    hist_forest_pct = (
        (esa_2020["tree_area_sq_m"] / esa_valid * 100.0) if esa_valid > 0 else None
    )
    hist_forest_sq_m = (
        (area_sq_m * hist_forest_pct / 100.0) if hist_forest_pct is not None else None
    )
    cropland_pct = (
        (esa_2020["cropland_area_sq_m"] / esa_valid * 100.0) if esa_valid > 0 else None
    )
    cropland_sq_m = (area_sq_m * cropland_pct / 100.0) if cropland_pct is not None else None

    hansen_valid = hansen["valid_area_sq_m"]
    confirmed_loss_sq_m = hansen["confirmed_post_2020_loss_sq_m"]
    uncertain_loss_sq_m = hansen["uncertain_post_2020_loss_sq_m"]

    if hansen_valid > 0:
        confirmed_pct = min(100.0, confirmed_loss_sq_m / hansen_valid * 100.0)
        scaled_affected_sq_m = area_sq_m * (confirmed_pct / 100.0)
    else:
        confirmed_pct = None
        scaled_affected_sq_m = None

    loss_by_year_ha = {
        yr: round(sq_m / 10000.0, 4) for yr, sq_m in hansen["loss_by_year_sq_m"].items()
    }

    raw_ct = hansen.get("loss_crosstab_sq_m", {})
    scale_factor = (
        (scaled_affected_sq_m / confirmed_loss_sq_m)
        if confirmed_loss_sq_m > 0 and scaled_affected_sq_m is not None
        else 1.0
    )
    loss_crosstab = {
        "treeCoverHa": round(raw_ct.get("treeCover", 0.0) * scale_factor / 10000.0, 4),
        "mangrovesHa": round(raw_ct.get("mangroves", 0.0) * scale_factor / 10000.0, 4),
        "croplandHa": round(raw_ct.get("cropland", 0.0) * scale_factor / 10000.0, 4),
        "otherLandCoverHa": round(raw_ct.get("otherLandCover", 0.0) * scale_factor / 10000.0, 4),
        "unclassifiedHa": round(raw_ct.get("unclassified", 0.0) * scale_factor / 10000.0, 4),
    }

    limitations = [
        "Preliminary satellite screening only; does not establish legal EUDR compliance or certification.",
        "ESA WorldCover 'Tree cover' (Class 10) includes shade-grown agroforestry and tree plantations as well as natural forest.",
        "UMD Hansen GFC v1.12 (30 m) tracks gross tree-cover loss through 2024; disturbances in 2025+ require newer observations.",
        "Tree-cover loss pixels alone do not prove an EUDR violation without verifying national legal forest definitions and land-use history.",
    ]
    if esa_2021_errors or esa_2021.get("coverage_pct", 0.0) < MIN_COVERAGE_PCT:
        esa_2021_note = (
            f"ESA WorldCover 2021 tile coverage incomplete "
            f"({esa_2021.get('coverage_pct', 0.0):.1f}%)"
        )
        if esa_2021_errors:
            esa_2021_note += f": {'; '.join(esa_2021_errors)}"
        limitations.append(esa_2021_note)

    if core_errors or min_core_cov < MIN_COVERAGE_PCT or esa_valid == 0 or hansen_valid == 0:
        reasons = []
        if core_errors:
            reasons.append("; ".join(core_errors))
        if esa_2021_errors:
            reasons.append("; ".join(esa_2021_errors))
        if overall_cov < MIN_COVERAGE_PCT:
            reasons.append(
                f"Incomplete satellite coverage (ESA 2020: {esa_2020['coverage_pct']:.1f}%, "
                f"ESA 2021: {esa_2021.get('coverage_pct', 0.0):.1f}%, "
                f"Hansen GFC: {hansen['coverage_pct']:.1f}%)."
            )
        return {
            "farmId": farm_id,
            "analyzedAt": now_iso,
            "totalFarmAreaSqM": round(area_sq_m, 2),
            "totalFarmAreaHa": round(area_ha, 4),
            "historicalForestAreaSqM": round(hist_forest_sq_m, 2) if hist_forest_sq_m is not None else None,
            "historicalForestAreaHa": round(hist_forest_sq_m / 10000.0, 4) if hist_forest_sq_m is not None else None,
            "historicalForestPct": round(hist_forest_pct, 2) if hist_forest_pct is not None else None,
            "croplandAreaSqM": round(cropland_sq_m, 2) if cropland_sq_m is not None else None,
            "croplandPct": round(cropland_pct, 2) if cropland_pct is not None else None,
            "post2020LossDetected": None,
            "affectedAreaSqM": None,
            "affectedAreaHa": None,
            "affectedPercentage": None,
            "lossByYearHa": loss_by_year_ha,
            "lossCrossTab": loss_crosstab,
            "eudrOutcome": "yellow",
            "statusHeadline": "Insufficient data or uncertain classification. Manual verification required.",
            "statusReason": " ".join(reasons) if reasons else "Incomplete satellite dataset coverage.",
            "confidence": "Low (Incomplete coverage / dataset unavailable)",
            "limitations": limitations,
            "eudrDisclaimer": (
                "Missing or incomplete satellite observations cannot be classified as zero deforestation. "
                "Manual verification is required."
            ),
            "esa2020Breakdown": esa_2020["breakdown"],
            "esa2021Breakdown": esa_2021["breakdown"],
            "observationCells": esa_2020["tree_cells"] + hansen["loss_cells"],
            "datasets": _dataset_metadata(),
            "coveragePct": round(overall_cov, 2),
            "coverageBreakdown": coverage_breakdown,
            "crsVerified": crs_verified,
        }

    loss_on_tree_or_mangrove = (
        loss_crosstab["treeCoverHa"] + loss_crosstab["mangrovesHa"]
    )
    loss_on_cropland_only = (
        confirmed_loss_sq_m > 0.0
        and esa_2020.get("tiles_data")
        and loss_on_tree_or_mangrove == 0.0
        and loss_crosstab["croplandHa"] > 0.0
        and loss_crosstab["otherLandCoverHa"] == 0.0
    )

    if loss_on_cropland_only:
        outcome = "yellow"
        headline = "Insufficient data or uncertain classification. Manual verification required."
        reason = (
            f"Hansen GFC v1.12 detected {scaled_affected_sq_m / 10000.0:.3f} ha "
            f"({confirmed_pct:.2f}%) of post-2020 tree-cover loss exclusively on pixels "
            "classified as Cropland (Class 40) in ESA WorldCover 2020. This may reflect "
            "agroforestry/shade-tree management on existing agricultural land rather than "
            "forest conversion; manual verification against the EUDR forest definition is required."
        )
        post_2020_detected = True
        confidence = "Moderate-Low (Hansen loss overlaps ESA 2020 Cropland rather than Tree Cover)"
    elif confirmed_loss_sq_m > 0.0 and scaled_affected_sq_m is not None and confirmed_pct is not None:
        outcome = "red"
        headline = "Potential post-2020 forest conversion detected. Further verification required."
        active_years = [yr for yr, ha in loss_by_year_ha.items() if ha > 0]
        reason = (
            f"UMD Hansen GFC v1.12 detected {scaled_affected_sq_m / 10000.0:.3f} ha "
            f"({confirmed_pct:.2f}% of farm) of post-2020 tree-cover loss "
            f"(years: {', '.join(active_years) if active_years else '2021–2024'}). "
            f"ESA 2020 cross-tabulation: {loss_crosstab['treeCoverHa'] + loss_crosstab['mangrovesHa']:.3f} ha "
            f"on Tree cover/Mangroves, {loss_crosstab['croplandHa']:.3f} ha on Cropland, "
            f"{loss_crosstab['otherLandCoverHa']:.3f} ha on other woody/land cover."
        )
        post_2020_detected = True
        confidence = (
            "Moderate-High (30 m Hansen loss + 10 m ESA 2020 cross-tabulation; legal forest check required)"
            if area_ha >= 0.5
            else "Moderate (Small parcel <0.5 ha relative to 30 m Hansen pixel grid)"
        )
    elif uncertain_loss_sq_m > 0.0:
        outcome = "yellow"
        headline = "Insufficient data or uncertain classification. Manual verification required."
        reason = (
            "Uncertain forest classification: post-2020 disturbance pixels were flagged on "
            "sparse canopy (<10% tree cover in 2000) where EUDR forest status is ambiguous."
        )
        post_2020_detected = None
        scaled_affected_sq_m = None
        confirmed_pct = None
        confidence = "Low-Moderate (Sparse canopy classification ambiguity)"
    else:
        outcome = "green"
        headline = "No qualifying post-2020 deforestation detected in the available datasets."
        if hist_forest_pct is not None and hist_forest_pct > 0:
            reason = (
                f"ESA WorldCover 2020 indicates {hist_forest_pct:.1f}% pre-cutoff tree cover "
                f"(and {cropland_pct or 0.0:.1f}% cropland), while Hansen GFC v1.12 shows 0.00 ha "
                "of post-2020 (2021–2024) tree-cover loss inside the parcel. Pre-2020 tree or "
                "agroforestry cover without post-2020 conversion is not itself a post-cutoff deforestation event."
            )
        else:
            reason = (
                "ESA WorldCover 2020 and Hansen GFC v1.12 show no historical forest overlap and "
                "0.00 ha of post-2020 tree-cover loss inside the farm polygon."
            )
        post_2020_detected = False
        scaled_affected_sq_m = 0.0
        confirmed_pct = 0.0
        confidence = (
            "High (100% valid coverage across 10 m ESA WorldCover 2020 & 30 m Hansen GFC 2021–2024)"
            if overall_cov >= 99.0 and area_ha >= 0.5
            else "Moderate (Valid coverage; ESA 2021 partial or parcel <0.5 ha)"
        )

    return {
        "farmId": farm_id,
        "analyzedAt": now_iso,
        "totalFarmAreaSqM": round(area_sq_m, 2),
        "totalFarmAreaHa": round(area_ha, 4),
        "historicalForestAreaSqM": round(hist_forest_sq_m, 2) if hist_forest_sq_m is not None else None,
        "historicalForestAreaHa": round(hist_forest_sq_m / 10000.0, 4) if hist_forest_sq_m is not None else None,
        "historicalForestPct": round(hist_forest_pct, 2) if hist_forest_pct is not None else None,
        "croplandAreaSqM": round(cropland_sq_m, 2) if cropland_sq_m is not None else None,
        "croplandPct": round(cropland_pct, 2) if cropland_pct is not None else None,
        "post2020LossDetected": post_2020_detected,
        "affectedAreaSqM": round(scaled_affected_sq_m, 2) if scaled_affected_sq_m is not None else None,
        "affectedAreaHa": round(scaled_affected_sq_m / 10000.0, 4) if scaled_affected_sq_m is not None else None,
        "affectedPercentage": round(confirmed_pct, 2) if confirmed_pct is not None else None,
        "lossByYearHa": loss_by_year_ha,
        "lossCrossTab": loss_crosstab,
        "eudrOutcome": outcome,
        "statusHeadline": headline,
        "statusReason": reason,
        "confidence": confidence,
        "limitations": limitations,
        "eudrDisclaimer": (
            "Preliminary deforestation-risk assessment only. Satellite analysis alone does not "
            "provide legal EUDR certification or guarantee permission to trade; further EUDR "
            "requirements (legality of land use, tenure, supply-chain traceability, and Due "
            "Diligence Statement filing) must still be fulfilled."
        ),
        "esa2020Breakdown": esa_2020["breakdown"],
        "esa2021Breakdown": esa_2021["breakdown"],
        "observationCells": esa_2020["tree_cells"] + hansen["loss_cells"],
        "datasets": _dataset_metadata(),
        "coveragePct": round(overall_cov, 2),
        "coverageBreakdown": coverage_breakdown,
        "crsVerified": crs_verified,
    }

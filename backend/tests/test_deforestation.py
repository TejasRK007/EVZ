from __future__ import annotations

from unittest.mock import patch

import numpy as np
from fastapi.testclient import TestClient
from rasterio.crs import CRS
from rasterio.transform import from_origin
from shapely.geometry import Polygon

from app.deforestation import (
    _extract_hansen_gfc,
    analyze_farm_polygon,
    esa_worldcover_tile_ids,
    hansen_gfc_tile_ids,
    transform_polygon_to_crs,
    validate_and_build_polygon,
)
from app.main import app


def test_validate_polygon_accepts_valid_kenya_farm():
    coords = [
        (-0.4180, 36.9460),
        (-0.4165, 36.9490),
        (-0.4200, 36.9510),
        (-0.4220, 36.9475),
        (-0.4210, 36.9450),
    ]
    res = validate_and_build_polygon(coords)
    assert res.valid is True
    assert res.polygon is not None
    assert 200000.0 < res.area_sq_m < 300000.0


def test_validate_polygon_rejects_bowtie_and_few_points():
    assert validate_and_build_polygon([(0.0, 0.0), (0.0, 1.0)]).valid is False
    bowtie = [(0.0, 0.0), (0.01, 0.01), (0.0, 0.01), (0.01, 0.0)]
    res = validate_and_build_polygon(bowtie)
    assert res.valid is False
    assert "invalid" in (res.reason or "").lower()


def test_tile_id_calculations_including_india_and_kenya():
    # Nyeri, Kenya (-0.42, 36.95)
    assert esa_worldcover_tile_ids((36.945, -0.422, 36.951, -0.416)) == ["S03E036"]
    assert hansen_gfc_tile_ids((36.945, -0.422, 36.951, -0.416)) == ["00N_030E"]

    # Coorg, India (12.42N, 75.74E)
    assert esa_worldcover_tile_ids((75.738, 12.418, 75.742, 12.422)) == ["N12E075"]
    assert hansen_gfc_tile_ids((75.738, 12.418, 75.742, 12.422)) == ["20N_070E"]

    # Crossing equator (-0.01 to +0.01)
    assert esa_worldcover_tile_ids((36.1, -0.01, 36.2, 0.01)) == ["S03E036", "N00E036"]
    assert hansen_gfc_tile_ids((36.1, -0.01, 36.2, 0.01)) == ["00N_030E", "10N_030E"]


def test_crs_transformation_projects_wgs84_to_utm():
    wgs_poly = Polygon([(75.738, 12.418), (75.742, 12.418), (75.742, 12.422), (75.738, 12.422)])
    utm_crs = CRS.from_epsg(32643)  # WGS84 / UTM zone 43N (South India)
    projected = transform_polygon_to_crs(wgs_poly, utm_crs)
    assert projected.is_valid
    minx, miny, maxx, maxy = projected.bounds
    assert 500000 < minx < 650000
    assert 1300000 < miny < 1450000
    assert (maxx - minx) > 350.0  # ~435 m


def test_small_parcel_returns_yellow_insufficient_resolution():
    tiny = [
        (-0.4180, 36.9460),
        (-0.4180, 36.94618),
        (-0.41818, 36.94618),
        (-0.41818, 36.9460),
    ]
    res = analyze_farm_polygon("FRM-TINY", tiny)
    assert res["eudrOutcome"] == "yellow"
    assert res["post2020LossDetected"] is None
    assert res["affectedAreaSqM"] is None
    assert "resolution" in res["statusReason"].lower()


def test_green_even_when_pre_2020_forest_present_with_zero_post_2020_loss():
    coords = [
        (12.418, 75.738),
        (12.418, 75.742),
        (12.422, 75.742),
        (12.422, 75.738),
    ]
    mock_esa_2020 = {
        "valid_area_sq_m": 200000.0,
        "coverage_pct": 100.0,
        "tree_area_sq_m": 120000.0,
        "cropland_area_sq_m": 80000.0,
        "breakdown": [],
        "tree_cells": [],
        "errors": [],
        "tiles_data": [],
        "crs": ["EPSG:4326"],
    }
    mock_esa_2021 = {**mock_esa_2020, "tree_cells": []}
    mock_hansen = {
        "valid_area_sq_m": 200000.0,
        "coverage_pct": 100.0,
        "pre_2020_forest_area_sq_m": 120000.0,
        "confirmed_post_2020_loss_sq_m": 0.0,
        "uncertain_post_2020_loss_sq_m": 0.0,
        "loss_by_year_sq_m": {"2021": 0.0, "2022": 0.0, "2023": 0.0, "2024": 0.0},
        "loss_crosstab_sq_m": {
            "treeCover": 0.0,
            "mangroves": 0.0,
            "cropland": 0.0,
            "otherLandCover": 0.0,
            "unclassified": 0.0,
        },
        "loss_cells": [],
        "errors": [],
        "crs": ["EPSG:4326"],
    }
    with patch("app.deforestation._extract_esa_worldcover", side_effect=[mock_esa_2020, mock_esa_2021]), \
         patch("app.deforestation._extract_hansen_gfc", return_value=mock_hansen):
        res = analyze_farm_polygon("FRM-GREEN", coords)

    assert res["eudrOutcome"] == "green"
    assert res["post2020LossDetected"] is False
    assert res["historicalForestPct"] == 60.0
    assert res["affectedAreaHa"] == 0.0
    assert "No qualifying post-2020 deforestation detected" in res["statusHeadline"]


def test_red_when_post_2020_loss_detected_on_tree_cover():
    coords = [
        (12.418, 75.738),
        (12.418, 75.742),
        (12.422, 75.742),
        (12.422, 75.738),
    ]
    mock_esa = {
        "valid_area_sq_m": 200000.0,
        "coverage_pct": 100.0,
        "tree_area_sq_m": 100000.0,
        "cropland_area_sq_m": 100000.0,
        "breakdown": [],
        "tree_cells": [],
        "errors": [],
        "tiles_data": [],
        "crs": ["EPSG:4326"],
    }
    mock_hansen = {
        "valid_area_sq_m": 200000.0,
        "coverage_pct": 100.0,
        "pre_2020_forest_area_sq_m": 100000.0,
        "confirmed_post_2020_loss_sq_m": 20000.0,
        "uncertain_post_2020_loss_sq_m": 0.0,
        "loss_by_year_sq_m": {"2021": 0.0, "2022": 15000.0, "2023": 5000.0, "2024": 0.0},
        "loss_crosstab_sq_m": {
            "treeCover": 15000.0,
            "mangroves": 0.0,
            "cropland": 5000.0,
            "otherLandCover": 0.0,
            "unclassified": 0.0,
        },
        "loss_cells": [],
        "errors": [],
        "crs": ["EPSG:4326"],
    }
    with patch("app.deforestation._extract_esa_worldcover", return_value=mock_esa), \
         patch("app.deforestation._extract_hansen_gfc", return_value=mock_hansen):
        res = analyze_farm_polygon("FRM-RED", coords)

    assert res["eudrOutcome"] == "red"
    assert res["post2020LossDetected"] is True
    assert res["affectedPercentage"] == 10.0
    assert res["lossByYearHa"]["2022"] == 1.5
    assert res["lossByYearHa"]["2023"] == 0.5
    assert res["lossCrossTab"]["treeCoverHa"] > 0
    assert res["lossCrossTab"]["croplandHa"] > 0
    assert "Potential post-2020 forest conversion detected" in res["statusHeadline"]


def test_esa_2021_error_surfaced_in_limitations_and_coverage():
    coords = [
        (12.418, 75.738),
        (12.418, 75.742),
        (12.422, 75.742),
        (12.422, 75.738),
    ]
    mock_esa_2020 = {
        "valid_area_sq_m": 200000.0,
        "coverage_pct": 100.0,
        "tree_area_sq_m": 0.0,
        "cropland_area_sq_m": 200000.0,
        "breakdown": [],
        "tree_cells": [],
        "errors": [],
        "tiles_data": [],
        "crs": ["EPSG:4326"],
    }
    mock_esa_2021 = {
        "valid_area_sq_m": 0.0,
        "coverage_pct": 0.0,
        "tree_area_sq_m": 0.0,
        "cropland_area_sq_m": 0.0,
        "breakdown": [],
        "tree_cells": [],
        "errors": ["ESA 2021 tile N12E075: HTTP 503"],
        "tiles_data": [],
        "crs": [],
    }
    mock_hansen = {
        "valid_area_sq_m": 200000.0,
        "coverage_pct": 100.0,
        "pre_2020_forest_area_sq_m": 0.0,
        "confirmed_post_2020_loss_sq_m": 0.0,
        "uncertain_post_2020_loss_sq_m": 0.0,
        "loss_by_year_sq_m": {"2021": 0.0, "2022": 0.0, "2023": 0.0, "2024": 0.0},
        "loss_crosstab_sq_m": {
            "treeCover": 0.0,
            "mangroves": 0.0,
            "cropland": 0.0,
            "otherLandCover": 0.0,
            "unclassified": 0.0,
        },
        "loss_cells": [],
        "errors": [],
        "crs": ["EPSG:4326"],
    }
    with patch("app.deforestation._extract_esa_worldcover", side_effect=[mock_esa_2020, mock_esa_2021]), \
         patch("app.deforestation._extract_hansen_gfc", return_value=mock_hansen):
        res = analyze_farm_polygon("FRM-ESA21-ERR", coords)

    assert res["coverageBreakdown"]["esa2020Pct"] == 100.0
    assert res["coverageBreakdown"]["esa2021Pct"] == 0.0
    assert res["coverageBreakdown"]["hansenPct"] == 100.0
    assert any("ESA WorldCover 2021" in lim for lim in res["limitations"])


def test_crosstab_reprojects_esa_to_hansen_and_separates_tree_vs_cropland():
    poly = Polygon([(75.738, 12.418), (75.742, 12.418), (75.742, 12.422), (75.738, 12.422)])
    wgs84 = CRS.from_epsg(4326)
    hansen_tf = from_origin(75.738, 12.422, 0.00025, 0.00025)
    esa_tf = from_origin(75.738, 12.422, 0.0000833333, 0.0000833333)

    # 4x4 Hansen pixels: top-left pixel lost in 2022 (Tree Cover in ESA), bottom-right lost in 2023 (Cropland in ESA)
    tc = np.full((4, 4), 60, dtype=np.uint8)
    ly = np.zeros((4, 4), dtype=np.uint8)
    ly[0, 0] = 22
    ly[3, 3] = 23
    dm = np.ones((4, 4), dtype=np.uint8)

    esa_band = np.full((12, 12), 10, dtype=np.uint8)
    esa_band[9:, 9:] = 40  # bottom-right quadrant = Cropland

    esa_tiles_data = [{"band": esa_band, "transform": esa_tf, "crs": wgs84}]

    with patch(
        "app.deforestation._read_masked_cog",
        side_effect=[(tc, hansen_tf, wgs84), (ly, hansen_tf, wgs84), (dm, hansen_tf, wgs84)],
    ):
        h_res = _extract_hansen_gfc(poly, ["20N_070E"], esa_2020_tiles_data=esa_tiles_data)

    assert h_res["loss_crosstab_sq_m"]["treeCover"] > 0
    assert h_res["loss_crosstab_sq_m"]["cropland"] > 0
    assert h_res["loss_by_year_sq_m"]["2022"] > 0
    assert h_res["loss_by_year_sq_m"]["2023"] > 0


def test_yellow_when_coverage_incomplete_or_error():
    coords = [
        (-0.4180, 36.9460),
        (-0.4165, 36.9490),
        (-0.4200, 36.9510),
        (-0.4220, 36.9475),
    ]
    mock_esa = {
        "valid_area_sq_m": 50000.0,
        "coverage_pct": 50.0,
        "tree_area_sq_m": 0.0,
        "cropland_area_sq_m": 0.0,
        "breakdown": [],
        "tree_cells": [],
        "errors": ["Network timeout"],
        "tiles_data": [],
        "crs": [],
    }
    mock_hansen = {
        "valid_area_sq_m": 200000.0,
        "coverage_pct": 100.0,
        "pre_2020_forest_area_sq_m": 0.0,
        "confirmed_post_2020_loss_sq_m": 0.0,
        "uncertain_post_2020_loss_sq_m": 0.0,
        "loss_by_year_sq_m": {"2021": 0.0, "2022": 0.0, "2023": 0.0, "2024": 0.0},
        "loss_crosstab_sq_m": {
            "treeCover": 0.0,
            "mangroves": 0.0,
            "cropland": 0.0,
            "otherLandCover": 0.0,
            "unclassified": 0.0,
        },
        "loss_cells": [],
        "errors": [],
        "crs": ["EPSG:4326"],
    }
    with patch("app.deforestation._extract_esa_worldcover", return_value=mock_esa), \
         patch("app.deforestation._extract_hansen_gfc", return_value=mock_hansen):
        res = analyze_farm_polygon("FRM-YELLOW", coords)

    assert res["eudrOutcome"] == "yellow"
    assert res["post2020LossDetected"] is None
    assert res["affectedAreaHa"] is None


def test_fastapi_endpoints():
    client = TestClient(app)
    h = client.get("/health")
    assert h.status_code == 200
    assert h.json()["status"] == "ok"

    bad = client.post("/api/deforestation/analyze", json={"farmId": "F1", "polygon": [{"lat": 0, "lng": 0}]})
    assert bad.status_code == 422

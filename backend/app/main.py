from __future__ import annotations

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from app.deforestation import analyze_farm_polygon


class CoordinatePoint(BaseModel):
    lat: float = Field(..., ge=-90.0, le=90.0)
    lng: float = Field(..., ge=-180.0, le=180.0)


class DeforestationAnalyzeRequest(BaseModel):
    farmId: str = Field(..., min_length=1)
    polygon: list[CoordinatePoint] = Field(..., min_length=3)


app = FastAPI(
    title="TERRON Geospatial Deforestation Analysis API",
    version="1.0.0",
    description=(
        "Analyzes WGS84 farm polygons against ESA WorldCover 2020/2021 (10 m) "
        "and UMD Hansen Global Forest Change v1.12 (2000–2024, 30 m) for EUDR "
        "Dec 31, 2020 cutoff screening."
    ),
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok", "service": "terron-geospatial"}


@app.post("/api/deforestation/analyze")
def analyze_deforestation(payload: DeforestationAnalyzeRequest) -> dict:
    if len(payload.polygon) < 3:
        raise HTTPException(
            status_code=422,
            detail="At least 3 polygon coordinates are required.",
        )
    coords = [(pt.lat, pt.lng) for pt in payload.polygon]
    return analyze_farm_polygon(payload.farmId, coords)

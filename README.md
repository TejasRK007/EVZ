# 🌍 TERRON — Farm Traceability, Deforestation Risk & Carbon Intelligence Platform

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![FastAPI](https://img.shields.io/badge/FastAPI-Geospatial%20API-009688?style=for-the-badge&logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com)
[![Firebase](https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)](https://firebase.google.com)
[![EUDR Compliance](https://img.shields.io/badge/EUDR-Regulation%20(EU)%202023/1115-2E7D32?style=for-the-badge&logo=european-union&logoColor=white)](https://environment.ec.europa.eu/topics/forests/deforestation/regulation-deforestation-free-products_en)
[![IPCC Tier-1](https://img.shields.io/badge/Carbon-IPCC%20Tier--1%20%7C%20AR6-10B981?style=for-the-badge)](https://www.ipcc.ch/)

---

## 📖 Overview

**TERRON** is a cross-platform agricultural intelligence and compliance platform built to connect smallholder farming communities and agribusinesses with international sustainability standards. It streamlines compliance with the **European Union Deforestation Regulation (EUDR)**, provides live GPS & manual polygon boundary mapping on OpenStreetMap/satellite imagery, runs geospatial deforestation risk screening against **ESA WorldCover** & **UMD Hansen Global Forest Change**, models **IPCC Tier-1 / AR6 / CEA India Carbon Footprints**, and generates **Due Diligence Statements (DDS)** and supply chain custody passports.

---

## ✨ Key Capabilities & Subsystems

### 1. 🌾 Georeferenced Farm Registry
* **3-Step Registration Wizard**: Capture farm metadata, cadastral identifiers (County, Sub-county, Village, Land Reference), and tenure proof.
* **Farm Detail & Analytics**: Inspect saved parcel geometry, risk status, carbon metrics, and compliance progress from a single view.

### 2. 🗺️ OpenStreetMap & Live GPS Boundary Mapping
* **Dual-Layer Map View**: Switch seamlessly between **OpenStreetMap** (`flutter_map`) and **Esri World Imagery** satellite tiles — no Google Maps API key required.
* **Live Walking Capture & Manual Drawing**: Walk farm boundaries with foreground GPS tracking (`geolocator`, filtering updates to ≤ 15 m accuracy) or manually tap vertices on the map with Undo, Fit-to-Bounds, and Redraw controls.
* **Geodesic Calculations**: Real-time walking distance ($m$), closed perimeter ($m$), and area ($ha$, $acres$, $m^2$) via `GeoUtils`, with tactile haptic feedback and a collapsible metrics sheet.

### 3. 🛰️ Geospatial Deforestation & EUDR Screening
* **FastAPI Geospatial Backend (`backend/`)**: Evaluates WGS84 farm polygons against **ESA WorldCover 2020/2021 (10 m)** and **UMD Hansen Global Forest Change v1.12 (2000–2024, 30 m)** for the mandatory **December 31, 2020** EUDR cutoff date.
* **Local Fallback Mode**: Automatically falls back to deterministic client-side screening if the backend service is unreachable, while displaying backend health status.
* **Verification Queue**: Inspector workflow for reviewing flagged and pending parcels.

### 4. 🌿 IPCC Tier-1 / AR6 Carbon Footprint Engine
* **Emissions & Sequestration Modeling**: Calculates crop-specific emissions, agroforestry biomass sequestration, and Soil Organic Carbon (SOC) accruals using IPCC Tier-1 / AR6 / CEA India factors.
* **Interactive Breakdown**: Visualizes net carbon balance ($t\text{CO}_2\text{e}$) and estimated carbon credit potential.

### 5. 📦 Supply Chain Custody & QR Passports
* **Custody Timeline**: Tracks harvest-to-export batches with EUDR clearance status and QR passport identifiers.

### 6. 📄 Environmental Dossier & DDS Export
* **EU Due Diligence Statement (DDS)**: Compiles parcel coordinates, deforestation screening results, carbon intelligence, and tenure metadata into exportable audit dossiers.

### 7. 🔐 User-Scoped Firebase Auth & Firestore Rules
* **Authentication & Cloud Sync**: Firebase Auth + Cloud Firestore sync (`users/{uid}/farms`, `users/{uid}/batches`, etc.) enforced by [firestore.rules](firestore.rules), with automatic local mock fallback when offline.

---

## 🏛️ Application Architecture

```
                         TERRON Mobile & Web App (Flutter)
                                        │
       ┌────────────────────────────────┼────────────────────────────────┐
       │                                │                                │
       ▼                                ▼                                ▼
┌──────────────────────┐    ┌──────────────────────┐    ┌──────────────────────────┐
│   Authentication     │    │   Core Subsystems    │    │   Geospatial & Engines   │
│ • Firebase Auth      │    │ • Farm Registry      │    │ • OpenStreetMap / Esri   │
│ • Email & Register   │    │ • GPS Boundary Map   │    │ • Geolocator GPS Stream  │
│ • Role Personas      │    │ • Verification Queue │    │ • Geodesic Area/Dist     │
│ • Local Fallback     │    │ • Supply Chain & QR  │    │ • IPCC/AR6 Carbon Engine │
└──────────────────────┘    │ • DDS Dossier Export │    └────────────┬─────────────┘
                            └──────────┬───────────┘                 │
                                       │                             │ HTTP REST
                                       ▼                             ▼
                            ┌──────────────────────┐    ┌──────────────────────────┐
                            │ Reactive TerronState │    │ FastAPI Geospatial API   │
                            │   (ChangeNotifier)   │    │ • GET  /health           │
                            └──────────┬───────────┘    │ • POST /api/deforestation│
                                       │                │        /analyze          │
                         ┌─────────────┴─────────────┐  │   (ESA WorldCover & UMD  │
                         ▼                           ▼  │    Hansen GFC v1.12)     │
              ┌────────────────────┐      ┌────────────────────┐ └─────────────────┘
              │  Cloud Firestore   │      │   Offline Local    │
              │ (User-Scoped Sync) │      │   Cache Fallback   │
              └────────────────────┘      └────────────────────┘
```

---

## 📂 Project Structure

```
EVZ/
├── backend/
│   ├── app/
│   │   ├── __init__.py
│   │   ├── main.py                         # FastAPI app (/health, /api/deforestation/analyze)
│   │   └── deforestation.py                # ESA WorldCover & UMD Hansen GFC analysis
│   ├── tests/
│   │   └── test_deforestation.py           # Backend geospatial unit & API tests
│   ├── pytest.ini
│   └── requirements.txt
├── lib/
│   ├── core/
│   │   ├── models/
│   │   │   ├── carbon_footprint.dart       # Carbon footprint data models
│   │   │   └── deforestation_analysis.dart # Deforestation screening models
│   │   ├── router/
│   │   │   └── app_router.dart             # GoRouter navigation configuration
│   │   ├── services/
│   │   │   ├── carbon_calculator_engine.dart # IPCC Tier-1 / AR6 / CEA India engine
│   │   │   ├── deforestation_service.dart  # Backend REST client + offline fallback
│   │   │   └── firebase_service.dart       # Firebase Auth & user-scoped Firestore sync
│   │   ├── state/
│   │   │   └── terron_state.dart           # Reactive ChangeNotifier state engine
│   │   ├── theme/
│   │   │   └── app_theme.dart              # Dark Slate & Mint/Emerald design system
│   │   ├── utils/
│   │   │   └── geo_utils.dart              # Geodesic distance, perimeter & area helpers
│   │   └── widgets/
│   │       └── terron_widgets.dart         # Shared responsive UI components
│   ├── features/
│   │   ├── auth/                           # Login, Register & Forgot Password screens
│   │   ├── carbon_calculator/              # Carbon calculator entry screen
│   │   ├── carbon_footprint/               # Farm Carbon Footprint modeling UI
│   │   ├── dashboard/
│   │   │   ├── dashboard_screen.dart       # KPIs, alerts, quick actions, charts & farms
│   │   │   └── main_shell.dart             # Bottom navigation shell with haptics
│   │   ├── deforestation_risk/             # Geospatial deforestation risk analysis UI
│   │   ├── dossier/                        # EUDR Due Diligence Statement (DDS) export
│   │   ├── farm_registration/              # 3-step farm wizard & farm detail screen
│   │   ├── gps_mapping/                    # OpenStreetMap & live GPS polygon mapper
│   │   ├── profile/                        # User profile & account settings
│   │   ├── splash/                         # Animated brand splash screen
│   │   ├── supply_chain/                   # Batch custody timeline & QR passports
│   │   └── verification/                   # EUDR verification & inspector review
│   ├── firebase_options.dart               # Cross-platform Firebase configuration
│   └── main.dart                           # App entry point
├── test/
│   ├── intelligence_features_test.dart     # Carbon & deforestation engine tests
│   └── widget_test.dart                    # Viewport, GeoUtils, state & GPS map tests
├── firestore.rules                         # User-scoped Firestore security rules
├── pubspec.yaml                            # Flutter dependencies
└── README.md
```

---

## 🚀 Getting Started

### Prerequisites
* [Flutter SDK](https://flutter.dev/docs/get-started/install) (3.19+ / Dart 3.3+)
* Android Studio / Xcode (for mobile builds) or Chrome (for web builds)
* Python 3.10+ (optional, only if running the local FastAPI deforestation backend)

### 1. Install Flutter Dependencies
```bash
git clone https://github.com/TejasRK007/EVZ.git
cd EVZ
flutter pub get
```

### 2. OpenStreetMap & Live GPS Setup
The GPS Mapping screen uses **OpenStreetMap** (`flutter_map` + `latlong2`) and live foreground GPS tracking (`geolocator`) — **no Google Maps API key or `--dart-define` flag is required**.

* Location permission is requested only when centering on your position or starting live walking capture.
* Walking boundary capture accepts GPS fixes with reported accuracy of **15 m or better**; manual map tapping is always available.
* Internet access is required to load live OpenStreetMap / Esri satellite tiles.

### 3. Optional: Run the Geospatial Deforestation Backend
To enable live ESA WorldCover / Hansen GFC analysis from the Python API:

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

Verify the backend health endpoint:
```bash
curl http://127.0.0.1:8000/health
```

**Connecting from a physical phone:**
By default, `DeforestationService` points to `http://127.0.0.1:8000`. When running on a physical device:
* **Android via USB:** Forward port `8000` with `adb reverse tcp:8000 tcp:8000`
* **Or pass your machine's LAN IP:**
  ```bash
  flutter run --dart-define=TERRON_API_URL=http://<YOUR_MACHINE_IP>:8000
  ```

### 4. Run Code Analysis & Test Suite
```bash
flutter analyze
flutter test
```

### 5. Launch the App
```bash
# Run on a connected Android/iOS device or Chrome
flutter run
```

### 6. Download Android APK
A prebuilt Android release APK is available directly in the repository:
* **[Download `terron-v1.0.0.apk`](releases/terron-v1.0.0.apk)** (v1.0.0+1)

---

## 🧪 Testing & Verification

The Flutter codebase is verified with **0 static analysis issues** (`flutter analyze`) and **all 13 automated tests passing** (`flutter test`) across:
* **Standard Phone** (`390×844`)
* **Narrow Screen** (`320×568`)
* **Tablet View** (`800×1280`)
* **Geodesic & State Integrity** (`GeoUtils`, `TerronState`, `GpsMappingScreen` OpenStreetMap & manual drawing)
* **Intelligence Engines** (IPCC 2019 / AR6 / CEA India carbon calculations & deforestation risk models)

---

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

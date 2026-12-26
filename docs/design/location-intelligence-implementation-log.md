# Location Intelligence & Real-Time GPS Tracking (`LOC-01` – `LOC-07`) — Implementation Log

**Date:** 2026-12-26  
**Status:** Core Backend, Mobile GPS Foundation & Web Map Implemented (`LOC-01`–`LOC-06` code complete; `LOC-07` real-device field acceptance pending)

---

## 1. Completed Milestones

- **LOC-01 (GPS Foundation — Flutter):**
  - Updated [AndroidManifest.xml](file:///d:/odsaathi-code/apps/mobile/android/app/src/main/AndroidManifest.xml) with `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, and `${GOOGLE_MAPS_API_KEY}` placeholder.
  - Created [rider_location_service.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/location/rider_location_service.dart) for permission checks, throttled battery-aware GPS streaming, and one-shot OTP GPS evidence capture; wired into [rider_workspace_screen.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/rider_workspace_screen.dart).
- **LOC-02 (Go Location Engine & PostGIS Migration):**
  - Created [120_location_tracking.sql](file:///d:/odsaathi-code/backend/migrations/120_location_tracking.sql) (`rider_live_locations`, `location_breadcrumbs`, GIST spatial index, `odsaathi_app` grants; no RLS).
  - Created [backend/internal/location/service.go](file:///d:/odsaathi-code/backend/internal/location/service.go) & [service_test.go](file:///d:/odsaathi-code/backend/internal/location/service_test.go) (`POST /api/v1/location/update`, coordinate/accuracy/freshness validation).
- **LOC-03 (Google Maps Integration):**
  - Created [LiveRiderMap.tsx](file:///d:/odsaathi-code/apps/customer-web/components/LiveRiderMap.tsx) (uses Google Maps Embed when `NEXT_PUBLIC_GOOGLE_MAPS_API_KEY` is configured, with coordinate fallback) and embedded on [Customer Order Detail](file:///d:/odsaathi-code/apps/customer-web/app/orders/%5Bid%5D/page.tsx); added key placeholders to [.env.example](file:///d:/odsaathi-code/.env.example).
- **LOC-04 (Real-Time Tracking via Scoped SSE):**
  - `location.Service` publishes `delivery.location_updated` & `transport.location_updated` via `notifications.Hub` to authorized customer/merchant subscribers, plus `GET /api/v1/orders/{id}/rider-location`.
- **LOC-05 (Location Intelligence):**
  - Implemented `FindNearbyRiders` (PostGIS `ST_DWithin` + `ST_Distance`), `EstimateRoadDistanceAndETA` (`1.35x` road factor), and `GET /api/v1/location/eta`.
- **LOC-06 (GPS + Handover OTP):**
  - Implemented `handoverotp.LocationProximityChecker` on `location.Service` (`100m` pickup / `150m` delivery, `<= 60s` freshness, `<= 50m` accuracy) and wired it into `defaultHandoverEngine.SetProximityChecker(locationSvc)` in [main.go](file:///d:/odsaathi-code/backend/cmd/api/main.go). `HANDOVER_GPS_VALIDATION_ENABLED` remains `false` until `LOC-07` real-device acceptance.

---

## 2. Verification Evidence

- **Migration `120_location_tracking.sql`:** **PASS** on `odsaathi-postgres`; `odsaathi_app` grants verified (`rll_ok = t`, `lb_ok = t`).
- **Go Unit Tests (`internal/location/...`, `internal/handoverotp/...`):** **PASS** (`TestHaversineAndRoadETA`, `TestValidCoordinateBounds`, `TestProximityAccuracyGuard`, plus all `handoverotp` unit tests).
- **Flutter Analyze:** **0 errors** on `rider_location_service.dart` and `rider_workspace_screen.dart`.
- **Customer Web Build (`npm run build`):** **PASS** (exit code `0`).
- **LOC-07 (Real-Device Acceptance):** Pending physical Android device testing (battery, weak network, rural Cuttack/Jajpur route validation) before enabling `HANDOVER_GPS_VALIDATION_ENABLED=true`.

# Location Intelligence & Real-Time GPS Tracking (`LOC-01` – `LOC-07`) — Planning Milestone

**Date:** 2026-12-26  
**Prerequisite:** Handover & Completion Verification Engine (`HOV-01`–`HOV-06` at commit `924dda1`)  
**Status:** Planning Milestone (Awaiting approval before implementation)

---

## 1. Implementation Sequence (`LOC-01` through `LOC-07`)

| Phase | Title | Scope & Deliverables |
| :--- | :--- | :--- |
| **LOC-01** | **GPS Foundation** | Flutter location permissions (foreground & background rationale), battery-aware background tracking for active riders/drivers, and integration with rider online/offline availability lease lifecycle. |
| **LOC-02** | **Go Location Engine** | Reusable Go module (`backend/internal/location`) for authenticated GPS ingestion, PostGIS `GEOGRAPHY(Point, 4326)` storage (latest + bounded breadcrumb history), freshness (`<= 60s`), and accuracy (`<= 50m`) validation. |
| **LOC-03** | **Google Maps Integration** | Android Google Maps SDK & Web Maps integration (`Customer Web`, `Merchant Web`, `Admin Web`), restricted per-platform API keys, and configurable map provider abstraction (preserving Light/Dark map styling). |
| **LOC-04** | **Real-Time Tracking** | Scoped SSE location events (`delivery.location_updated`, `transport.location_updated`) for Customer, Merchant, and Admin portals with strict ownership/assignment authorization. |
| **LOC-05** | **Location Intelligence** | Nearby rider/driver assignment using PostGIS spatial indexing, road distance & delivery ETA calculation, and locality/service-coverage validation. |
| **LOC-06** | **GPS + Handover OTP** | Implement `handoverotp.LocationProximityChecker` backed by `location.Engine`: enforce configurable proximity thresholds (100m merchant pickup, 150m customer delivery), accuracy/freshness checks, and audited rural address exception workflow; then enable `HANDOVER_GPS_VALIDATION_ENABLED`. |
| **LOC-07** | **Acceptance** | Real-device GPS testing, battery consumption profiling, weak-network buffering/retry, privacy & consent verification, and rural route validation (Cuttack/Jajpur). |

---

## 2. Roadmap Alignment

- **Completed / Implemented:** Clean OdSaathi repository, Automatic Handover OTP Engine (`924dda1`).
- **Current / Next Milestone:** **GPS & Location Intelligence (`LOC-01`–`LOC-07`)** → Google Maps & Live Tracking.
- **External Approvals Pending:** Razorpay payment integration, Fast2SMS + Jio DLT fallback template.
- **Deferred:** PostgreSQL RLS (out of scope for current phase).
- **Future:** Mobile & web design refinement, production security hardening, consolidated release acceptance, public pilot launch.

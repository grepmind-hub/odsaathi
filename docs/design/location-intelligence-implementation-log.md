# Location Intelligence & Real-Time GPS Tracking (`LOC-01` – `LOC-07`) — Implementation & Acceptance Log

**Date:** 2026-12-26  
**Checkpoint Commit:** `b293d67` on `dev-01-feature`  
**Status:** Gap Closures Implemented & Compiled (`LOC-01`–`LOC-06`); `LOC-07` Physical-Device & Live API Key Acceptance Pending

---

## 1. Targeted Gap Closure Summary (Post-`b293d67`)

1. **Android Foreground Service, Lifecycle & Bounded Offline Queue (`LOC-01`, `LOC-08`):**
   - Updated [rider_location_service.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/location/rider_location_service.dart) with `AndroidSettings` + `ForegroundNotificationConfig` (`enableWakeLock: true`) for screen-lock tracking, and a bounded offline retry queue (`maxOfflineQueueSize = 25`) that flushes on reconnect.
   - Wired `RiderLocationService.instance.stopTracking()` on `logout()` in [app_provider.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/providers/app_provider.dart) and on rider/driver `offline` status in [rider_workspace_screen.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/rider_workspace_screen.dart) and [transport_driver_workspace_screen.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/transport_driver_workspace_screen.dart).
2. **Google Routes API & Honest Distance/ETA Attribution:**
   - Added [routes.go](file:///d:/odsaathi-code/backend/internal/location/routes.go) (`GoogleRoutesProvider` calling `routes.googleapis.com/directions/v2:computeRoutes` via `GOOGLE_MAPS_API_KEY`, falling back to `HaversineEstimateProvider` with explicit `"source": "haversine_estimate"`).
3. **Spoofing Guard, Breadcrumb Sampling, Retention & Auth Isolation:**
   - Added `MaxPlausibleSpeedMPS = 50.0` (180 km/h) jump/spoofing guard (`422 LOCATION_SPOOF_DETECTED`), `BreadcrumbMinInterval = 30s` / `BreadcrumbMinDistanceMeters = 25m` sampling, and `PruneOldBreadcrumbs` retention cleanup in [service.go](file:///d:/odsaathi-code/backend/internal/location/service.go).
   - Restricted `HandleOrderRiderLocation` to non-terminal orders (`NOT IN ('delivered','cancelled','rejected')`) and added `GET /api/v1/transport/bookings/{id}/driver-location` for active transport trips (`confirmed`, `arrived`, `in_progress`).
4. **Dispatch Proximity Integration:**
   - Updated [deliverydispatch/service.go](file:///d:/odsaathi-code/backend/internal/deliverydispatch/service.go) rider selection to tie-break by PostGIS `ST_Distance` to merchant pickup for riders with fresh GPS (`<= 2m`), preserving approval, availability, workload, vehicle capability, locality, and cooldown rules.
5. **Compose & Environment Propagation:**
   - Added `GOOGLE_MAPS_API_KEY` to [docker-compose.yml](file:///d:/odsaathi-code/docker-compose.yml) and [.env.example](file:///d:/odsaathi-code/.env.example) (no secrets committed).

---

## 2. Consolidated Verification Matrix

| Criterion | Status | Evidence |
| :--- | :--- | :--- |
| Migration `120_location_tracking.sql` & grants | **PASS** | Applied to `odsaathi-postgres`; `odsaathi_app` grants (`rll_ok = t`, `lb_ok = t`) |
| Go unit tests (`location`, `handoverotp`, `transport`, `platformfulfillment`) | **PASS** | `go test -v ...` exited `0` (4/4 `location` tests, 4/4 `handoverotp` unit tests, 2/2 `transport`, 9/9 `platformfulfillment` unit subtests) |
| Go full backend build (`go build ./...`) | **PASS** | Exited `0` |
| Flutter analyzer (`rider_location_service.dart`, `app_provider.dart`, `rider_workspace_screen.dart`, `transport_driver_workspace_screen.dart`) | **PASS** | `0` errors (only pre-existing info/warning lints) |
| Customer Web build (`LiveRiderMap.tsx`) | **PASS** | `npm run build` exited `0` |
| DB-backed integration tests (`handoverotp`, `deliverydispatch`, `platformfulfillment`) | **BLOCKED (Env)** | `odsaathi-postgres` does not publish `5432` to `127.0.0.1` for host `go test` |
| Live Google Maps / Google Routes API | **BLOCKED (Keys)** | Pending restricted `GOOGLE_MAPS_API_KEY` / `NEXT_PUBLIC_GOOGLE_MAPS_API_KEY` provisioning |
| `LOC-07`: Real-device Android foreground GPS, battery, weak network & rural route validation | **BLOCKED (Device)** | Requires physical Android device field test; `HANDOVER_GPS_VALIDATION_ENABLED` remains `false` |

---

## 3. Mobile Handover OTP, Bilingual EN/OR UI, Theme Consistency & Admin Portal Update (2026-12-27)

1. **Auto-Generated 6-Digit Handover OTP UX & Backend Alignment:**
   - Added [handover_otp_card.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/widgets/handover_otp_card.dart) with automatic OTP loading, live expiry countdown timer, and post-expiry retry/regenerate action; integrated into [merchant_platform_orders_screen.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/merchant_platform_orders_screen.dart) and [order_tracking_screen.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/order_tracking_screen.dart).
   - Fixed `maxLength: 4` -> `6` for the transport driver pickup OTP dialog in [transport_driver_workspace_screen.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/transport_driver_workspace_screen.dart).
2. **Unified Signature Teal Headers, Odia Font Fallback & Light/Dark Consistency:**
   - Added `'Noto Sans Oriya'` font fallback and unified Signature Teal `AppBarTheme` (Light & Dark modes) in [odsaathi_typography.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/theme/odsaathi_typography.dart) and [app_theme.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/theme/app_theme.dart).
   - Removed hardcoded white/green `AppBar` background overrides and replaced hardcoded `AppTheme.background` scaffold backgrounds with `context.odsaathi.canvas` across customer, service, profile, and admin screens.
3. **Unified English / Odia Locale Switcher & Full-Body Screen Translations:**
   - Added `setAppLocale(ref, locale)` in [app_strings.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/l10n/app_strings.dart) and updated [experience_strings.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/l10n/experience_strings.dart), [service_strings.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/l10n/service_strings.dart), [profile_screen.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/profile_screen.dart), and healthcare screens (`doctor_booking_screen.dart`, `doctor_directory_screen.dart`, `doctor_profile_screen.dart`, `merchant_healthcare_screen.dart`) to resolve `appLocaleOverrideProvider` immediately.
   - Translated full screen bodies (buttons, tabs, forms, dialogs, empty states) across customer and transport screens (`order_shopping_hub_screen.dart`, `customer_cart_screen.dart`, `platform_catalog_screen.dart`, `platform_cart_screen.dart`, `grocery_shopping_screen.dart`, `pharmacy_marketplace_screen.dart`, `checkout_review_screen.dart`, `customer_addresses_screen.dart`, `customer_address_form_screen.dart`, `order_history_screen.dart`, `categories_screen.dart`, `vertical_category_hub_screen.dart`, `local_listing_search_screen.dart`, `notifications_inbox_screen.dart`, `appointment_history_screen.dart`, `about_odsaathi_screen.dart`, `local_transport_screen.dart`, `transport_driver_workspace_screen.dart`, `billing_pdf_viewer_screen.dart`, `role_selection_screen.dart`).
4. **Mobile Admin Control Center Expansion:**
   - Upgraded [admin_portal_screen.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/admin_portal_screen.dart) with `OdSaathiWaveHeader`, 5-tab `NavigationBar`, instant EN/OR toggle, Switch Portal/Role, **Admin Profile**, and **Log out** confirmation dialog.
   - Added modular live API-backed tabs: [admin_overview_tab.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/admin_overview_tab.dart), [admin_approvals_tab.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/admin_approvals_tab.dart), [admin_claims_tab.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/admin_claims_tab.dart), [admin_moderation_tab.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/admin_moderation_tab.dart), and [admin_ops_audit_tab.dart](file:///d:/odsaathi-code/apps/mobile/lib/core/screens/admin_ops_audit_tab.dart).
5. **Verification:**
   - `flutter analyze` passed with `0` errors across all modified theme, l10n, customer, transport, and admin screen files.
   - `flutter build apk --debug --no-pub --flavor development --dart-define=API_BASE_URL=https://api.odsaathi.com --dart-define=FCM_TEST_OTP_ENABLED=true` succeeded and was installed via `adb install -r` on `emulator-5554`, `emulator-5556`, and `emulator-5558`.

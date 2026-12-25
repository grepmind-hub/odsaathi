# Phase 06 — Functional & Security Acceptance

## Backend, Financial & Security Verification

- **Go backend suite (`go test -count=1 ./...`)**: Passed across all packages (`cmd/api`, `internal/auth`, `internal/billing`, `internal/businessclaims`, `internal/codcash`, `internal/deliverydispatch`, `internal/devices`, `internal/discovery`, `internal/experience`, `internal/fcm`, `internal/financecompliance`, `internal/financialaccess`, `internal/financialledger`, `internal/healthcare`, `internal/merchantfinance`, `internal/moderation`, `internal/notifications`, `internal/operations`, `internal/payments`, `internal/payouts`, `internal/platformcatalog`, `internal/platformcommerce`, `internal/platformfulfillment`, `internal/qafixtures`, `internal/qaotpinbox`, `internal/riderearnings`, `internal/stage3ops`, `internal/stagingenrollment`, `internal/transport`, `pkg/config`, `tests`).
- **Financial & statutory controls**: Billing, GST/TCS/TDS withholding (`stage3ops`), financial access maker-checker, ledger immutability, payment provider fail-closed guards, and payout provider guards all passed uncached unit tests.

## Live API, Database & Container Security

| Check | Result |
| --- | --- |
| `GET https://api.odsaathi.com/healthz` | `HTTP 200` |
| `GET https://api.odsaathi.com/api/v1/categories` | `HTTP 200` |
| `GET https://api.odsaathi.com/api/v1/catalog/locations` | `HTTP 200` |
| `GET https://api.odsaathi.com/api/v1/merchant/businesses` (unauthenticated) | `HTTP 401` |
| `GET https://api.odsaathi.com/api/v1/admin/admins` (unauthenticated) | `HTTP 401` |
| `GET https://api.odsaathi.com/api/v1/events` (unauthenticated) | `HTTP 401` |
| `GET https://api.odsaathi.com/api/v1/orders/.../payment` (unauthenticated) | `HTTP 401` |
| `POST https://api.odsaathi.com/api/v1/payments/webhooks/razorpay` (`PAYMENT_PROVIDER=disabled`) | `HTTP 503` (fail-closed) |
| Container port isolation (`odsaathi-postgres`, `odsaathi-minio`, `odsaathi-api`) | No host ports bound |
| Runtime env & log hygiene (`odsaathi-api`) | `DB_USER=odsaathi_app`; no secrets or `error`/`fatal`/`panic` log entries |
| Clean DB state (`odsaathi`) | `users=0`, `businesses=0`, `customer_orders=0`, `financial_journals=0`, `categories=28` |
| DB least privilege (`odsaathi_app`) | `CREATE TABLE` denied |

## Web Portals & Mobile Verification

- **Customer, Merchant & Admin Web**:
  - Production Docker builds succeeded (`customer` rebuilt after Odia brand fixes with TypeScript + Next.js production build).
  - Live public HTTPS checks: `https://odsaathi.com/customer/` (`HTTP 200`), `https://abashyaka.com/` (`HTTP 301`), `https://api.odsaathi.com/healthz` (`HTTP 200`), `https://merchant.odsaathi.com/` (`HTTP 200`), and `https://admin.odsaathi.com/admin/login` (`HTTP 200`).
- **Mobile (`apps/mobile`)**:
  - `flutter analyze --no-pub`: 0 errors (89 pre-existing informational lints).
  - `flutter test --no-pub`: 251 tests passed in full run, plus `test/auth_onboarding_test.dart` (5/5 passed) after updating the splash heritage assertion to `assets/illustrations/odisha_heritage_3d.webp`.
  - Development debug APK (`com.odsaathi.app.dev`) built and installed on `emulator-5554`, `emulator-5556`, and `emulator-5558`.

## Pending External/Operational Items

- External provider approvals/credentials for **Fast2SMS DLT** and **Razorpay** (plus migration `118` when enabling Razorpay in PostgreSQL).
- Operational data provisioning (legal profile, HSN/SAC tax schedules, locality activation, and initial administrator) and production Android signing certificate.

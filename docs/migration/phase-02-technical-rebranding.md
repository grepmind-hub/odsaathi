# Phase 02 — Technical Rebranding

## OdSaathi identifiers

| Component | Source configuration |
| --- | --- |
| Product and application | OdSaathi |
| Flutter package | `odsaathi_mobile` |
| Android | `com.odsaathi.app` and `com.odsaathi.app.dev` |
| Go module and JWT issuer | `odsaathi/backend` and `odsaathi` |
| Database and application login | `odsaathi` and `odsaathi_app` |
| Compose | `odsaathi`, `odsaathi-staging`, `odsaathi-test` |
| Object storage | `odsaathi-media` and `odsaathi-private-billing` |
| Synthetic providers | `odsaathi_sandbox` and `odsaathi_qa_payout` |
| New references | `ODS-` for commerce orders and `ODS-SVC-` for service requests |
| Proposed public endpoints | `odsaathi.com`, `api.odsaathi.com`, `admin.odsaathi.com`, `merchant.odsaathi.com` |

The active mobile, launcher, splash and portal assets use the OdSaathi route-loop mark. Category artwork remains available. ABASHYAKA remains the registered legal business, including statutory document issuer details and registered compliance records.

The existing migration chain and its role-dependent security definitions were preserved. The production configuration names the connection login `odsaathi_app`. The inherited `abashyaka_api` role qualifies historical migration grants and is retained as a `NOLOGIN` compatibility role in the deployment configuration. Phase 03 must validate the fresh runtime role grants and the permitted migration set before using the database in any shared environment.

Migration 117 adds the new synthetic provider identifiers without rewriting historical records. Existing stored order references remain intact. The JWT issuer is OdSaathi, so clients with old Abashyaka tokens must sign in again.

The hostnames and Android IDs are configured in source. External domain changes, package registration, Firebase client files and signing credentials are handled in later phases. The deployment configuration was not applied to the original stack.

## Verification

- `go test ./...` passed without shared PostgreSQL integration credentials. The JWT test suite verifies the new issuer and rejects tokens with the previous issuer.
- All three web applications passed TypeScript checks and production builds using their lockfiles.
- Flutter analysis reported zero errors and 89 warnings or informational findings. All 252 Flutter tests passed, including the updated splash test and merchant order display coverage for both reference formats.
- Migrations 001–117 replayed in isolated PostGIS. The refund default was verified as `odsaathi_sandbox`, and all 116 inherited SQL files matched the Phase 01 hashes.
- Compose passed structural validation for the application, local, staging and test configurations. The Flutter asset reference audit found no missing literal paths. The redacted secret scan found no leaks.
- The development debug APK built without Firebase credentials. Android package inspection reported `com.odsaathi.app.dev` and the launcher label `OdSaathi`. Its SHA-256 was `5669eeeab86397af19f1fcaf93106f5e326da829a39b0fabcf697feda74d4431`. The APK was not installed and the production flavor was not built.

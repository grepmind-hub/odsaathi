# Phase 01 — Clean Repository Foundation

The OdSaathi source foundation was assembled from Abashyaka Dev 16 (`6e1c998`) and the four additional Dev 17 finance commits ending at `6344120`. The source bundle and the original checkout are documented in the [Phase 00 inventory](phase-00-source-inventory.md).

## Imported source

- `apps/mobile`, `apps/customer-web`, `apps/merchant-web` and `apps/admin-web` carry application source, dependency manifests, lockfiles, reusable assets and existing tests.
- `backend` and `api/openapi.yaml` carry the Go services, database migration chain, tests and API contract. The combined API uses one beneficiary-list route with the existing finance authorization, masked account data, pending-first queue and verification metadata.
- Docker Compose, deployment tooling, build configuration, CI and security workflows were copied for review. Legacy deployment and image-publishing workflows are stored with the `.disabled` suffix until release configuration is approved.
- The source export excludes the old Git history, historical QA reports and transactions, generated caches, old APKs, and the source Firebase configuration. Build-referenced Abashyaka assets and technical identifiers remain in place pending Phase 02 and the approved brand assets. Unused launcher concepts were excluded.

## Database migration order

| New version | Dev 17 change |
| --- | --- |
| 113 | Product HSN and service SAC classification |
| 114 | Collections scheduling |
| 115 | Customer payment evidence access, with the original isolated-QA guard |
| 116 | Synthetic payment provider compatibility |

Versions 001–112 come from Dev 16. An isolated PostGIS replay of 001–116 passed using the checked-in replay manifest and disposable test prerequisites. Phase 03 owns the fresh runtime database and approved bootstrap. Migration 115's QA guard requires review before selecting any shared-environment migration path.

## Verification

- Go `go test ./...` passed without a shared database configured. Database-backed functional acceptance remains pending.
- Flutter analysis completed with 89 warnings and informational findings and zero analyzer errors. All 252 Flutter tests passed.
- Customer, Merchant and Admin Web each passed locked dependency installation, TypeScript checks and a production build.
- All five migration replay tool tests passed, and the isolated replay completed through version 116.
- Redacted Gitleaks scanning found no leaks. All four main Compose configurations passed structural validation without loading environment values or starting services.

Firebase credentials, Android builds with the OdSaathi identity, runtime acceptance and deployment are later-phase work.

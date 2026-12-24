# OdSaathi deployment configuration

The Compose project is `odsaathi`. The configuration describes the API, PostgreSQL, MinIO, customer web, Admin and Merchant portals, Nginx and the optional Cloudflare tunnel. Keep deployment environment files, Firebase credentials and the tunnel token under the restricted `/opt/odsaathi/secrets` directory outside Git.

Validate the configuration without loading credentials or starting services:

```sh
docker compose -f deploy/odsaathi/compose.yaml config --no-interpolate --no-env-resolution --quiet
```

The application login is `odsaathi_app`. Object buckets are `odsaathi-media` and `odsaathi-private-billing`, with separate policies. The proposed hosts are `odsaathi.com`, `api.odsaathi.com`, `admin.odsaathi.com`, and `merchant.odsaathi.com`.

The QA base configuration has no public tunnel service. See the [Phase 05 integration record](../../docs/migration/phase-05-external-integrations.md) for the Firebase and production overlays, configuration checks, and provider prerequisites.

The schema-dump and replay helpers in this directory originated in the Abashyaka deployment. Their historical schema artifact and release paths are retained as reference. The current isolated migration replay lives in [scripts/qa/migration-replay-091](../../scripts/qa/migration-replay-091/README.md). Phase 03 defines the fresh runtime database bootstrap, role grants and approved reference data. Shared deployment, tunnel and external provider activation require their respective later phases.

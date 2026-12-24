# OdSaathi migration source inventory

## Source baseline

The preserved source is `D:\abashyaka-hub`. The new `D:\odsaathi-code` workspace has a separate Git repository initialized on `main`.

| Source | Commit | Evidence |
| --- | --- | --- |
| `abashyaka-dev-16-production` | `6e1c998e677659ed0c72f68cdec7ca8cc3f95282` | Checked-out tip, matching the local tracking ref. Includes customer web work and Merchant and Rider mobile workflows. |
| `abashyaka-dev-17-operations-finance` | `634412026f14b2839976f7ce9e9738f376200cfc` | Local branch with customer payment evidence, provider compatibility, tax classification, collections and reporting work. |
| Common ancestor | `b61eb03eaf75f5c152428e34890b0b02b9274e9d` | The production branch has 50 exclusive commits and the operations-and-finance branch has four. |

The Dev 16 tip is the latest committed local branch tip by committer date. The running API did not expose a revision label, so its exact deployed commit is unverified. The private WSL recovery bundle at `/home/grepmind/odsaathi-phase-00/abashyaka-source.bundle` preserves source refs outside both repositories. `git bundle verify` and SHA-256 verification passed, and the bundle lists both tips above.

Use Dev 16 as the proposed integration base. Review the four finance commits alongside the Dev 16 changes before exporting a single source snapshot. Both lines changed checkout, billing, admin accounting, catalog and order views. Both assigned different migrations to versions 109–112. Reconcile migration order and dependencies, update replay manifests, and validate a fresh replay before accepting the combined chain. The source working tree has a modified Merchant Web TypeScript cache and untracked `test-results/`.

## Source selection

| Paths | Migration treatment |
| --- | --- |
| `apps/mobile`, `apps/customer-web`, `apps/merchant-web`, `apps/admin-web` | Carry application source, manifests and lockfiles, tests, translations and reusable assets. Exclude build outputs and caches. Replace the committed development Firebase configuration with OdSaathi configuration when available. |
| `backend`, `api/openapi.yaml` | Carry Go modules, command entry points, services, tests and API contract. Preserve authentication, authorization, statutory finance, settlement, delivery, doctor and transport behavior. Reconcile both migration lines before a fresh replay. |
| `backend/migrations` | Review each migration and seed for required reference data, schema dependencies and QA writes. Keep role and category bootstrap independent of synthetic accounts, transaction fixtures and deployment-specific configuration. |
| `docker-compose*.yml`, `deploy/abashyaka`, `deploy/backup`, `deploy/monitoring`, `infrastructure/docker` | Review build contexts, environment templates, health checks, migration runners and runtime dependencies. Preserve working paths through initial integration. Assign new deployment resources before starting OdSaathi. |
| `.github/workflows`, `Makefile`, `scripts/qa`, `scripts/backup`, `load-test`, `load-tests` | Carry build, test, replay, backup and load-validation tooling as needed. Review workflow targets and deployment credentials before enabling remote CI. Keep test data isolated. |
| `docs/build`, `docs/design`, `docs/deployment`, `docs/operations`, `README.md`, `AGENTS.md`, `LICENSE` | Carry applicable build, design, operations and architecture guidance with updated paths. Preserve licence notices and the registered legal name ABASHYAKA. |
| `dist`, `reports`, `test-results`, generated files, archived phase reports and one-off QA artifacts | Exclude from the active repository. Keep deployment credentials, signing keys and original dataset backups outside Git. |

## Recovery inventory

The existing Compose project `abashyaka` runs in the local Ubuntu WSL distribution. Its project directory is `/mnt/d/abashyaka-hub/deploy/abashyaka`. PostgreSQL uses `abashyaka_postgres` and MinIO uses `abashyaka_minio`.

The Phase 00 backup at `/opt/abashyaka/odsaathi-phase-00/data/20261224T103521Z` contains a PostgreSQL dump, PostgreSQL globals, a MinIO archive and a manifest. All four files passed SHA-256 verification. `pg_restore -l` opened the dump and `tar -tzf` read the MinIO archive. This restricted plaintext set is outside the scheduled backup directory and its retention cycle. The media archive was taken while MinIO was running. Archive checks establish readability. An isolated restore rehearsal is pending.

MinIO is outside the Phase 00 completion criteria. The previously captured media archive remains in the restricted backup set.

The verified PostgreSQL recovery set is at `/opt/abashyaka/odsaathi-phase-00/postgresql-encrypted/20261224T103521Z`. It contains `abashyaka.dump.age`, `postgres_globals.sql.age` and `SHA256SUMS`. The dedicated age identity is stored separately in the root-only directory `/root/.config/age/odsaathi-phase-00` with file mode `0600`. Both encrypted artifacts passed SHA-256 verification. Both decrypted streams matched their original SHA-256 checksums, and `pg_restore -l` read the decrypted PostgreSQL dump. A full database restore was not performed. The recovery set and key are both on the local WSL host.

Phase 00 is complete. Wait for user confirmation before starting Phase 01.

The Git source, running containers and backup set were inspected in place. The application source import, database bootstrap, hosted GitHub repository and deployment are pending.

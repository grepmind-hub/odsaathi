# OdSaathi migration preparation

Use `D:\abashyaka-hub` as the preserved source and `D:\odsaathi-code` as the destination. The table records the scope shown in the migration screenshot. The [source inventory](docs/migration/phase-00-source-inventory.md) records the branch and backup findings.

| Component | Migration decision |
| --- | --- |
| Flutter application source | Migrate. |
| Go backend source | Migrate. |
| Customer Web source | Migrate. |
| Merchant Web source | Migrate. |
| Admin Web source | Migrate. |
| Database schema and migrations | Migrate and validate against a fresh database. |
| Authentication and RBAC | Migrate. |
| GST, TCS, TDS and billing engines | Migrate. |
| Payment and settlement architecture | Migrate. |
| Delivery and rider management | Migrate. |
| Doctor and transport modules | Migrate. |
| Product and service category engine | Migrate. |
| Existing reusable category images | Migrate. |
| Automated tests | Migrate with the features they cover. |
| Docker and deployment configuration | Clean and migrate. |
| GitHub CI/CD workflows | Review and migrate. |
| Relevant technical documentation | Update and migrate. |
| Old Abashyaka brand assets | Exclude from active applications. |
| Historical QA orders | Exclude. |
| Synthetic customer and merchant records | Exclude from the migrated dataset. Keep test fixtures isolated. |
| Historical QA invoices and settlements | Exclude. |
| Old APK files | Exclude. |
| Build artifacts and caches | Exclude. |
| Temporary development scripts | Review and carry only scripts with a current build, test or operations purpose. |
| Old phase-wise QA reports | Retain in the original repository. |
| Old Git history and branches | Retain in the original repository. |
| Existing secrets and credentials | Inventory requirements and provision approved values outside Git. |

## Preparation checklist

- [x] Use `ODS-` for newly generated OdSaathi order references. Existing references remain readable. Include both formats in runtime acceptance.
- [x] Reconcile Dev 16 and Dev 17 for the source baseline. The Dev 17 SQL changes follow the Dev 16 chain as migrations 113–116.
- [x] Verify an encrypted recovery copy of the original PostgreSQL database and roles. MinIO backup is outside the Phase 00 completion criteria. See the [Phase 00 recovery inventory](docs/migration/phase-00-source-inventory.md#recovery-inventory).
- [x] Import the reviewed files into the clean repository with their dependency manifests, lockfiles and applicable licences.
- [x] Apply OdSaathi technical and product identifiers in source. Preserve ABASHYAKA in statutory issuer and legal identity fields. Verify external registrations during integration and acceptance.
- [x] Replay migrations on an isolated fresh database. Check reference data, permissions, finance controls and the absence of imported QA transactions. See the [Phase 03 validation record](docs/migration/phase-03-fresh-database.md).
- [ ] Provision approved legal profile details, HSN/SAC and tax schedules, coverage activation, and the initial administrator from their approved sources.
- [ ] Build and test the Flutter app, Go backend and all three web apps. Record any runtime acceptance still pending before publishing the baseline.

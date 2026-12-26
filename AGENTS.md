# OdSaathi workspace instructions

## Workspace and scope

- Work in `D:\odsaathi-code`. Treat `D:\abashyaka-hub` as the preserved migration source.
- Follow the component decisions in [PREPARE.md](PREPARE.md) and check the [source inventory](docs/migration/phase-00-source-inventory.md) before selecting source commits or modifying migrations.
- Track active UI/UX and Light/Dark theme progress in [Phase 08 UI/UX Tracking](docs/migration/phase-08-ui-ux-tracking.md).
- Always preserve Light & Dark mode compatibility across Mobile (`context.odsaathi`), Customer Web, Merchant Web, and Admin Web (`odsaathi_theme` + `html.dark`).
- Keep Flutter, Go, Customer Web, Merchant Web and Admin Web buildable through their normal entry points. Preserve dependency paths, manifests and lockfiles during source import.
- Use OdSaathi for product and technical identifiers. Preserve ABASHYAKA wherever it identifies the registered legal business, including GST and TCS registrations, bank account records, statutory invoice issuer details, payment gateway KYC, DLT entity registration and legal agreements. Review these fields individually when replacing brand references.

## Implementation

- Preserve API contracts, server-side authorization and ownership checks, billing and statutory calculations, settlement controls, and operational workflows during migration.
- Keep database changes versioned. Reconcile overlapping migration numbers and update replay manifests together with the SQL. Validate the full chain on an isolated PostgreSQL database with the required extensions.
- Review seed data for its purpose. Bootstrap approved reference data and configuration. Keep synthetic identities, orders, invoices and settlements in isolated test fixtures.
- Track safe configuration templates. Provision environment credentials, Firebase configuration and signing material outside Git. Review CI/CD and deployment destinations before enabling workflows.
- Keep applicable third-party licence and copyright notices with migrated material.

## Verification and release

- Run the relevant existing builds, tests and static checks for the changed components. Record the commands, outcomes and any checks that remain pending.
- Verify that the candidate source excludes credentials, generated outputs, historical QA records and archived development artifacts before publishing to `grepmind-hub/odsaathi`.
- Treat deployment cutover as a separate operation. Confirm the recovery backup and target configuration before making authorized changes to a running environment.

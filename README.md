# OdSaathi

OdSaathi is a marketplace for local commerce, delivery, appointments and transport. ABASHYAKA is the registered legal business name.

The source foundation includes the Flutter app, the Go API, and the customer, merchant and admin web portals. See [PREPARE.md](PREPARE.md) for migration scope and the [Phase 01 record](docs/migration/phase-01-foundation.md) for source, build and validation details.

Validate the database migration chain against an empty database before publishing the release baseline. Keep synthetic transaction data in isolated test fixtures and provision environment credentials through the relevant secret store.

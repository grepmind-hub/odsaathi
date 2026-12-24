# Phase 03 — Fresh Database & Bootstrap

## Isolated validation

The pinned migration chain 001–117 replayed in disposable PostgreSQL with PostGIS. A second database named `odsaathi` was created inside that isolated PostgreSQL instance. It received the replayed schema, including constraints, triggers, object ownership and grants. The replay audit schema and fixture records remained in the replay database. The instance had an internal Docker network, temporary storage, no host database port, and no live volumes.

Only the following checked-in reference data was copied into the fresh database.

| Reference data | Rows |
| --- | ---: |
| Directory categories | 28 |
| Product catalog categories | 2 |
| Service categories | 24 |
| Specializations | 15 |
| Transport vehicle categories | 12 |
| Districts | 2 |
| Locality definitions | 5 |
| Rider document requirements | 3 |
| Search aliases | 37 |
| Recommendation settings | 1 |
| Transport policy | 1 |
| System ledger accounts | 23 |
| Finance feature configuration | 1 |

The replay-only Fashion prerequisite was given the public name `Fashion` from the checked-in category taxonomy. Locality definitions were retained with service activation, delivery and customer registration disabled. Transport booking and all finance activation flags were off. A check across every application table confirmed that the reference tables were the only populated tables. Accounts, merchants, riders, orders, payments, invoices, journals, settlements, notifications and sessions were empty.

## Permission and approval checks

- The `odsaathi_app` login authenticated over TCP inside the disposable container. Its role could read category data, insert an ordinary customer row in a rolled-back transaction, and read the permitted COD projection columns.
- Direct COD projection writes, reading its source collection identifier, deleting financial journals and enabling real-money payments through the runtime SQL login were denied. The login had no schema creation, database creation, role administration, row-security bypass or membership in either restricted accounting writer role.
- First-administrator assignment and legal profile and tax-rule maker-checker constraints were exercised inside a rolled-back transaction. The legal identity in the test was **ABASHYAKA**, and OdSaathi was its trade name. The checks left zero users, legal profiles, tax rows or sessions behind.
- No approved production legal-profile details, HSN/SAC and tax schedules, locality activation sign-off or administrator assignment were provided in a source usable by this validation. Provision these from the approved records before operational acceptance. The test values and disposable administrator are excluded from bootstrap data.

## Reproduce

Prepare the disposable PostGIS container using the [pinned replay instructions](../../scripts/qa/migration-replay-091/README.md). Then run both commands from the repository root with that container's name.

```bash
python3 -B scripts/qa/replay_migrations_091_qa.py --container "$QA_CONTAINER"
python3 -B scripts/qa/validate_fresh_odsaathi.py --container "$QA_CONTAINER"
```

The validator checks the container isolation and current replay receipt before creating the database. Validation consumes a fresh disposable replay instance. Migration 115 retains its isolated-QA scope. This process does not produce a shared-environment release artifact or approve use of that migration in a shared database.

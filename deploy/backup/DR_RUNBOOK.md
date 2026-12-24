# Abashyaka Disaster Recovery Runbook (Phase 9B.4)

Scope: development today, production pattern at 9B.8. Approvals: destructive
actions (DB restore over live data, key rotation, retention --apply on the
last copies) require founder approval. Never print secrets in incidents.

## Contents and recovery points (what a set contains)

`postgres_globals.sql`, `abashyaka.dump`, `minio_data.tar.gz` (all buckets incl.
private billing PDFs), `manifest.json` (migration marker, image digests,
encryption mode, plaintext hashes when encrypted), `config/` (compose+nginx),
`SHA256SUMS`. NOT in sets: secrets (see below), Docker images (rebuildable /
retained locally), host OS.

**Secrets process (separate, offline):** `/opt/abashyaka/secrets/deployment.env`
values + JWT/MinIO/DB credentials live in the founder password manager.
age private key: offline only (password manager + sealed offline copy).
Losing both copies = encrypted sets unrecoverable (plaintext sets still usable).

## Decision guide: rollback vs restore

- **App-only failure (bad deploy/config):** image-level rollback — redeploy previous
  image digests (recorded in manifest `images`), no DB touch. Minutes.
- **Data corruption/deletion:** DB restore from latest verified set (+ object
  restore if media affected). RPO = set age (daily dumps; PITR at 9B.8 managed PG).
- **Host loss:** provision new host → pull repo at recorded commit → restore
  secrets from password manager → restore latest set (offsite copy preferred) → verify.

## Scenario procedures

### 1. Application container failure
`docker compose ps` → logs → recreate the single service (`up -d <svc>`) with the
manifest-recorded image. If bad image: pin previous digest. Verify /healthz + smoke.

### 2. PostgreSQL failure (container/volume intact)
Restart service; check `pg_isready`, connections, slow queries. WAL/dump restore
only if data is actually lost/corrupt (scenario 4).

### 3. MinIO failure
Restart; verify bucket listing + one media fetch + one invoice PDF download
(owner-authorized). If volume lost: stop minio, restore tarball into volume
(**server stopped during copy** — rehearsal lesson), start, verify.

### 4. Accidental database deletion / corruption
Founder approval → stop api writers → restore latest verified set:
`pg_restore --no-owner --no-privileges` into a scratch DB first, run verification
(counts, journal balance, FK orphans), then swap (rename DBs) — never restore
blindly over the only copy. Re-grant app role after restore.

### 5. Host disk failure
New host (cloud snapshot/volume attach if provider-managed) → scenario 6.

### 6. Complete server loss
New host → clone repo (`abashyaka-hub/abashyaka-hub`, branch at manifest commit
family) → install secrets from password manager → deploy compose stack →
restore latest set (offsite R2/S3 download + age decrypt offline if encrypted) →
verification checklist below → DNS/tunnel re-point (Cloudflare routes unchanged
if tunnel token re-issued on new host; founder dashboard step).

### 7. Corrupted backup set
`sha256sum -c SHA256SUMS` fails → quarantine set (never delete evidence), fall
back to previous set, investigate cause (disk vs upload). Encrypted sets:
decrypt failure with correct key = tamper/corruption — treat as corrupt.

### 8. Lost encryption key
If age private key lost: encrypted sets are unrecoverable. Fall back to last
plaintext set / offsite plaintext-age sets are paired — maintain at least one
recoverable path: during transition keep one plaintext local set until two
consecutive encrypted offsite sets verified. New key ceremony → new recipient.

### 9. Cloud provider outage (offsite storage unreachable)
Local sets continue (daily timer unaffected). Uploads queue/retry next run
(offsite adapter retries + idempotent skips). No restore action needed unless
local host also lost — then wait out provider or restore from local copy if host survives.

## Recovery verification checklist (every restore)

1. `sha256sum -c` clean; manifest migration marker matches bundled dumps.
2. DB: businesses/users/products/orders counts sane; FK orphan checks 0;
   journal balance (debits=credits per journal+currency) 0 unbalanced.
3. MinIO: bucket list + invoice PDF owner-download 200 / stranger 403.
4. App: /healthz, categories, customer/merchant/admin entry pages 200.
5. Gates: all seven financial flags disabled in restored api env.
6. `/metrics`: `backup_age_seconds` reflecting the set just restored/created.

## Rehearsal cadence

Full isolated rehearsal (9B.4 pattern) after any backup-engine change and at
least quarterly; record durations (RTO evidence) in the phase register.

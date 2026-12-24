# PITR restore template (self-managed fallback; managed PG uses provider console/API)

Prerequisites: base backup (pg_dump -Fc or pg_basebackup) taken BEFORE the
target recovery time, WAL archive covering base-backup-end .. target time,
PostgreSQL version matching the source major version.

1. Stop the target cluster; provision an empty data dir / fresh volume.
2. Restore the base backup:
   - pg_dump -Fc path: `pg_restore -d <db> abashyaka.dump` into a scratch DB,
     then replay WAL from a restored data directory is NOT possible from a
     plain dump — PITR requires a physical base backup (pg_basebackup).
     If only logical dumps exist, recovery granularity is dump-time (RPO = daily).
3. Physical path: `pg_basebackup -D <datadir> -Ft -z -X stream`, unpack,
   set `restore_command = 'cp <wal-archive>/%f %p'` and
   `recovery_target_time = '<target timestamp>'`, create `recovery.signal`,
   start PostgreSQL; it replays to the target and promotes automatically.
4. Verify: row counts, migration markers (price_alerts), journal balance;
   capture `pg_last_wal_replay_lsn()` and replay lag from the incident window.
5. Re-point the application (connection string / DNS), run smoke checks,
   then resume WAL archiving from the NEW timeline (archive rename guard
   in archive_command prevents collisions).

Managed-PostgreSQL equivalent (recommended, D1): provider PITR restore to a
new instance at timestamp T, swap connection string, verify as above.
Measured evidence at 9B.8 rehearsal replaces these templates with timings.

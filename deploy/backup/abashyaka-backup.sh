#!/usr/bin/env bash
# Abashyaka backup engine (Phase 9B.4). Canonical install location on the
# host: /opt/abashyaka/scripts/abashyaka-backup.sh (systemd timer driven).
# This repo copy is the versioned source; copy over the host file to deploy.
#
# Env knobs:
#   BACKUP_ROOT          default /opt/abashyaka/backups
#   STATUS_DIR           default /opt/abashyaka/backup-status
#   RETENTION_DAYS       default 7 (flat local prune; GFS policy in
#                        deploy/backup/retention.py supersedes at 9B.8)
#   LOCK_FILE            default /tmp/abashyaka-backup.lock
#   BACKUP_AGE_RECIPIENT age1... public recipient; when set, artifacts are
#                        encrypted with age (X25519, authenticated) before
#                        the set is published. Unset = plaintext local set
#                        (0600 files). The private key NEVER lives here.
#   BACKUP_CONFIG_FILES  space-separated files copied into config/ in the set
#                        (deployment compose/nginx; never secrets).
set -euo pipefail

BACKUP_ROOT="${BACKUP_ROOT:-/opt/abashyaka/backups}"
STATUS_DIR="${STATUS_DIR:-/opt/abashyaka/backup-status}"
RETENTION_DAYS="${RETENTION_DAYS:-7}"
LOCK_FILE="${LOCK_FILE:-/tmp/abashyaka-backup.lock}"
TS="$(date -u +%Y%m%dT%H%M%SZ)"
TMP_DEST="${BACKUP_ROOT}/.${TS}.tmp"
DEST="${BACKUP_ROOT}/${TS}"

mkdir -p "${BACKUP_ROOT}"
exec 9>"${LOCK_FILE}"
flock -n 9 || { echo "Backup already running"; exit 1; }

cleanup() {
    rm -rf "${TMP_DEST}"
}
trap cleanup EXIT

mkdir -p "${TMP_DEST}"
chmod 700 "${TMP_DEST}"

docker exec abashyaka-postgres pg_dumpall -U postgres --globals-only > "${TMP_DEST}/postgres_globals.sql"
docker exec abashyaka-postgres pg_dump -U postgres -Fc abashyaka > "${TMP_DEST}/abashyaka.dump"
docker cp abashyaka-minio:/data "${TMP_DEST}/minio_data"
tar -czf "${TMP_DEST}/minio_data.tar.gz" -C "${TMP_DEST}" minio_data
rm -rf "${TMP_DEST}/minio_data"

# Deployment configuration snapshot (non-secret files only, e.g. compose+nginx).
if [ -n "${BACKUP_CONFIG_FILES:-}" ]; then
    mkdir -p "${TMP_DEST}/config"
    for f in ${BACKUP_CONFIG_FILES}; do
        [ -f "$f" ] && cp "$f" "${TMP_DEST}/config/$(basename "$f")"
    done
fi

# Migration marker: price_alerts exists only from migration 107 onward.
MIGRATION="$(docker exec abashyaka-postgres psql -U postgres -d abashyaka -Atc "SELECT to_regclass('public.price_alerts') IS NOT NULL" 2>/dev/null | grep -q t && echo 107 || echo unknown)"

# Running image references (for image-level rollback correlation).
IMAGES="$(docker inspect --format '{{.Name}}={{.Image}}' abashyaka-api abashyaka-postgres abashyaka-minio 2>/dev/null | tr '\n' ';' || true)"

ENCRYPTION="none-local-plaintext"
if [ -n "${BACKUP_AGE_RECIPIENT:-}" ]; then
    command -v age >/dev/null || { echo "BACKUP_AGE_RECIPIENT set but age is not installed"; exit 1; }
    PLAIN_SHA="$(cd "${TMP_DEST}" && sha256sum postgres_globals.sql abashyaka.dump minio_data.tar.gz | awk '{printf "%s:%s;", $2, $1}')"
    for f in postgres_globals.sql abashyaka.dump minio_data.tar.gz; do
        age -r "${BACKUP_AGE_RECIPIENT}" -o "${TMP_DEST}/${f}.age" "${TMP_DEST}/${f}"
        rm -f "${TMP_DEST}/${f}"
    done
    ENCRYPTION="age-X25519"
else
    PLAIN_SHA=""
fi

cat > "${TMP_DEST}/manifest.json" <<EOF
{"timestamp":"${TS}","migration":"${MIGRATION}","postgres_dump":"abashyaka.dump${BACKUP_AGE_RECIPIENT:+.age}","minio_archive":"minio_data.tar.gz${BACKUP_AGE_RECIPIENT:+.age}","encryption":"${ENCRYPTION}","plaintext_sha256":"${PLAIN_SHA}","images":"${IMAGES}"}
EOF

(cd "${TMP_DEST}" && find . -type f ! -name SHA256SUMS -printf '%P\n' | sort | xargs sha256sum > SHA256SUMS)
(cd "${TMP_DEST}" && sha256sum -c SHA256SUMS >/dev/null)
chmod 600 "${TMP_DEST}"/* 2>/dev/null || true
[ -d "${TMP_DEST}/config" ] && { chmod 700 "${TMP_DEST}/config"; chmod 600 "${TMP_DEST}/config"/* 2>/dev/null || true; }

mv "${TMP_DEST}" "${DEST}"

TOTAL_BYTES="$(du -sb "${DEST}" 2>/dev/null | awk '{print $1}')"
[ -n "${TOTAL_BYTES}" ] || TOTAL_BYTES=0
mkdir -p "${STATUS_DIR}"
chmod 755 "${STATUS_DIR}"
cat > "${STATUS_DIR}/.status.json.tmp" <<EOF
{"last_successful_backup":"${TS}","last_attempted_backup":"${TS}","backup_size_bytes":${TOTAL_BYTES},"postgres_status":"ok","minio_status":"ok","checksum_status":"SHA-256 verified","encryption_status":"${ENCRYPTION}","failure_category":"","offsite_status":"Pending destination approval"}
EOF
chmod 644 "${STATUS_DIR}/.status.json.tmp"
mv "${STATUS_DIR}/.status.json.tmp" "${STATUS_DIR}/status.json"

# Prune backups older than RETENTION_DAYS while always keeping the newest set.
COUNT="$(find "${BACKUP_ROOT}" -mindepth 1 -maxdepth 1 -type d ! -name '.*' | wc -l)"
if [ "${COUNT}" -gt 1 ]; then
    find "${BACKUP_ROOT}" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -mtime +"${RETENTION_DAYS}" -exec rm -rf {} +
fi

echo "Backup completed: ${DEST}"

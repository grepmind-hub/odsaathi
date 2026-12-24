# Abashyaka monitoring templates (Phase 9B.8 — do not deploy in dev)

Prepared in Phase 9B.2. The running application exposes Prometheus-format
metrics at `GET /metrics` (private callers only; not proxied by nginx).
These templates prepare the deferred cloud deployment only.

## Files
- `compose.monitoring.yaml` — optional `monitoring` compose profile
  (Prometheus, Alertmanager, Grafana, node-exporter, postgres-exporter).
  Merge into the production compose at 9B.8. Nothing is published except
  loopback-bound Prometheus (9090) and Grafana (3001) admin access.
- `prometheus/prometheus.yml` — scrape jobs: api:8080/metrics,
  node-exporter, postgres-exporter, prometheus self.
- `prometheus/rules/alerts.yml` — API down, 5xx rate, p95 latency, DB pool
  saturation, dispatch staleness, backup staleness, host CPU/mem/disk.
- `alertmanager/alertmanager.yml` — placeholder receiver (no paid services).
- `grafana/` — Prometheus datasource + file dashboard provisioning;
  `dashboards/api-overview.json` (API/DB/SSE/workers/backup/host panels).

## Restricted PostgreSQL monitoring user (create at 9B.8, production DB)
    CREATE ROLE monitoring_exporter LOGIN PASSWORD '<from secrets manager>';
    GRANT pg_monitor TO monitoring_exporter;
    -- pg_monitor reads pg_stat_* views only; no table data access.
Set `MONITORING_PG_DSN` in the production env file accordingly.

## Retention & storage (template defaults)
Prometheus TSDB: 15d / 20GB cap on its own volume. Alertmanager + Grafana
data on named volumes; back up Grafana provisioning + Prometheus TSDB with
host backups (9B.4/9B.8 decision: same-host vs separate monitoring host —
see PHASE9B_2_CLOUD_MONITORING_PLAN.md).

## Validation performed in 9B.2
YAML/JSON parsed; `promtool check config` + `check rules` and
`amtool check-config` run as one-off isolated containers (removed after).
Metric-series existence for postgres-exporter must be re-verified against
the pinned exporter version at deploy time.

## Security rules
- Never add Cloudflare routes for 9090/9093/3001/9100/9187.
- Grafana anonymous auth disabled, sign-up disabled, strong admin secret.
- /metrics stays private (handler rejects non-private callers; nginx 404s it).

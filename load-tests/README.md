# Abashyaka load tests (Phase 9B.2 preparation)

**Safety first:** these scripts target an *isolated* compose project only
(loopback ports, restored dev-backup dataset, delivery providers disabled,
all seven financial gates off). Never point `BASE_URL` at
`api.abashyaka.com` or the shared development deployment.

## Isolated stack (commands used in 9B.2)

```bash
# override: /tmp/opencode/loadtest-override.yaml (lt-* containers,
# pg 15433, minio 19002/03, nginx 18089; APP_ENV=test, SMS_PROVIDER=stub,
# QA OTP + FCM test OTP disabled)
docker compose -p abashyaka-loadtest \
  --env-file /opt/abashyaka/secrets/deployment.env \
  -f deploy/abashyaka/compose.yaml -f /tmp/opencode/loadtest-override.yaml \
  --profile api --profile portals --profile merchant --profile customer --profile gateway \
  up -d postgres minio admin merchant customer api nginx

# restore latest verified dev backup into the isolated DB, create app role:
docker exec lt-postgres psql -U postgres -c "CREATE DATABASE abashyaka_lt"
sudo cat /opt/abashyaka/backups/<latest>/abashyaka.dump \
  | docker exec -i lt-postgres pg_restore -U postgres -d abashyaka_lt \
      --no-owner --no-privileges --exit-on-error
# then CREATE ROLE abashyaka_api LOGIN PASSWORD '<DB_APP_PASSWORD>' + GRANTs
```

Teardown (isolated project only):
`docker compose -p abashyaka-loadtest ... down -v`

## Baseline run (executed in 9B.2)

```bash
docker run --rm --network host \
  -v "$PWD/load-tests:/scripts:ro" -v /tmp/opencode/lt-out:/out \
  -e BASE_URL=http://127.0.0.1:18089 -e LOAD_VUS=25 \
  grafana/k6:0.54.0 run --summary-export /out/baseline-summary.json /scripts/scenarios.js
```

Sample during the run: `docker stats` on lt-api/lt-postgres, and
`GET /metrics` inside lt-api (private endpoint) before/after.

## Progressive matrix (prepared, NOT executed without founder approval)

| VUs | Ramp | Hold | Est. duration | Abort thresholds |
|---:|---|---|---|---|
| 25 | 15s | 105s | ~2m10s | err>5% sustained 1m, p95>2s, PG conns>20/25, host mem>85% |
| 50 | 30s | 3m | ~4m | same |
| 100 | 30s | 3m | ~4m | same |
| 250 | 60s | 5m | ~7m | same |
| 500 | 60s | 5m | ~7m | same |
| 1000 | 90s | 5m | ~8m | same + stop if SSE/in-flight grows unbounded |
| 2000 | 120s | 5m | ~9m | same; expect pool/CPU knee — measure, don't chase |

Abort also on: any authorization-integrity failure (cross-user data),
any financial-record mutation outside quote/order-write fixtures,
disk >85%, or dev-stack container impact (shared host: watch
`abashyaka-api/postgres` stats throughout).

## Scenario inventory

Executed baseline: `read_mix` (home, search, suggestions, business
detail/products, categories, explore, nearby doctors, retail) with
0.2–1.0s think time.

Prepared, env-gated (`ALLOW_WRITES=true`, fixture tokens required):
`quoteWrite` (POST /api/v1/platform/orders/quote —
needs `CUSTOMER_ADDRESS_ID` + a platform `QUOTE_VARIANT_ID` from the
isolated dataset), `merchantOrdersRead`, `riderOffersRead`.
`SSE_VUS>0` enables `sseHold` (needs `MERCHANT_TOKEN` +
`MERCHANT_BUSINESS_ID`; SSE auth is session-bound, so mint via a real
isolated-stack login rather than forging claims).

Service-booking writes need a seeded service+slot fixture per business
(8B payload) — prepare fixtures before enabling.

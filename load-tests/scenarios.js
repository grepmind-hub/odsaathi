// Abashyaka Phase 9B.2 load-test scenarios.
//
// SAFETY: target ONLY an isolated stack (loopback port of a disposable
// compose project restored from a dev backup). Never point BASE_URL at
// api.abashyaka.com or the shared development deployment. See README.md.
//
// Baseline (executed in 9B.2): read_mix at 25 VU.
// Prepared but NOT executed by default: SSE hold, quote/order writes,
// merchant, rider, service booking (env-gated, see README).
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE = __ENV.BASE_URL || 'http://127.0.0.1:18089';
const HOST = { Host: 'api.abashyaka.com' };
const VUS = parseInt(__ENV.LOAD_VUS || '25', 10);
const SSE_VUS = parseInt(__ENV.SSE_VUS || '0', 10);

export const options = {
  scenarios: {
    read_mix: {
      executor: 'ramping-vus',
      exec: 'readMix',
      startVUs: 0,
      stages: [
        { duration: '15s', target: VUS },
        { duration: '105s', target: VUS },
        { duration: '10s', target: 0 },
      ],
      gracefulStop: '10s',
    },
    ...(SSE_VUS > 0
      ? {
          sse_hold: {
            executor: 'constant-vus',
            exec: 'sseHold',
            vus: SSE_VUS,
            duration: '90s',
          },
        }
      : {}),
  },
  thresholds: {
    http_req_failed: ['rate<0.05'],
    http_req_duration: ['p(95)<2000', 'p(99)<5000'],
  },
};

export function setup() {
  // Fixture discovery against the isolated dataset (read-only).
  const res = http.get(`${BASE}/api/v1/businesses?city=Jajpur&limit=5`, { headers: HOST });
  let bizId = '33a41b9a-38a1-423e-9e85-0413dde16cf6'; // Demo Fashion fallback (dev fixture)
  try {
    const body = JSON.parse(res.body);
    const list = Array.isArray(body) ? body : body.data || body.businesses || [];
    if (list.length && list[0].id) bizId = list[0].id;
  } catch (e) { /* keep fallback */ }
  return { bizId };
}

const QUERIES = ['elec', 'food', 'doctor', 'fashion', 'grocery', 'plumb', 'salon', 'hotel'];

export function readMix(data) {
  const biz = data.bizId;
  const q = QUERIES[Math.floor(Math.random() * QUERIES.length)];

  let r = http.get(`${BASE}/api/v1/experience/home?city=Jajpur`, { headers: HOST });
  check(r, { 'home 200': (x) => x.status === 200 });

  r = http.get(`${BASE}/api/v1/search?q=${q}&city=Jajpur`, { headers: HOST });
  check(r, { 'search 200': (x) => x.status === 200 });

  r = http.get(`${BASE}/api/v1/search/suggestions?q=${q}`, { headers: HOST });
  check(r, { 'suggestions 200': (x) => x.status === 200 });

  r = http.get(`${BASE}/api/v1/businesses/${biz}`, { headers: HOST });
  check(r, { 'business detail 200': (x) => x.status === 200 });

  r = http.get(`${BASE}/api/v1/businesses/${biz}/products`, { headers: HOST });
  check(r, { 'business products 200': (x) => x.status === 200 });

  r = http.get(`${BASE}/api/v1/categories`, { headers: HOST });
  check(r, { 'categories 200': (x) => x.status === 200 });

  r = http.get(`${BASE}/api/v1/experience/explore?city=Jajpur`, { headers: HOST });
  check(r, { 'explore 200': (x) => x.status === 200 });

  r = http.get(`${BASE}/api/v1/nearby/doctors?lat=20.85&lng=86.42`, { headers: HOST });
  check(r, { 'nearby doctors 200': (x) => x.status === 200 });

  r = http.get(`${BASE}/api/v1/retail/products?vertical=shops`, { headers: HOST });
  check(r, { 'retail products 200': (x) => x.status === 200 });

  sleep(0.2 + Math.random() * 0.8); // think time
}

// Prepared SSE hold (9B.2 baseline: SSE_VUS=0, not executed).
// Requires MERCHANT_TOKEN (session JWT for the fixture business owner)
// and MERCHANT_BUSINESS_ID. Each VU holds one stream for the scenario
// duration; capacity evidence = sse_active_connections on /metrics.
export function sseHold() {
  const token = __ENV.MERCHANT_TOKEN || '';
  const biz = __ENV.MERCHANT_BUSINESS_ID || '';
  const res = http.get(`${BASE}/api/v1/events?business_id=${biz}`, {
    headers: { ...HOST, Authorization: `Bearer ${token}` },
    timeout: '95s',
    responseType: 'text',
  });
  check(res, { 'sse opened 200': (x) => x.status === 200 });
}

// Prepared write scenarios (NOT executed in 9B.2 baseline).
// Enable only against a disposable isolated stack with ALLOW_WRITES=true
// and fixture env vars (see README for payloads): CUSTOMER_TOKEN,
// CUSTOMER_ADDRESS_ID, MERCHANT_TOKEN, RIDER_TOKEN.
const ALLOW_WRITES = __ENV.ALLOW_WRITES === 'true';

export function quoteWrite(data) {
  if (!ALLOW_WRITES) return;
  const payload = JSON.stringify({
    vertical: __ENV.QUOTE_VERTICAL || 'grocery',
    address_id: __ENV.CUSTOMER_ADDRESS_ID || '',
    items: [{ variant_id: __ENV.QUOTE_VARIANT_ID || '', quantity: 1 }],
  });
  const r = http.post(`${BASE}/api/v1/platform/orders/quote`, payload, {
    headers: { ...HOST, Authorization: `Bearer ${__ENV.CUSTOMER_TOKEN || ''}`, 'Content-Type': 'application/json' },
  });
  check(r, { 'quote responded (200|4xx fixture)': (x) => x.status !== 0 });
}

export function merchantOrdersRead() {
  if (!ALLOW_WRITES) return;
  const r = http.get(`${BASE}/api/v1/merchant/orders`, {
    headers: { ...HOST, Authorization: `Bearer ${__ENV.MERCHANT_TOKEN || ''}` },
  });
  check(r, { 'merchant orders responded': (x) => x.status === 200 });
}

export function riderOffersRead() {
  if (!ALLOW_WRITES) return;
  const r = http.get(`${BASE}/api/v1/rider/offers`, {
    headers: { ...HOST, Authorization: `Bearer ${__ENV.RIDER_TOKEN || ''}` },
  });
  check(r, { 'rider offers responded': (x) => x.status === 200 });
}

// Service booking write is intentionally not automated here: the 8B request
// payload requires a seeded service + slot fixture per business; prepare
// fixtures in the isolated dataset first (see README), then enable.

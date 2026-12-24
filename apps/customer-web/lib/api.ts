import axios, { AxiosInstance } from 'axios';

// Same-origin API routing through the Next.js rewrite (see next.config.js),
// mirroring merchant-web/admin-web: the browser only ever talks to
// /api/v1 on its own origin. Phase 9B.3: sessions are HttpOnly cookies set
// by the API — JS never sees tokens. `ab_signed_in` (presence-only marker)
// drives signed-in UI gates; mutating calls send the double-submit CSRF
// cookie value as X-CSRF-Token. The 401 interceptor silently refreshes via
// POST /auth/refresh (rotating cookie) and retries once.
const baseURL =
  typeof window !== 'undefined'
    ? '/api/v1'
    : (process.env.NEXT_PUBLIC_API_BASE_URL ?? 'http://api:8080/api/v1');

export const api: AxiosInstance = axios.create({
  baseURL,
  withCredentials: true,
  headers: {
    'Content-Type': 'application/json',
    Accept: 'application/json',
    'X-Abashyaka-Client': 'web',
  },
});

function cookieValue(name: string): string | null {
  if (typeof window === 'undefined') return null;
  const m = document.cookie.match(new RegExp('(?:^|; )' + name + '=([^;]*)'));
  return m ? decodeURIComponent(m[1]) : null;
}

export function getAccessToken(): string | null {
  return cookieValue('ab_signed_in') ? 'cookie-session' : null;
}

// Compat shims: the server cookie jar is the session store now.
export function setAuthToken(token?: string | null) {
  if (token === null) clearAuthToken();
}

export function clearAuthToken() {
  if (typeof window === 'undefined') return;
  void api.post('/auth/logout').catch(() => undefined);
}

api.interceptors.request.use((config) => {
  const method = (config.method ?? 'get').toLowerCase();
  if (method !== 'get' && method !== 'head' && typeof window !== 'undefined') {
    const csrf = cookieValue('ab_csrf');
    if (csrf) config.headers['X-CSRF-Token'] = csrf;
  }
  return config;
});

let refreshInFlight: Promise<boolean> | null = null;

api.interceptors.response.use(
  (response) => response,
  async (error) => {
    const original = error.config as
      | (typeof error.config & { _retried?: boolean })
      | undefined;
    if (
      typeof window === 'undefined' ||
      error.response?.status !== 401 ||
      !original ||
      original._retried ||
      original.url?.includes('/auth/')
    ) {
      return Promise.reject(error);
    }
    original._retried = true;
    refreshInFlight ??= axios
      .post(`${baseURL}/auth/refresh`, {}, {
        withCredentials: true,
        headers: {
          'Content-Type': 'application/json',
          'X-Abashyaka-Client': 'web',
          ...(cookieValue('ab_csrf') ? { 'X-CSRF-Token': cookieValue('ab_csrf') as string } : {}),
        },
      })
      .then(() => true)
      .catch(() => false)
      .finally(() => {
        refreshInFlight = null;
      });
    const ok = await refreshInFlight;
    if (!ok) return Promise.reject(error);
    return api(original);
  },
);

export function apiErrorMessage(err: unknown, fallback: string): string {
  const e = err as {
    response?: { data?: { error?: { message?: string }; message?: string } };
  };
  return e?.response?.data?.error?.message ?? e?.response?.data?.message ?? fallback;
}

/** Unwraps the standard `{data, meta}` envelope. */
export function envelopeData<T>(res: { data: { data: T } }): T {
  return res.data.data;
}

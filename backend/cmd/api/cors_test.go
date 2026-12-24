package main

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

func corsProbe(allowed []string, method, origin, reqMethod string) *httptest.ResponseRecorder {
	next := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
	})
	req := httptest.NewRequest(method, "/api/v1/categories", nil)
	if origin != "" {
		req.Header.Set("Origin", origin)
	}
	if reqMethod != "" {
		req.Header.Set("Access-Control-Request-Method", reqMethod)
	}
	rec := httptest.NewRecorder()
	corsMiddleware(allowed, next).ServeHTTP(rec, req)
	return rec
}

func TestCORSAllowsAllowlistedOrigin(t *testing.T) {
	rec := corsProbe([]string{"https://customer.abashyaka.com"}, http.MethodGet, "https://customer.abashyaka.com", "")
	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "https://customer.abashyaka.com" {
		t.Fatalf("allow-origin = %q, want echoed allowlisted origin", got)
	}
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want next handler 200", rec.Code)
	}
}

func TestCORSPreflightAllowlisted(t *testing.T) {
	rec := corsProbe([]string{"https://admin.abashyaka.com"}, http.MethodOptions, "https://admin.abashyaka.com", "POST")
	if rec.Code != http.StatusNoContent {
		t.Fatalf("preflight status = %d, want 204", rec.Code)
	}
	if got := rec.Header().Get("Access-Control-Allow-Methods"); got == "" {
		t.Fatal("preflight must set Access-Control-Allow-Methods")
	}
}

func TestCORSRejectsUnknownOriginSilently(t *testing.T) {
	rec := corsProbe([]string{"https://customer.abashyaka.com"}, http.MethodGet, "https://evil.example", "")
	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Fatalf("unknown origin must not be reflected, got %q", got)
	}
}

func TestCORSEmptyAllowlistEmitsNothing(t *testing.T) {
	rec := corsProbe(nil, http.MethodGet, "https://customer.abashyaka.com", "")
	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Fatalf("empty allowlist must emit no CORS headers, got %q", got)
	}
}

func TestCORSNoOriginPassthrough(t *testing.T) {
	rec := corsProbe([]string{"https://customer.abashyaka.com"}, http.MethodGet, "", "")
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200 passthrough", rec.Code)
	}
	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Fatalf("no Origin header must not produce CORS headers, got %q", got)
	}
}

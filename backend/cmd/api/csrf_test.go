package main

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"abashyaka/backend/internal/auth"
)

func csrfProbe(method, path string, cookies map[string]string, csrfHeader string) *httptest.ResponseRecorder {
	next := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(http.StatusOK) })
	req := httptest.NewRequest(method, path, nil)
	for name, val := range cookies {
		req.AddCookie(&http.Cookie{Name: name, Value: val})
	}
	if csrfHeader != "" {
		req.Header.Set(auth.CSRFHeader, csrfHeader)
	}
	rec := httptest.NewRecorder()
	csrfMiddleware(next).ServeHTTP(rec, req)
	return rec
}

func TestCSRFAllowsSafeMethodsAndBearerOnly(t *testing.T) {
	if rec := csrfProbe(http.MethodGet, "/api/v1/customer/orders", map[string]string{auth.SessionCookieName: "s"}, ""); rec.Code != 200 {
		t.Fatalf("GET must pass, got %d", rec.Code)
	}
	if rec := csrfProbe(http.MethodPost, "/api/v1/customer/orders", nil, ""); rec.Code != 200 {
		t.Fatalf("bearer-only (no cookies) must pass, got %d", rec.Code)
	}
	if rec := csrfProbe(http.MethodPost, "/api/v1/auth/otp/verify", map[string]string{auth.SessionCookieName: "s"}, ""); rec.Code != 200 {
		t.Fatalf("exempt entrypoint must pass, got %d", rec.Code)
	}
}

func TestCSRFBlocksCookiePostWithoutToken(t *testing.T) {
	cookies := map[string]string{auth.SessionCookieName: "s", auth.CSRFCookieName: "tok123"}
	if rec := csrfProbe(http.MethodPost, "/api/v1/customer/orders", cookies, ""); rec.Code != http.StatusForbidden {
		t.Fatalf("missing CSRF header must 403, got %d", rec.Code)
	}
	if rec := csrfProbe(http.MethodDelete, "/api/v1/customer/addresses/x", cookies, "wrong"); rec.Code != http.StatusForbidden {
		t.Fatalf("wrong CSRF token must 403, got %d", rec.Code)
	}
}

func TestCSRFAllowsMatchingToken(t *testing.T) {
	cookies := map[string]string{auth.SessionCookieName: "s", auth.CSRFCookieName: "tok123"}
	if rec := csrfProbe(http.MethodPost, "/api/v1/customer/orders", cookies, "tok123"); rec.Code != 200 {
		t.Fatalf("matching CSRF token must pass, got %d", rec.Code)
	}
}

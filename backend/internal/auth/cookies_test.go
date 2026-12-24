package auth

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"abashyaka/backend/pkg/config"
)

func TestAccessTokenFromRequestPrecedence(t *testing.T) {
	r := httptest.NewRequest(http.MethodGet, "/", nil)
	r.Header.Set("Authorization", "Bearer header-token")
	r.AddCookie(&http.Cookie{Name: SessionCookieName, Value: "cookie-token"})
	if got := AccessTokenFromRequest(r); got != "header-token" {
		t.Fatalf("bearer header must win, got %q", got)
	}
	r2 := httptest.NewRequest(http.MethodGet, "/", nil)
	r2.AddCookie(&http.Cookie{Name: SessionCookieName, Value: "cookie-token"})
	if got := AccessTokenFromRequest(r2); got != "cookie-token" {
		t.Fatalf("cookie fallback failed, got %q", got)
	}
	r3 := httptest.NewRequest(http.MethodGet, "/", nil)
	if got := AccessTokenFromRequest(r3); got != "" {
		t.Fatalf("no credentials must yield empty, got %q", got)
	}
}

func TestRefreshTokenFromRequestCookieFallback(t *testing.T) {
	r := httptest.NewRequest(http.MethodPost, "/api/v1/auth/refresh", nil)
	r.AddCookie(&http.Cookie{Name: RefreshCookieName, Value: "cookie-refresh"})
	if got := RefreshTokenFromRequest(r, ""); got != "cookie-refresh" {
		t.Fatalf("cookie refresh fallback failed, got %q", got)
	}
	if got := RefreshTokenFromRequest(r, "body-refresh"); got != "body-refresh" {
		t.Fatalf("body refresh must win, got %q", got)
	}
}

func TestSetSessionCookiesAttributes(t *testing.T) {
	svc := &Service{cfg: &config.Config{Env: "production", JWTAccessTTL: 15 * time.Minute, JWTRefreshTTL: 720 * time.Hour}}
	rec := httptest.NewRecorder()
	svc.SetSessionCookies(rec, "access-value", "refresh-value")
	cookies := rec.Result().Cookies()
	if len(cookies) != 4 {
		t.Fatalf("want 4 cookies, got %d", len(cookies))
	}
	byName := map[string]*http.Cookie{}
	for _, c := range cookies {
		byName[c.Name] = c
	}
	sess := byName[SessionCookieName]
	if sess == nil || !sess.HttpOnly || !sess.Secure || sess.Path != "/" || sess.Value != "access-value" {
		t.Fatalf("session cookie attrs wrong: %+v", sess)
	}
	ref := byName[RefreshCookieName]
	if ref == nil || !ref.HttpOnly || ref.Path != "/api/v1/auth" {
		t.Fatalf("refresh cookie attrs wrong: %+v", ref)
	}
	csrf := byName[CSRFCookieName]
	if csrf == nil || csrf.HttpOnly || csrf.Value == "" {
		t.Fatalf("csrf cookie must be JS-readable with a value: %+v", csrf)
	}
	// Local env drops Secure (http dev), production keeps it.
	svcLocal := &Service{cfg: &config.Config{Env: "local", JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour}}
	rec2 := httptest.NewRecorder()
	svcLocal.SetSessionCookies(rec2, "a", "r")
	for _, c := range rec2.Result().Cookies() {
		if c.Secure {
			t.Fatalf("local env must not set Secure cookies (%s)", c.Name)
		}
	}
	if !strings.Contains(rec2.Header().Get("Set-Cookie"), SessionCookieName) {
		t.Fatal("local cookies still set")
	}
}

func TestIsWebClientHeader(t *testing.T) {
	svc := &Service{}
	r := httptest.NewRequest(http.MethodPost, "/", nil)
	if svc.IsWebClient(r) {
		t.Fatal("no header must not be web client")
	}
	r.Header.Set(WebClientHeader, "web")
	if !svc.IsWebClient(r) {
		t.Fatal("web header must be detected")
	}
}

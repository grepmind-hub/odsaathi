package main

import (
	"crypto/subtle"
	"net/http"
	"strings"

	"abashyaka/backend/internal/auth"
)

// Phase 9B.3 CSRF defense for cookie-authenticated web sessions.
//
// Bearer-only clients (mobile/API) are unaffected: the check engages only
// when the ab_session cookie is present. Mutating requests must then present
// X-CSRF-Token matching the ab_csrf double-submit cookie. SameSite=Lax is
// the first layer; this is defense in depth for same-site subresource cases.
// Entry-point auth routes (no session cookie can exist yet) are exempt.

var csrfExemptPaths = map[string]bool{
	"/api/v1/auth/otp/request":          true,
	"/api/v1/auth/otp/verify":           true,
	"/api/v1/auth/google/verify":        true,
	"/api/v1/auth/merchant-web/login":   true,
	"/api/v1/auth/admin-password-login": true,
	"/api/v1/auth/admin-mpin/verify":    true,
	"/api/v1/devices/register-prelogin": true,
}

func csrfMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case http.MethodGet, http.MethodHead, http.MethodOptions:
			next.ServeHTTP(w, r)
			return
		}
		if csrfExemptPaths[r.URL.Path] {
			next.ServeHTTP(w, r)
			return
		}
		sess, err := r.Cookie(auth.SessionCookieName)
		if err != nil || sess.Value == "" {
			next.ServeHTTP(w, r)
			return
		}
		csrfCookie, err := r.Cookie(auth.CSRFCookieName)
		header := strings.TrimSpace(r.Header.Get(auth.CSRFHeader))
		if err != nil || csrfCookie.Value == "" || header == "" ||
			subtle.ConstantTimeCompare([]byte(header), []byte(csrfCookie.Value)) != 1 {
			writeError(w, http.StatusForbidden, "CSRF_FAILED", "Missing or invalid CSRF token.")
			return
		}
		next.ServeHTTP(w, r)
	})
}

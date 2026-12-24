package main

import (
	"net/http"
	"strings"
)

// corsMiddleware implements founder decision D3 (Phase 9B.1): same-origin is
// the default posture; only origins on the explicit allowlist (CORS_ORIGINS)
// receive CORS headers. The API authenticates with bearer tokens, so no
// credentialed mode exists yet — cookie sessions (9B.3) will revisit this.
// An empty allowlist emits no CORS headers at all (previous behavior).
func corsMiddleware(allowed []string, next http.Handler) http.Handler {
	set := make(map[string]struct{}, len(allowed))
	for _, o := range allowed {
		set[strings.ToLower(strings.TrimSpace(o))] = struct{}{}
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		origin := strings.TrimSpace(r.Header.Get("Origin"))
		if origin == "" {
			next.ServeHTTP(w, r)
			return
		}
		if _, ok := set[strings.ToLower(origin)]; !ok {
			// Not allowlisted: serve normally without CORS headers; browsers
			// will block the cross-origin read. Never reflect arbitrary origins.
			next.ServeHTTP(w, r)
			return
		}
		h := w.Header()
		h.Set("Access-Control-Allow-Origin", origin)
		h.Add("Vary", "Origin")
		if r.Method == http.MethodOptions && r.Header.Get("Access-Control-Request-Method") != "" {
			h.Set("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
			h.Set("Access-Control-Allow-Headers", "Content-Type, Authorization, X-Requested-With")
			h.Set("Access-Control-Max-Age", "600")
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

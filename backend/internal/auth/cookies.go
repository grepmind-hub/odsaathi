package auth

import (
	"crypto/rand"
	"encoding/hex"
	"net/http"
	"strings"
)

// Phase 9B.3 secure browser sessions.
//
// Web portals (customer/merchant/admin) authenticate with HttpOnly cookies so
// tokens never touch JavaScript storage (audit S2/R3). Mobile and other API
// clients keep the existing Bearer-token contract unchanged: handlers only
// switch to cookie responses when the client identifies itself with
// `X-Abashyaka-Client: web`. Access-token extraction everywhere accepts
// either the Authorization header (preferred) or the session cookie.

const (
	SessionCookieName = "ab_session"
	RefreshCookieName = "ab_refresh"
	CSRFCookieName    = "ab_csrf"
	// SignedInCookieName is a JS-readable presence marker (no credential value)
	// so portals can gate signed-in UI without touching the HttpOnly session.
	SignedInCookieName = "ab_signed_in"
	WebClientHeader    = "X-Abashyaka-Client"
	CSRFHeader         = "X-CSRF-Token"
)

// AccessTokenFromRequest returns the bearer token from the Authorization
// header, falling back to the ab_session cookie (web clients).
func AccessTokenFromRequest(r *http.Request) string {
	if h := strings.TrimSpace(r.Header.Get("Authorization")); strings.HasPrefix(h, "Bearer ") {
		if tok := strings.TrimSpace(strings.TrimPrefix(h, "Bearer ")); tok != "" {
			return tok
		}
	}
	if c, err := r.Cookie(SessionCookieName); err == nil {
		return strings.TrimSpace(c.Value)
	}
	return ""
}

// RefreshTokenFromRequest returns bodyToken when set, else the ab_refresh cookie.
func RefreshTokenFromRequest(r *http.Request, bodyToken string) string {
	if strings.TrimSpace(bodyToken) != "" {
		return strings.TrimSpace(bodyToken)
	}
	if c, err := r.Cookie(RefreshCookieName); err == nil {
		return strings.TrimSpace(c.Value)
	}
	return ""
}

// VerifyRequestUserID is VerifyBearerUserID for request objects (header or cookie).
func VerifyRequestUserID(r *http.Request, jwtSecret string) (string, bool) {
	return VerifyBearerUserID("Bearer "+AccessTokenFromRequest(r), jwtSecret)
}

// IsWebClient reports whether the caller identified as a web portal.
func (s *Service) IsWebClient(r *http.Request) bool {
	return strings.EqualFold(strings.TrimSpace(r.Header.Get(WebClientHeader)), "web")
}

func (s *Service) cookieSecure() bool {
	if s == nil || s.cfg == nil {
		return true
	}
	return !s.cfg.IsLocal() && !strings.EqualFold(s.cfg.Env, "test")
}

func (s *Service) cookieMaxAge(dSeconds int, fallback int) int {
	if dSeconds <= 0 {
		return fallback
	}
	return dSeconds
}

// SetSessionCookies writes the HttpOnly session+refresh cookies and a fresh
// double-submit CSRF cookie (readable by portal JS, sent back as X-CSRF-Token).
func (s *Service) SetSessionCookies(w http.ResponseWriter, accessToken, refreshToken string) {
	secure := true
	accessMaxAge, refreshMaxAge := 900, 2592000
	if s != nil && s.cfg != nil {
		secure = s.cookieSecure()
		accessMaxAge = s.cookieMaxAge(int(s.cfg.JWTAccessTTL.Seconds()), accessMaxAge)
		refreshMaxAge = s.cookieMaxAge(int(s.cfg.JWTRefreshTTL.Seconds()), refreshMaxAge)
	}
	var csrfBytes [32]byte
	if _, err := rand.Read(csrfBytes[:]); err != nil {
		return
	}
	http.SetCookie(w, &http.Cookie{
		Name: SessionCookieName, Value: accessToken, Path: "/",
		MaxAge: accessMaxAge, HttpOnly: true, Secure: secure, SameSite: http.SameSiteLaxMode,
	})
	http.SetCookie(w, &http.Cookie{
		Name: RefreshCookieName, Value: refreshToken, Path: "/api/v1/auth",
		MaxAge: refreshMaxAge, HttpOnly: true, Secure: secure, SameSite: http.SameSiteLaxMode,
	})
	http.SetCookie(w, &http.Cookie{
		Name: CSRFCookieName, Value: hex.EncodeToString(csrfBytes[:]), Path: "/",
		MaxAge: accessMaxAge, HttpOnly: false, Secure: secure, SameSite: http.SameSiteLaxMode,
	})
	http.SetCookie(w, &http.Cookie{
		Name: SignedInCookieName, Value: "1", Path: "/",
		MaxAge: refreshMaxAge, HttpOnly: false, Secure: secure, SameSite: http.SameSiteLaxMode,
	})
}

// ClearSessionCookies expires all session cookies (logout).
func (s *Service) ClearSessionCookies(w http.ResponseWriter) {
	secure := true
	if s != nil && s.cfg != nil {
		secure = s.cookieSecure()
	}
	for _, c := range []*http.Cookie{
		{Name: SessionCookieName, Value: "", Path: "/", MaxAge: -1, HttpOnly: true, Secure: secure, SameSite: http.SameSiteLaxMode},
		{Name: RefreshCookieName, Value: "", Path: "/api/v1/auth", MaxAge: -1, HttpOnly: true, Secure: secure, SameSite: http.SameSiteLaxMode},
		{Name: CSRFCookieName, Value: "", Path: "/", MaxAge: -1, HttpOnly: false, Secure: secure, SameSite: http.SameSiteLaxMode},
		{Name: SignedInCookieName, Value: "", Path: "/", MaxAge: -1, HttpOnly: false, Secure: secure, SameSite: http.SameSiteLaxMode},
	} {
		http.SetCookie(w, c)
	}
}

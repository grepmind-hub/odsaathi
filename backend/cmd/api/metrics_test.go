package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"abashyaka/backend/pkg/logger"
)

func TestObservabilityMiddlewareMetricsAndRequestID(t *testing.T) {
	logger.Init("error")
	reg := NewMetricsRegistry()
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/v1/things/{id}", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusCreated)
	})
	h := observabilityMiddleware(reg, mux)

	req := httptest.NewRequest(http.MethodGet, "/api/v1/things/42", nil)
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	if rec.Code != http.StatusCreated {
		t.Fatalf("status = %d, want 201", rec.Code)
	}
	if rid := rec.Header().Get("X-Request-ID"); rid == "" {
		t.Fatal("middleware must set X-Request-ID")
	}
	// Inbound ID is propagated when valid.
	req2 := httptest.NewRequest(http.MethodGet, "/api/v1/things/7", nil)
	req2.Header.Set("X-Request-ID", "trace-abc-123")
	rec2 := httptest.NewRecorder()
	h.ServeHTTP(rec2, req2)
	if got := rec2.Header().Get("X-Request-ID"); got != "trace-abc-123" {
		t.Fatalf("inbound request id must propagate, got %q", got)
	}

	var b strings.Builder
	reg.render(&b)
	out := b.String()
	// Route template label (bounded), never the concrete id "42".
	if !strings.Contains(out, `http_requests_total{route="GET /api/v1/things/{id}",status="201"} 2`) {
		t.Fatalf("expected templated http_requests_total series; got:\n%s", out)
	}
	if strings.Contains(out, "things/42") {
		t.Fatal("concrete path ids must never appear as metric labels")
	}
	if !strings.Contains(out, "http_request_duration_seconds_count{route=\"GET /api/v1/things/{id}\"} 2") {
		t.Fatal("expected duration histogram count series")
	}
	if !strings.Contains(out, "http_requests_in_flight 0") {
		t.Fatal("in-flight gauge must return to 0 after requests complete")
	}
}

func TestMetricsHandlerPrivateOnly(t *testing.T) {
	reg := NewMetricsRegistry()
	h := reg.Handler()

	pub := httptest.NewRequest(http.MethodGet, "/metrics", nil)
	pub.RemoteAddr = "203.0.113.9:54321"
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, pub)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("public caller status = %d, want 403", rec.Code)
	}

	priv := httptest.NewRequest(http.MethodGet, "/metrics", nil)
	priv.RemoteAddr = "172.22.0.5:54321"
	rec2 := httptest.NewRecorder()
	h.ServeHTTP(rec2, priv)
	if rec2.Code != http.StatusOK {
		t.Fatalf("private caller status = %d, want 200", rec2.Code)
	}
	if !strings.Contains(rec2.Body.String(), "go_goroutines") {
		t.Fatal("exposition must include go runtime series")
	}
}

func TestWorkerCycleMetrics(t *testing.T) {
	reg := NewMetricsRegistry()
	reg.WorkerCycle("dispatch", true)
	reg.WorkerCycle("dispatch", false)
	var b strings.Builder
	reg.render(&b)
	out := b.String()
	if !strings.Contains(out, `worker_cycles_total{worker="dispatch",outcome="success"} 1`) ||
		!strings.Contains(out, `worker_cycles_total{worker="dispatch",outcome="failure"} 1`) {
		t.Fatalf("worker cycle series missing:\n%s", out)
	}
	if !strings.Contains(out, `worker_last_success_timestamp_seconds{worker="dispatch"}`) {
		t.Fatal("worker last-success gauge missing")
	}
}

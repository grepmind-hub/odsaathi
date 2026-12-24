package main

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/netip"
	"os"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"abashyaka/backend/pkg/logger"
)

// Phase 9B.2 application observability (zero new dependencies).
//
// Metrics are hand-rolled Prometheus text exposition (format 0.0.4) with
// strictly bounded labels: HTTP series are keyed by route template
// (Request.Pattern, e.g. "GET /api/v1/businesses/{id}") and status code only.
// No user IDs, order IDs, phone numbers, search terms, or other
// high-cardinality/personal data are ever used as labels or logged here.

var appMetrics = NewMetricsRegistry()

var durationBuckets = []float64{0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10}

type histogramSeries struct {
	counts []uint64
	sum    float64
	count  uint64
}

type dbPoolStats struct {
	open         int
	inUse        int
	idle         int
	waitCount    int64
	waitDuration time.Duration
}

type MetricsRegistry struct {
	mu              sync.Mutex
	httpTotal       map[string]*uint64
	httpDuration    map[string]*histogramSeries
	workerRuns      map[string]*uint64
	workerLastOK    map[string]int64
	inFlight        atomic.Int64
	dbStats         func() dbPoolStats
	sseStats        func() (active int, connections, ok, failed, noDevices uint64)
	backupStatusErr string
}

func NewMetricsRegistry() *MetricsRegistry {
	return &MetricsRegistry{
		httpTotal:    make(map[string]*uint64),
		httpDuration: make(map[string]*histogramSeries),
		workerRuns:   make(map[string]*uint64),
		workerLastOK: make(map[string]int64),
	}
}

// WorkerCycle records one background-worker cycle (bounded worker/outcome labels).
func (m *MetricsRegistry) WorkerCycle(worker string, success bool) {
	outcome := "failure"
	if success {
		outcome = "success"
	}
	m.mu.Lock()
	key := worker + "|" + outcome
	c, ok := m.workerRuns[key]
	if !ok {
		c = new(uint64)
		m.workerRuns[key] = c
	}
	*c++
	if success {
		m.workerLastOK[worker] = time.Now().Unix()
	}
	m.mu.Unlock()
}

func (m *MetricsRegistry) observeHTTP(route string, status int, d time.Duration) {
	m.mu.Lock()
	defer m.mu.Unlock()
	key := route + "|" + strconv.Itoa(status)
	c, ok := m.httpTotal[key]
	if !ok {
		c = new(uint64)
		m.httpTotal[key] = c
	}
	*c++
	hk := route
	h, ok := m.httpDuration[hk]
	if !ok {
		h = &histogramSeries{counts: make([]uint64, len(durationBuckets)+1)}
		m.httpDuration[hk] = h
	}
	secs := d.Seconds()
	for i, b := range durationBuckets {
		if secs <= b {
			h.counts[i]++
		}
	}
	h.counts[len(durationBuckets)]++
	h.sum += secs
	h.count++
}

type requestIDContextKey struct{}

func validRequestID(s string) bool {
	if s == "" || len(s) > 64 {
		return false
	}
	for _, r := range s {
		if r < 33 || r > 126 {
			return false
		}
	}
	return true
}

func newRequestID() string {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return strconv.FormatInt(time.Now().UnixNano(), 36)
	}
	return hex.EncodeToString(b[:])
}

// observabilityMiddleware assigns/propagates X-Request-ID, records duration /
// status / in-flight metrics by route template, and emits one structured
// access log line per request (health/metrics excluded). No payloads, tokens,
// or personal data are logged.
func observabilityMiddleware(reg *MetricsRegistry, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rid := r.Header.Get("X-Request-ID")
		if !validRequestID(rid) {
			rid = newRequestID()
		}
		w.Header().Set("X-Request-ID", rid)
		ctx := context.WithValue(r.Context(), requestIDContextKey{}, rid)
		r = r.WithContext(ctx)

		sw := &statusWriter{ResponseWriter: w, status: http.StatusOK}
		reg.inFlight.Add(1)
		start := time.Now()
		next.ServeHTTP(sw, r)
		dur := time.Since(start)
		reg.inFlight.Add(-1)

		route := r.Pattern
		if route == "" {
			route = "unmatched"
		}
		reg.observeHTTP(route, sw.status, dur)
		if route != "GET /healthz" && r.URL.Path != "/metrics" {
			reqLog := logger.Log.With().Str("request_id", rid).Logger()
			reqLog.Info().Str("event", "http_request").Str("method", r.Method).
				Str("route", route).Int("status", sw.status).
				Int64("duration_ms", dur.Milliseconds()).Msg("http request")
		}
	})
}

type statusWriter struct {
	http.ResponseWriter
	status      int
	wroteHeader bool
}

func (s *statusWriter) WriteHeader(code int) {
	if !s.wroteHeader {
		s.status = code
		s.wroteHeader = true
	}
	s.ResponseWriter.WriteHeader(code)
}

func (s *statusWriter) Write(p []byte) (int, error) {
	if !s.wroteHeader {
		s.wroteHeader = true
	}
	return s.ResponseWriter.Write(p)
}

// Flush preserves http.Flusher for SSE handlers.
func (s *statusWriter) Flush() {
	if f, ok := s.ResponseWriter.(http.Flusher); ok {
		f.Flush()
	}
}

// Unwrap lets http.ResponseController reach the underlying writer.
func (s *statusWriter) Unwrap() http.ResponseWriter { return s.ResponseWriter }

func escapeLabelValue(v string) string {
	r := strings.NewReplacer("\\", "\\\\", "\"", "\\\"", "\n", "\\n")
	return r.Replace(v)
}

func sortedKeys[V any](m map[string]V) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	return keys
}

// backupFreshness reads the enforced backup status file (written by
// abashyaka-backup.sh). Returns (lastSuccessUnix, ageSeconds, ok).
func backupFreshness() (int64, float64, bool) {
	path := os.Getenv("BACKUP_STATUS_FILE")
	if path == "" {
		path = "/opt/abashyaka/backup-status/status.json"
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return 0, 0, false
	}
	var st struct {
		LastSuccessfulBackup string `json:"last_successful_backup"`
	}
	if json.Unmarshal(data, &st) != nil || st.LastSuccessfulBackup == "" {
		return 0, 0, false
	}
	t, err := time.Parse("20060102T150405Z", st.LastSuccessfulBackup)
	if err != nil {
		return 0, 0, false
	}
	return t.Unix(), time.Since(t).Seconds(), true
}

// Handler serves Prometheus exposition on GET /metrics. It is defense-in-depth
// private: only loopback / RFC1918 / link-local callers are served. The public
// nginx edge does not proxy /metrics at all (404), so this endpoint is never
// reachable through Cloudflare routes.
func (m *MetricsRegistry) Handler() http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		host, _, err := net.SplitHostPort(r.RemoteAddr)
		if err != nil {
			host = r.RemoteAddr
		}
		addr, perr := netip.ParseAddr(host)
		if perr != nil || !(addr.IsLoopback() || addr.IsPrivate() || addr.IsLinkLocalUnicast()) {
			http.Error(w, "metrics endpoint is private", http.StatusForbidden)
			return
		}
		w.Header().Set("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
		var b strings.Builder
		m.render(&b)
		_, _ = w.Write([]byte(b.String()))
	})
}

func (m *MetricsRegistry) render(b *strings.Builder) {
	m.mu.Lock()
	defer m.mu.Unlock()

	fmt.Fprint(b, "# HELP http_requests_total HTTP requests by route template and status.\n# TYPE http_requests_total counter\n")
	for _, k := range sortedKeys(m.httpTotal) {
		parts := strings.SplitN(k, "|", 2)
		fmt.Fprintf(b, "http_requests_total{route=%q,status=%q} %d\n", escapeLabelValue(parts[0]), escapeLabelValue(parts[1]), *m.httpTotal[k])
	}
	fmt.Fprint(b, "# HELP http_request_duration_seconds HTTP request duration by route template.\n# TYPE http_request_duration_seconds histogram\n")
	for _, route := range sortedKeys(m.httpDuration) {
		h := m.httpDuration[route]
		for i, bound := range durationBuckets {
			fmt.Fprintf(b, "http_request_duration_seconds_bucket{route=%q,le=%q} %d\n", escapeLabelValue(route), strconv.FormatFloat(bound, 'g', -1, 64), h.counts[i])
		}
		fmt.Fprintf(b, "http_request_duration_seconds_bucket{route=%q,le=\"+Inf\"} %d\n", escapeLabelValue(route), h.counts[len(durationBuckets)])
		fmt.Fprintf(b, "http_request_duration_seconds_sum{route=%q} %v\n", escapeLabelValue(route), h.sum)
		fmt.Fprintf(b, "http_request_duration_seconds_count{route=%q} %d\n", escapeLabelValue(route), h.count)
	}
	fmt.Fprintf(b, "# HELP http_requests_in_flight Requests currently being served.\n# TYPE http_requests_in_flight gauge\nhttp_requests_in_flight %d\n", m.inFlight.Load())

	fmt.Fprint(b, "# HELP worker_cycles_total Background worker cycles by worker and outcome.\n# TYPE worker_cycles_total counter\n")
	for _, k := range sortedKeys(m.workerRuns) {
		parts := strings.SplitN(k, "|", 2)
		fmt.Fprintf(b, "worker_cycles_total{worker=%q,outcome=%q} %d\n", escapeLabelValue(parts[0]), escapeLabelValue(parts[1]), *m.workerRuns[k])
	}
	fmt.Fprint(b, "# HELP worker_last_success_timestamp_seconds Unix time of last successful worker cycle.\n# TYPE worker_last_success_timestamp_seconds gauge\n")
	for _, w := range sortedKeys(m.workerLastOK) {
		fmt.Fprintf(b, "worker_last_success_timestamp_seconds{worker=%q} %d\n", escapeLabelValue(w), m.workerLastOK[w])
	}

	// Go runtime (bounded, label-free).
	var ms runtime.MemStats
	runtime.ReadMemStats(&ms)
	fmt.Fprint(b, "# HELP go_goroutines Go goroutines.\n# TYPE go_goroutines gauge\n")
	fmt.Fprintf(b, "go_goroutines %d\n", runtime.NumGoroutine())
	fmt.Fprint(b, "# HELP go_heap_alloc_bytes Go heap allocated bytes.\n# TYPE go_heap_alloc_bytes gauge\n")
	fmt.Fprintf(b, "go_heap_alloc_bytes %d\n", ms.Alloc)

	if m.dbStats != nil {
		s := m.dbStats()
		fmt.Fprint(b, "# HELP db_pool_open_connections Open DB pool connections.\n# TYPE db_pool_open_connections gauge\n")
		fmt.Fprintf(b, "db_pool_open_connections %d\n", s.open)
		fmt.Fprint(b, "# HELP db_pool_in_use_connections DB pool connections in use.\n# TYPE db_pool_in_use_connections gauge\n")
		fmt.Fprintf(b, "db_pool_in_use_connections %d\n", s.inUse)
		fmt.Fprint(b, "# HELP db_pool_idle_connections DB pool idle connections.\n# TYPE db_pool_idle_connections gauge\n")
		fmt.Fprintf(b, "db_pool_idle_connections %d\n", s.idle)
		fmt.Fprint(b, "# HELP db_pool_wait_count_total DB pool connection waits.\n# TYPE db_pool_wait_count_total counter\n")
		fmt.Fprintf(b, "db_pool_wait_count_total %d\n", s.waitCount)
		fmt.Fprint(b, "# HELP db_pool_wait_duration_seconds_total DB pool connection wait duration.\n# TYPE db_pool_wait_duration_seconds_total counter\n")
		fmt.Fprintf(b, "db_pool_wait_duration_seconds_total %v\n", s.waitDuration.Seconds())
	}

	if m.sseStats != nil {
		active, conns, ok, failed, noDev := m.sseStats()
		fmt.Fprint(b, "# HELP sse_active_connections Active SSE connections.\n# TYPE sse_active_connections gauge\n")
		fmt.Fprintf(b, "sse_active_connections %d\n", active)
		fmt.Fprint(b, "# HELP sse_connections_total Total SSE connections accepted.\n# TYPE sse_connections_total counter\n")
		fmt.Fprintf(b, "sse_connections_total %d\n", conns)
		fmt.Fprint(b, "# HELP notification_deliveries_total FCM notification delivery outcomes.\n# TYPE notification_deliveries_total counter\n")
		fmt.Fprintf(b, "notification_deliveries_total{outcome=\"ok\"} %d\n", ok)
		fmt.Fprintf(b, "notification_deliveries_total{outcome=\"failed\"} %d\n", failed)
		fmt.Fprintf(b, "notification_deliveries_total{outcome=\"no_devices\"} %d\n", noDev)
	}

	if ts, age, ok := backupFreshness(); ok {
		fmt.Fprint(b, "# HELP backup_last_success_timestamp_seconds Unix time of last successful backup.\n# TYPE backup_last_success_timestamp_seconds gauge\n")
		fmt.Fprintf(b, "backup_last_success_timestamp_seconds %d\n", ts)
		fmt.Fprint(b, "# HELP backup_age_seconds Age of last successful backup.\n# TYPE backup_age_seconds gauge\n")
		fmt.Fprintf(b, "backup_age_seconds %v\n", age)
	}
}

package location

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"math"
	"net/http"
	"strconv"
	"strings"
	"time"
)

type RouteEstimate struct {
	DistanceMeters  float64 `json:"distance_meters"`
	DurationSeconds int     `json:"duration_seconds"`
	Source          string  `json:"source"` // "google_routes_api" | "haversine_estimate"
}

// RoutesProvider abstracts road distance & ETA computation (LOC-05).
type RoutesProvider interface {
	ComputeRoute(ctx context.Context, fromLat, fromLng, toLat, toLng float64) (RouteEstimate, error)
}

// GoogleRoutesProvider calls Google Routes API v2 with a server-side restricted API key,
// falling back transparently to HaversineEstimateProvider when unconfigured.
type GoogleRoutesProvider struct {
	apiKey string
	client *http.Client
}

func NewGoogleRoutesProvider(apiKey string) *GoogleRoutesProvider {
	return &GoogleRoutesProvider{
		apiKey: strings.TrimSpace(apiKey),
		client: &http.Client{Timeout: 4 * time.Second},
	}
}

func (g *GoogleRoutesProvider) ComputeRoute(ctx context.Context, fromLat, fromLng, toLat, toLng float64) (RouteEstimate, error) {
	if g.apiKey == "" {
		return HaversineEstimateProvider{}.ComputeRoute(ctx, fromLat, fromLng, toLat, toLng)
	}
	reqBody := map[string]any{
		"origin": map[string]any{
			"location": map[string]any{"latLng": map[string]any{"latitude": fromLat, "longitude": fromLng}},
		},
		"destination": map[string]any{
			"location": map[string]any{"latLng": map[string]any{"latitude": toLat, "longitude": toLng}},
		},
		"travelMode":        "DRIVE",
		"routingPreference": "TRAFFIC_AWARE",
	}
	raw, _ := json.Marshal(reqBody)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, "https://routes.googleapis.com/directions/v2:computeRoutes", bytes.NewReader(raw))
	if err != nil {
		return HaversineEstimateProvider{}.ComputeRoute(ctx, fromLat, fromLng, toLat, toLng)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-Goog-Api-Key", g.apiKey)
	req.Header.Set("X-Goog-FieldMask", "routes.distanceMeters,routes.duration")

	resp, err := g.client.Do(req)
	if err != nil || resp.StatusCode < 200 || resp.StatusCode >= 300 {
		if resp != nil {
			_ = resp.Body.Close()
		}
		return HaversineEstimateProvider{}.ComputeRoute(ctx, fromLat, fromLng, toLat, toLng)
	}
	defer resp.Body.Close()

	var parsed struct {
		Routes []struct {
			DistanceMeters float64 `json:"distanceMeters"`
			Duration       string  `json:"duration"`
		} `json:"routes"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&parsed); err != nil || len(parsed.Routes) == 0 {
		return HaversineEstimateProvider{}.ComputeRoute(ctx, fromLat, fromLng, toLat, toLng)
	}
	durStr := strings.TrimSuffix(parsed.Routes[0].Duration, "s")
	secs, _ := strconv.Atoi(durStr)
	if secs < 60 {
		secs = 60
	}
	return RouteEstimate{
		DistanceMeters:  parsed.Routes[0].DistanceMeters,
		DurationSeconds: secs,
		Source:          "google_routes_api",
	}, nil
}

// HaversineEstimateProvider computes a clearly-labeled geographic estimate (never
// misrepresented as actual road routing).
type HaversineEstimateProvider struct{}

func (HaversineEstimateProvider) ComputeRoute(_ context.Context, fromLat, fromLng, toLat, toLng float64) (RouteEstimate, error) {
	roadMeters, etaMins := EstimateRoadDistanceAndETA(fromLat, fromLng, toLat, toLng)
	return RouteEstimate{
		DistanceMeters:  math.Round(roadMeters),
		DurationSeconds: etaMins * 60,
		Source:          fmt.Sprintf("haversine_estimate"),
	}, nil
}

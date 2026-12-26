package location

import (
	"context"
	"math"
	"testing"

	"odsaathi/backend/internal/handoverotp"
)

func TestHaversineAndRoadETA(t *testing.T) {
	// Cuttack to Chhatia (~25-30 km)
	dist := HaversineMeters(20.4625, 85.8830, 20.6350, 86.0500)
	if dist < 20000 || dist > 35000 {
		t.Fatalf("unexpected Cuttack-Chhatia distance: %v", dist)
	}
	roadDist, eta := EstimateRoadDistanceAndETA(20.4625, 85.8830, 20.6350, 86.0500)
	if math.Abs(roadDist-dist*RoadDistanceFactor) > 1.0 {
		t.Fatalf("expected road factor %v, got %v/%v", RoadDistanceFactor, roadDist, dist)
	}
	if eta < 60 || eta > 120 {
		t.Fatalf("unexpected ETA minutes: %d", eta)
	}
}

func TestValidCoordinateBounds(t *testing.T) {
	if !ValidCoordinate(20.4625, 85.8830) {
		t.Fatal("expected valid Odisha coordinate")
	}
	if ValidCoordinate(91.0, 85.0) || ValidCoordinate(20.0, 181.0) {
		t.Fatal("expected out-of-range coordinate to fail")
	}
}

func TestProximityAccuracyGuard(t *testing.T) {
	svc := NewService(nil, nil)
	lat, lng, poorAcc := 20.4625, 85.8830, 120.0
	res, err := svc.CheckProximity(context.Background(), handoverotp.SubjectDeliveryJob, "job-1", handoverotp.PurposePickup, "rider-1", handoverotp.GPSInput{
		Latitude:       &lat,
		Longitude:      &lng,
		AccuracyMeters: &poorAcc,
	})
	if err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	if !res.Checked || res.WithinRadius || res.Reason != "low_gps_accuracy" {
		t.Fatalf("expected low_gps_accuracy rejection, got %+v", res)
	}
}

func TestGoogleRoutesProviderExplicitFallbackSource(t *testing.T) {
	prov := NewGoogleRoutesProvider("")
	est, err := prov.ComputeRoute(context.Background(), 20.4625, 85.8830, 20.6350, 86.0500)
	if err != nil {
		t.Fatalf("ComputeRoute: %v", err)
	}
	if est.Source != "haversine_estimate" {
		t.Fatalf("expected explicit haversine_estimate source, got %q", est.Source)
	}
	if est.DistanceMeters <= 0 || est.DurationSeconds <= 0 {
		t.Fatalf("expected positive distance/duration, got %+v", est)
	}
}

package location

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"math"
	"net/http"
	"strconv"
	"strings"
	"time"

	"odsaathi/backend/internal/handoverotp"
	"odsaathi/backend/internal/notifications"
	"odsaathi/backend/pkg/database"
)

const (
	MaxIngestionAccuracyMeters  = 250.0
	MaxProximityAccuracyMeters  = 50.0
	MaxProximityFreshness       = 60 * time.Second
	MaxPlausibleSpeedMPS        = 50.0 // 180 km/h teleportation/spoofing guard
	BreadcrumbMinInterval       = 30 * time.Second
	BreadcrumbMinDistanceMeters = 25.0
	MerchantPickupRadiusMeters  = 100.0
	CustomerDeliveryRadiusMeter = 150.0
	RoadDistanceFactor          = 1.35
	DefaultUrbanSpeedKmh        = 22.0
)

type Service struct {
	db             *database.DB
	hub            *notifications.Hub
	routesProvider RoutesProvider
}

func NewService(db *database.DB, hub *notifications.Hub) *Service {
	return &Service{db: db, hub: hub, routesProvider: HaversineEstimateProvider{}}
}

func (s *Service) SetRoutesProvider(p RoutesProvider) {
	if p != nil {
		s.routesProvider = p
	}
}

type UpdateRequest struct {
	Latitude       float64 `json:"latitude"`
	Longitude      float64 `json:"longitude"`
	AccuracyMeters float64 `json:"accuracy_meters"`
	Heading        float64 `json:"heading"`
	SpeedMPS       float64 `json:"speed_mps"`
	RecordedAt     string  `json:"recorded_at"`
	SubjectType    string  `json:"subject_type,omitempty"`
	SubjectID      string  `json:"subject_id,omitempty"`
}

// HandleUpdate ingests an authenticated rider/driver GPS ping, persists it in
// PostGIS, and publishes scoped SSE updates to authorized stakeholders (LOC-02, LOC-04).
func (s *Service) HandleUpdate(w http.ResponseWriter, r *http.Request, userID string) {
	var in UpdateRequest
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096)).Decode(&in); err != nil {
		writeErr(w, http.StatusBadRequest, "VALIDATION_ERROR", "Invalid location payload.")
		return
	}
	if !ValidCoordinate(in.Latitude, in.Longitude) {
		writeErr(w, http.StatusBadRequest, "VALIDATION_ERROR", "Coordinates out of range.")
		return
	}
	if in.AccuracyMeters < 0 || in.AccuracyMeters > MaxIngestionAccuracyMeters {
		writeErr(w, http.StatusUnprocessableEntity, "POOR_GPS_ACCURACY", "GPS accuracy exceeds maximum threshold.")
		return
	}
	recordedAt := time.Now().UTC()
	if strings.TrimSpace(in.RecordedAt) != "" {
		if parsed, err := time.Parse(time.RFC3339, strings.TrimSpace(in.RecordedAt)); err == nil {
			recordedAt = parsed.UTC()
		}
	}
	if time.Since(recordedAt) > 5*time.Minute {
		writeErr(w, http.StatusUnprocessableEntity, "STALE_LOCATION", "Location timestamp is too old.")
		return
	}

	// Spoofing / teleportation check against previous live location.
	var prevLat, prevLng float64
	var prevAt time.Time
	var hasPrev bool
	if err := s.db.QueryRowxContext(r.Context(), `
		SELECT latitude, longitude, recorded_at FROM rider_live_locations WHERE user_id = $1::uuid`, userID).
		Scan(&prevLat, &prevLng, &prevAt); err == nil {
		hasPrev = true
		dt := recordedAt.Sub(prevAt).Seconds()
		if dt >= 2.0 {
			dist := HaversineMeters(prevLat, prevLng, in.Latitude, in.Longitude)
			if dist/dt > MaxPlausibleSpeedMPS {
				writeErr(w, http.StatusUnprocessableEntity, "LOCATION_SPOOF_DETECTED", "Implausible location jump detected.")
				return
			}
		}
	}

	_, err := s.db.ExecContext(r.Context(), `
		INSERT INTO rider_live_locations (
			user_id, location, latitude, longitude, accuracy_meters, heading, speed_mps,
			subject_type, subject_id, recorded_at, updated_at
		) VALUES (
			$1::uuid, ST_SetSRID(ST_MakePoint($3, $2), 4326)::geography, $2, $3, $4, $5, $6,
			NULLIF($7, ''), NULLIF($8, '')::uuid, $9, now()
		)
		ON CONFLICT (user_id) DO UPDATE SET
			location = EXCLUDED.location,
			latitude = EXCLUDED.latitude,
			longitude = EXCLUDED.longitude,
			accuracy_meters = EXCLUDED.accuracy_meters,
			heading = EXCLUDED.heading,
			speed_mps = EXCLUDED.speed_mps,
			subject_type = EXCLUDED.subject_type,
			subject_id = EXCLUDED.subject_id,
			recorded_at = EXCLUDED.recorded_at,
			updated_at = now()`,
		userID, in.Latitude, in.Longitude, in.AccuracyMeters, in.Heading, in.SpeedMPS,
		strings.TrimSpace(in.SubjectType), strings.TrimSpace(in.SubjectID), recordedAt,
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to store location.")
		return
	}
	if !hasPrev || recordedAt.Sub(prevAt) >= BreadcrumbMinInterval || HaversineMeters(prevLat, prevLng, in.Latitude, in.Longitude) >= BreadcrumbMinDistanceMeters {
		_, _ = s.db.ExecContext(r.Context(), `
			INSERT INTO location_breadcrumbs (user_id, subject_type, subject_id, location, latitude, longitude, accuracy_meters, recorded_at)
			VALUES ($1::uuid, NULLIF($2, ''), NULLIF($3, '')::uuid, ST_SetSRID(ST_MakePoint($5, $4), 4326)::geography, $4, $5, $6, $7)`,
			userID, strings.TrimSpace(in.SubjectType), strings.TrimSpace(in.SubjectID), in.Latitude, in.Longitude, in.AccuracyMeters, recordedAt,
		)
	}

	s.publishScopedLocation(r.Context(), userID, in)
	writeOK(w, map[string]any{"recorded": true, "recorded_at": recordedAt})
}

func (s *Service) publishScopedLocation(ctx context.Context, riderID string, in UpdateRequest) {
	if s.hub == nil || strings.TrimSpace(in.SubjectID) == "" {
		return
	}
	if in.SubjectType == "delivery_job" {
		var customerID, businessID string
		err := s.db.QueryRowxContext(ctx, `
			SELECT o.customer_user_id::text, o.business_id::text
			FROM delivery_jobs j
			JOIN customer_orders o ON o.id = j.order_id
			JOIN delivery_assignments a ON a.job_id = j.id AND a.state = 'active'
			WHERE j.id = $1::uuid AND a.rider_user_id = $2::uuid`, in.SubjectID, riderID).
			Scan(&customerID, &businessID)
		if err != nil {
			return
		}
		meta := map[string]any{
			"job_id":          in.SubjectID,
			"latitude":        in.Latitude,
			"longitude":       in.Longitude,
			"accuracy_meters": in.AccuracyMeters,
			"heading":         in.Heading,
		}
		s.hub.Publish(ctx, notifications.Event{Type: "delivery.location_updated", UserID: customerID, Payload: meta})
		s.hub.Publish(ctx, notifications.Event{Type: "delivery.location_updated", BusinessID: businessID, Payload: meta})
	} else if in.SubjectType == "transport_booking" {
		var customerID string
		if err := s.db.GetContext(ctx, &customerID, `
			SELECT customer_user_id::text FROM transport_bookings
			WHERE id = $1::uuid AND driver_user_id = $2::uuid AND status IN ('confirmed','arrived','in_progress')`,
			in.SubjectID, riderID); err == nil && customerID != "" {
			s.hub.Publish(ctx, notifications.Event{
				Type:   "transport.location_updated",
				UserID: customerID,
				Payload: map[string]any{
					"booking_id":      in.SubjectID,
					"latitude":        in.Latitude,
					"longitude":       in.Longitude,
					"accuracy_meters": in.AccuracyMeters,
				},
			})
		}
	}
}

// HandleOrderRiderLocation returns the latest rider location for an authorized customer order (LOC-04).
func (s *Service) HandleOrderRiderLocation(w http.ResponseWriter, r *http.Request, customerID string) {
	orderID := r.PathValue("id")
	var lat, lng, acc float64
	var recordedAt time.Time
	err := s.db.QueryRowxContext(r.Context(), `
		SELECT rl.latitude, rl.longitude, rl.accuracy_meters, rl.recorded_at
		FROM customer_orders o
		JOIN delivery_jobs j ON j.order_id = o.id
		JOIN delivery_assignments a ON a.job_id = j.id AND a.state = 'active'
		JOIN rider_live_locations rl ON rl.user_id = a.rider_user_id
		WHERE o.id = $1::uuid AND o.customer_user_id = $2::uuid
		  AND o.status NOT IN ('delivered', 'cancelled', 'rejected')
		  AND j.execution_state NOT IN ('delivered', 'returned', 'cancelled')`, orderID, customerID).
		Scan(&lat, &lng, &acc, &recordedAt)
	if errors.Is(err, sql.ErrNoRows) {
		writeErr(w, http.StatusNotFound, "NOT_FOUND", "Live rider location is not available for this order.")
		return
	}
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to load rider location.")
		return
	}
	writeOK(w, map[string]any{
		"order_id":        orderID,
		"latitude":        lat,
		"longitude":       lng,
		"accuracy_meters": acc,
		"recorded_at":     recordedAt,
	})
}

// HandleTransportBookingLocation returns live driver location for an active transport booking (LOC-04, Item 6).
func (s *Service) HandleTransportBookingLocation(w http.ResponseWriter, r *http.Request, userID string) {
	bookingID := r.PathValue("id")
	var lat, lng, acc float64
	var recordedAt time.Time
	err := s.db.QueryRowxContext(r.Context(), `
		SELECT rl.latitude, rl.longitude, rl.accuracy_meters, rl.recorded_at
		FROM transport_bookings tb
		JOIN rider_live_locations rl ON rl.user_id = tb.driver_user_id
		WHERE tb.id = $1::uuid
		  AND (tb.customer_user_id = $2::uuid OR tb.authorized_recipient_user_id = $2::uuid)
		  AND tb.status IN ('confirmed', 'arrived', 'in_progress')`, bookingID, userID).
		Scan(&lat, &lng, &acc, &recordedAt)
	if errors.Is(err, sql.ErrNoRows) {
		writeErr(w, http.StatusNotFound, "NOT_FOUND", "Live driver location is not available for this trip.")
		return
	}
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to load driver location.")
		return
	}
	writeOK(w, map[string]any{
		"booking_id":      bookingID,
		"latitude":        lat,
		"longitude":       lng,
		"accuracy_meters": acc,
		"recorded_at":     recordedAt,
	})
}

// PruneOldBreadcrumbs enforces bounded breadcrumb retention (Item 8).
func (s *Service) PruneOldBreadcrumbs(ctx context.Context, olderThan time.Duration) (int64, error) {
	if olderThan <= 0 {
		olderThan = 30 * 24 * time.Hour
	}
	res, err := s.db.ExecContext(ctx, `DELETE FROM location_breadcrumbs WHERE recorded_at < now() - ($1 * interval '1 second')`, int(olderThan.Seconds()))
	if err != nil {
		return 0, err
	}
	return res.RowsAffected()
}

type NearbyRider struct {
	UserID         string  `db:"user_id" json:"user_id"`
	Latitude       float64 `db:"latitude" json:"latitude"`
	Longitude      float64 `db:"longitude" json:"longitude"`
	DistanceMeters float64 `db:"distance_meters" json:"distance_meters"`
}

// FindNearbyRiders returns online riders within radiusMeters ordered by PostGIS distance (LOC-05).
func (s *Service) FindNearbyRiders(ctx context.Context, lat, lng, radiusMeters float64, limit int) ([]NearbyRider, error) {
	if limit <= 0 || limit > 50 {
		limit = 10
	}
	var out []NearbyRider
	err := s.db.SelectContext(ctx, &out, `
		SELECT rl.user_id::text, rl.latitude, rl.longitude,
		       ST_Distance(rl.location, ST_SetSRID(ST_MakePoint($2, $1), 4326)::geography) AS distance_meters
		FROM rider_live_locations rl
		JOIN rider_availability_sessions ra ON ra.rider_user_id = rl.user_id
		WHERE ra.is_online = true AND ra.lease_expires_at > now()
		  AND rl.recorded_at > now() - interval '2 minutes'
		  AND ST_DWithin(rl.location, ST_SetSRID(ST_MakePoint($2, $1), 4326)::geography, $3)
		ORDER BY distance_meters ASC
		LIMIT $4`, lat, lng, radiusMeters, limit)
	return out, err
}

// HandleEstimateETA computes road distance and ETA between two coordinates (LOC-05).
func (s *Service) HandleEstimateETA(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	fromLat, err1 := strconv.ParseFloat(q.Get("from_lat"), 64)
	fromLng, err2 := strconv.ParseFloat(q.Get("from_lng"), 64)
	toLat, err3 := strconv.ParseFloat(q.Get("to_lat"), 64)
	toLng, err4 := strconv.ParseFloat(q.Get("to_lng"), 64)
	if err1 != nil || err2 != nil || err3 != nil || err4 != nil || !ValidCoordinate(fromLat, fromLng) || !ValidCoordinate(toLat, toLng) {
		writeErr(w, http.StatusBadRequest, "VALIDATION_ERROR", "Valid from_lat, from_lng, to_lat, to_lng are required.")
		return
	}
	est, err := s.routesProvider.ComputeRoute(r.Context(), fromLat, fromLng, toLat, toLng)
	if err != nil {
		writeErr(w, http.StatusBadGateway, "ROUTE_ESTIMATE_FAILED", "Unable to compute route estimate.")
		return
	}
	etaMinutes := int(math.Ceil(float64(est.DurationSeconds) / 60.0))
	if etaMinutes < 1 {
		etaMinutes = 1
	}
	writeOK(w, map[string]any{
		"straight_distance_meters": math.Round(HaversineMeters(fromLat, fromLng, toLat, toLng)),
		"road_distance_meters":     math.Round(est.DistanceMeters),
		"eta_minutes":              etaMinutes,
		"source":                   est.Source,
	})
}

// CheckProximity implements handoverotp.LocationProximityChecker (LOC-06).
func (s *Service) CheckProximity(ctx context.Context, subjectType handoverotp.SubjectType, subjectID string, purpose handoverotp.Purpose, assigneeUserID string, gps handoverotp.GPSInput) (handoverotp.ProximityResult, error) {
	threshold := CustomerDeliveryRadiusMeter
	if purpose == handoverotp.PurposePickup || purpose == handoverotp.PurposeTripStart {
		threshold = MerchantPickupRadiusMeters
	}

	var lat, lng, acc float64
	if gps.Latitude != nil && gps.Longitude != nil && ValidCoordinate(*gps.Latitude, *gps.Longitude) {
		lat, lng = *gps.Latitude, *gps.Longitude
		if gps.AccuracyMeters != nil {
			acc = *gps.AccuracyMeters
		}
	} else {
		var recordedAt time.Time
		err := s.db.QueryRowxContext(ctx, `
			SELECT latitude, longitude, accuracy_meters, recorded_at
			FROM rider_live_locations WHERE user_id = $1::uuid`, assigneeUserID).
			Scan(&lat, &lng, &acc, &recordedAt)
		if err != nil {
			return handoverotp.ProximityResult{Checked: true, WithinRadius: false, ThresholdMeter: threshold, Reason: "no_live_location"}, nil
		}
		if time.Since(recordedAt) > MaxProximityFreshness {
			return handoverotp.ProximityResult{Checked: true, WithinRadius: false, ThresholdMeter: threshold, Reason: "stale_location"}, nil
		}
	}
	if acc > MaxProximityAccuracyMeters {
		return handoverotp.ProximityResult{Checked: true, WithinRadius: false, ThresholdMeter: threshold, Reason: "low_gps_accuracy"}, nil
	}

	targetLat, targetLng, found := s.lookupTargetPoint(ctx, subjectType, subjectID, purpose)
	if !found {
		return handoverotp.ProximityResult{Checked: false, WithinRadius: true, ThresholdMeter: threshold, Reason: "target_coordinates_unavailable"}, nil
	}
	dist := HaversineMeters(lat, lng, targetLat, targetLng)
	return handoverotp.ProximityResult{
		Checked:        true,
		WithinRadius:   dist <= threshold,
		DistanceMeters: math.Round(dist*10) / 10,
		ThresholdMeter: threshold,
	}, nil
}

func (s *Service) lookupTargetPoint(ctx context.Context, st handoverotp.SubjectType, subjectID string, purpose handoverotp.Purpose) (float64, float64, bool) {
	var lat, lng sql.NullFloat64
	if st == handoverotp.SubjectDeliveryJob {
		if purpose == handoverotp.PurposePickup {
			_ = s.db.QueryRowxContext(ctx, `
				SELECT ST_Y(b.location::geometry), ST_X(b.location::geometry)
				FROM delivery_jobs j JOIN businesses b ON b.id = j.business_id
				WHERE j.id = $1::uuid AND b.location IS NOT NULL`, subjectID).Scan(&lat, &lng)
		} else {
			_ = s.db.QueryRowxContext(ctx, `
				SELECT ST_Y(ca.location::geometry), ST_X(ca.location::geometry)
				FROM delivery_jobs j
				JOIN customer_orders o ON o.id = j.order_id
				JOIN customer_addresses ca ON ca.id = o.delivery_address_id
				WHERE j.id = $1::uuid AND ca.location IS NOT NULL`, subjectID).Scan(&lat, &lng)
		}
	} else if st == handoverotp.SubjectTransportBooking {
		col := "pickup_location"
		if purpose == handoverotp.PurposeGoodsHandover {
			col = "destination_location"
		}
		_ = s.db.QueryRowxContext(ctx, `
			SELECT ST_Y(`+col+`::geometry), ST_X(`+col+`::geometry)
			FROM transport_bookings WHERE id = $1::uuid AND `+col+` IS NOT NULL`, subjectID).Scan(&lat, &lng)
	}
	return lat.Float64, lng.Float64, lat.Valid && lng.Valid
}

func ValidCoordinate(lat, lng float64) bool {
	return !math.IsNaN(lat) && !math.IsNaN(lng) && lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180
}

func HaversineMeters(lat1, lng1, lat2, lng2 float64) float64 {
	const earthRadius = 6371000.0
	dLat := (lat2 - lat1) * math.Pi / 180.0
	dLng := (lng2 - lng1) * math.Pi / 180.0
	a := math.Sin(dLat/2)*math.Sin(dLat/2) +
		math.Cos(lat1*math.Pi/180.0)*math.Cos(lat2*math.Pi/180.0)*
			math.Sin(dLng/2)*math.Sin(dLng/2)
	return earthRadius * 2 * math.Atan2(math.Sqrt(a), math.Sqrt(1-a))
}

func EstimateRoadDistanceAndETA(lat1, lng1, lat2, lng2 float64) (float64, int) {
	roadMeters := HaversineMeters(lat1, lng1, lat2, lng2) * RoadDistanceFactor
	minutes := int(math.Ceil((roadMeters / 1000.0) / DefaultUrbanSpeedKmh * 60.0))
	if minutes < 1 {
		minutes = 1
	}
	return roadMeters, minutes
}

func writeOK(w http.ResponseWriter, data any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	_ = json.NewEncoder(w).Encode(map[string]any{"data": data})
}

func writeErr(w http.ResponseWriter, status int, code, msg string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]any{"error": map[string]any{"code": code, "message": msg}})
}

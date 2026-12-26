-- Migration 120: Location Intelligence & Real-Time GPS Tracking (LOC-02).
-- No PostgreSQL RLS is applied in this migration.

BEGIN;

CREATE TABLE IF NOT EXISTS rider_live_locations (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    location GEOGRAPHY(Point, 4326) NOT NULL,
    latitude DOUBLE PRECISION NOT NULL CHECK (latitude BETWEEN -90 AND 90),
    longitude DOUBLE PRECISION NOT NULL CHECK (longitude BETWEEN -180 AND 180),
    accuracy_meters DOUBLE PRECISION NOT NULL DEFAULT 0 CHECK (accuracy_meters >= 0),
    heading DOUBLE PRECISION NOT NULL DEFAULT 0,
    speed_mps DOUBLE PRECISION NOT NULL DEFAULT 0,
    subject_type TEXT CHECK (subject_type IS NULL OR subject_type IN ('delivery_job', 'transport_booking', 'service_request')),
    subject_id UUID,
    recorded_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS rider_live_locations_geog_idx
    ON rider_live_locations USING GIST (location);

CREATE INDEX IF NOT EXISTS rider_live_locations_updated_idx
    ON rider_live_locations (updated_at DESC);

CREATE TABLE IF NOT EXISTS location_breadcrumbs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    subject_type TEXT CHECK (subject_type IS NULL OR subject_type IN ('delivery_job', 'transport_booking', 'service_request')),
    subject_id UUID,
    location GEOGRAPHY(Point, 4326) NOT NULL,
    latitude DOUBLE PRECISION NOT NULL CHECK (latitude BETWEEN -90 AND 90),
    longitude DOUBLE PRECISION NOT NULL CHECK (longitude BETWEEN -180 AND 180),
    accuracy_meters DOUBLE PRECISION NOT NULL DEFAULT 0 CHECK (accuracy_meters >= 0),
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS location_breadcrumbs_subject_idx
    ON location_breadcrumbs (subject_type, subject_id, recorded_at DESC);

CREATE INDEX IF NOT EXISTS location_breadcrumbs_user_idx
    ON location_breadcrumbs (user_id, recorded_at DESC);

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'odsaathi_app') THEN
        GRANT SELECT, INSERT, UPDATE ON rider_live_locations TO odsaathi_app;
        GRANT SELECT, INSERT ON location_breadcrumbs TO odsaathi_app;
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'abashyaka_api') THEN
        GRANT SELECT, INSERT, UPDATE ON rider_live_locations TO abashyaka_api;
        GRANT SELECT, INSERT ON location_breadcrumbs TO abashyaka_api;
    END IF;
END $$;

COMMIT;

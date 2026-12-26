-- Migration 119: Category-specific completion OTP policy, authorized goods recipient,
-- and least-privilege runtime grants for handover verification tables.

BEGIN;

ALTER TABLE service_categories
    ADD COLUMN IF NOT EXISTS completion_otp_required BOOLEAN NOT NULL DEFAULT true;

ALTER TABLE service_requests
    ADD COLUMN IF NOT EXISTS completion_otp_required BOOLEAN NOT NULL DEFAULT true;

ALTER TABLE transport_bookings
    ADD COLUMN IF NOT EXISTS authorized_recipient_user_id UUID REFERENCES users(id) ON DELETE SET NULL;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'odsaathi_app') THEN
        GRANT SELECT, INSERT, UPDATE ON handover_verifications TO odsaathi_app;
        GRANT SELECT, INSERT ON handover_verification_events TO odsaathi_app;
        GRANT SELECT, INSERT, UPDATE ON handover_verification_exceptions TO odsaathi_app;
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'abashyaka_api') THEN
        GRANT SELECT, INSERT, UPDATE ON handover_verifications TO abashyaka_api;
        GRANT SELECT, INSERT ON handover_verification_events TO abashyaka_api;
        GRANT SELECT, INSERT, UPDATE ON handover_verification_exceptions TO abashyaka_api;
    END IF;
END $$;

COMMIT;

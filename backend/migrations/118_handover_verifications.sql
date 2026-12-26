-- Shared Handover & Completion Verification Engine schema (HOV-01).
-- Preserves 027_delivery_execution.sql (delivery_verification_codes) and all historical records.
-- No PostgreSQL RLS is applied in this migration.

CREATE TABLE handover_verifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    subject_type TEXT NOT NULL CHECK (subject_type IN ('delivery_job', 'transport_booking', 'service_request')),
    subject_id UUID NOT NULL,
    purpose TEXT NOT NULL CHECK (purpose IN ('pickup', 'delivery', 'trip_start', 'goods_handover', 'service_completion')),
    assignment_id UUID,
    assignee_user_id UUID REFERENCES users(id) ON DELETE RESTRICT,
    recipient_user_id UUID REFERENCES users(id) ON DELETE RESTRICT,
    key_version INT NOT NULL CHECK (key_version >= 1),
    code_hmac BYTEA NOT NULL CHECK (octet_length(code_hmac) = 32),
    code_ciphertext BYTEA NOT NULL CHECK (octet_length(code_ciphertext) >= 28),
    issued_by UUID REFERENCES users(id) ON DELETE SET NULL,
    issued_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL,
    attempts INT NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    max_attempts INT NOT NULL DEFAULT 5 CHECK (max_attempts BETWEEN 1 AND 20),
    lockout_count INT NOT NULL DEFAULT 0 CHECK (lockout_count >= 0),
    locked_until TIMESTAMPTZ,
    consumed_at TIMESTAMPTZ,
    consumed_by UUID REFERENCES users(id) ON DELETE SET NULL,
    invalidated_at TIMESTAMPTZ,
    invalidation_reason TEXT CHECK (invalidation_reason IS NULL OR char_length(invalidation_reason) BETWEEN 1 AND 250),
    gps_evidence JSONB,
    CHECK (expires_at > issued_at)
);

CREATE UNIQUE INDEX handover_verifications_one_open_per_subject_purpose
    ON handover_verifications(subject_type, subject_id, purpose)
    WHERE consumed_at IS NULL AND invalidated_at IS NULL;

CREATE INDEX handover_verifications_subject_lookup_idx
    ON handover_verifications(subject_type, subject_id, purpose, issued_at DESC);

CREATE INDEX handover_verifications_expiry_idx
    ON handover_verifications(expires_at)
    WHERE consumed_at IS NULL AND invalidated_at IS NULL;

CREATE TABLE handover_verification_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    verification_id UUID REFERENCES handover_verifications(id) ON DELETE RESTRICT,
    subject_type TEXT NOT NULL CHECK (subject_type IN ('delivery_job', 'transport_booking', 'service_request')),
    subject_id UUID NOT NULL,
    purpose TEXT NOT NULL CHECK (purpose IN ('pickup', 'delivery', 'trip_start', 'goods_handover', 'service_completion')),
    actor_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    actor_role TEXT NOT NULL CHECK (actor_role IN ('merchant', 'customer', 'rider', 'driver', 'provider', 'admin', 'system')),
    event_type TEXT NOT NULL CHECK (char_length(event_type) BETWEEN 2 AND 80),
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX handover_verification_events_subject_idx
    ON handover_verification_events(subject_type, subject_id, created_at, id);

CREATE OR REPLACE FUNCTION prevent_handover_verification_event_mutation()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'handover verification events are append-only';
END;
$$;

CREATE TRIGGER handover_verification_events_immutable
    BEFORE UPDATE OR DELETE ON handover_verification_events
    FOR EACH ROW EXECUTE FUNCTION prevent_handover_verification_event_mutation();

-- Controlled exception-resolution workflow with maker-checker separation (HOV-04).
CREATE TABLE handover_verification_exceptions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    subject_type TEXT NOT NULL CHECK (subject_type IN ('delivery_job', 'transport_booking', 'service_request')),
    subject_id UUID NOT NULL,
    purpose TEXT NOT NULL CHECK (purpose IN ('pickup', 'delivery', 'trip_start', 'goods_handover', 'service_completion')),
    verification_id UUID REFERENCES handover_verifications(id) ON DELETE RESTRICT,
    requested_by UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    reason TEXT NOT NULL CHECK (char_length(btrim(reason)) BETWEEN 10 AND 500),
    evidence JSONB NOT NULL DEFAULT '{}'::jsonb,
    high_risk BOOLEAN NOT NULL DEFAULT false,
    status TEXT NOT NULL DEFAULT 'pending_approval' CHECK (status IN ('pending_approval', 'approved', 'rejected')),
    approved_by UUID REFERENCES users(id) ON DELETE RESTRICT,
    decision_notes TEXT CHECK (decision_notes IS NULL OR char_length(btrim(decision_notes)) BETWEEN 5 AND 500),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    decided_at TIMESTAMPTZ,
    CHECK (approved_by IS NULL OR approved_by <> requested_by)
);

CREATE INDEX handover_verification_exceptions_subject_idx
    ON handover_verification_exceptions(subject_type, subject_id, status, created_at DESC);

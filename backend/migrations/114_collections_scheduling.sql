-- Migration 114: experience collections scheduling window (Phase 9B.8A).
-- NULL starts_at/ends_at means unbounded (existing rows unaffected).

BEGIN;

ALTER TABLE public.experience_collections ADD COLUMN IF NOT EXISTS starts_at TIMESTAMPTZ;
ALTER TABLE public.experience_collections ADD COLUMN IF NOT EXISTS ends_at TIMESTAMPTZ;
ALTER TABLE public.experience_collections ADD CONSTRAINT experience_collections_schedule_window
    CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at > starts_at);
CREATE INDEX IF NOT EXISTS experience_collections_window_idx
    ON public.experience_collections (is_active, starts_at, ends_at);

COMMIT;

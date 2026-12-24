-- Migration 108: provisioning repair for migration 091 (Phase 9B.6).
--
-- 091 originally selected from public.commercial_commission_policies, a
-- relation that never existed (the real table is public.commercial_policies,
-- migration 059), and omitted the NOT NULL approval_reference required by
-- the QA enrollment tables (077/081). Databases provisioned through the
-- isolated replay candidate therefore enrolled nothing explicitly.
--
-- This forward fix (091 itself is also corrected for fresh replays):
--   1. re-runs both enrollments idempotently against commercial_policies;
--   2. exposes commercial_commission_policies as a compatibility VIEW for
--      any tooling written against the old (wrong) name.
-- Note: the preserved enhancement branch's draft 108 renumbers on revival.

BEGIN;

INSERT INTO public.qa_worker_receipt_allocation_policies (commercial_policy_id, approval_reference)
SELECT id, 'PHASE7A-QA-ENROLL-091'
FROM public.commercial_policies
WHERE id = 'f40a0000-0000-4000-8000-000000000301'
ON CONFLICT (commercial_policy_id) DO NOTHING;

INSERT INTO public.qa_cod_accounting_policies (commercial_policy_id, approval_reference)
SELECT id, 'PHASE7A-QA-ENROLL-091'
FROM public.commercial_policies
WHERE id = 'f40a0000-0000-4000-8000-000000000301'
ON CONFLICT (commercial_policy_id) DO NOTHING;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_class
        WHERE relname = 'commercial_commission_policies'
          AND relnamespace = 'public'::regnamespace
    ) THEN
        CREATE VIEW public.commercial_commission_policies AS
            SELECT * FROM public.commercial_policies;
    END IF;
END $$;

COMMIT;

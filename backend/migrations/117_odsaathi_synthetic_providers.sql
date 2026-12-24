BEGIN;

-- Preserve historical evidence and allow the new synthetic providers for new writes.
DO $migration$
DECLARE
    item record;
    prior_check text;
BEGIN
    FOR item IN SELECT * FROM (VALUES
        ('payment_provider_events', 'payment_provider_events_provider_check', 'odsaathi_sandbox'),
        ('payment_reconciliation_events', 'payment_reconciliation_events_provider_check', 'odsaathi_sandbox'),
        ('payment_refunds', 'payment_refunds_provider_check', 'odsaathi_sandbox'),
        ('payout_transfer_attempts', 'payout_transfer_attempts_provider_check', 'odsaathi_qa_payout')
    ) AS checks(table_name, constraint_name, provider_name)
    LOOP
        SELECT pg_catalog.pg_get_expr(c.conbin, c.conrelid) INTO STRICT prior_check
        FROM pg_catalog.pg_constraint c
        WHERE c.conrelid = pg_catalog.format('public.%I', item.table_name)::regclass
          AND c.conname = item.constraint_name AND c.contype = 'c';

        EXECUTE pg_catalog.format(
            'ALTER TABLE public.%I DROP CONSTRAINT %I, ADD CONSTRAINT %I CHECK ((%s) OR provider = %L)',
            item.table_name, item.constraint_name, item.constraint_name, prior_check, item.provider_name);
    END LOOP;
END
$migration$;

ALTER TABLE public.payment_refunds ALTER COLUMN provider SET DEFAULT 'odsaathi_sandbox';

-- Change only the provider predicates in the existing guards and accounting routines.
DO $migration$
DECLARE
    routine text;
    original text;
    revised text;
BEGIN
    FOREACH routine IN ARRAY ARRAY[
        'public.protect_payment_attempt_identity()',
        'public.protect_payment_refund()',
        'public.process_qa_merchant_accounting()',
        'public.qa_component_refund_plan(uuid,uuid)',
        'public.qa_full_merchant_refund_document(uuid,uuid)',
        'public.system_receipt_allocation_lines(uuid)'
    ]
    LOOP
        original := pg_catalog.pg_get_functiondef(routine::regprocedure);
        revised := replace(original, 'a.provider=''abashyaka_sandbox''',
                           'a.provider IN (''abashyaka_sandbox'', ''odsaathi_sandbox'')');
        revised := replace(revised, 'NEW.provider <> ''abashyaka_sandbox''',
                           'NEW.provider NOT IN (''abashyaka_sandbox'', ''odsaathi_sandbox'')');
        IF revised = original THEN
            RAISE EXCEPTION 'Expected sandbox provider predicate in %', routine;
        END IF;
        EXECUTE revised;
    END LOOP;
END
$migration$;

COMMIT;

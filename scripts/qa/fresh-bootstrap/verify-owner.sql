BEGIN;
DO $$
DECLARE
    administrator uuid;
    reviewer uuid;
    profile uuid;
    tax_rule uuid;
BEGIN
    IF (SELECT count(*) FROM pg_extension WHERE extname IN ('postgis','pgcrypto','pg_trgm')) <> 3
       OR to_regclass('abashyaka_qa_replay_audit.receipts') IS NOT NULL THEN
        RAISE EXCEPTION 'Unexpected extensions or replay audit schema';
    END IF;
    IF EXISTS (
        SELECT 1 FROM public.financial_feature_config f
        CROSS JOIN LATERAL jsonb_each(to_jsonb(f)) AS entry(key, value)
        WHERE key <> 'singleton' AND value = 'true'::jsonb
    ) OR EXISTS (
        SELECT 1 FROM public.platform_delivery_localities
        WHERE is_active OR delivery_enabled OR customer_registration_enabled OR launch_status <> 'inactive'
    ) OR EXISTS (SELECT 1 FROM public.transport_policies WHERE booking_enabled) THEN
        RAISE EXCEPTION 'Expected finance and service activation to be off';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.categories WHERE slug='fashion' AND name='Fashion')
       OR NOT EXISTS (SELECT 1 FROM public.platform_districts WHERE slug='cuttack')
       OR NOT EXISTS (SELECT 1 FROM public.platform_districts WHERE slug='jajpur') THEN
        RAISE EXCEPTION 'Expected category and district masters';
    END IF;

    -- Exercise the first-admin data model without committing an identity or credentials.
    INSERT INTO public.users(phone_e164, display_name)
        VALUES ('+919000000001', 'Disposable bootstrap verification') RETURNING id INTO administrator;
    INSERT INTO public.user_roles(user_id,role) VALUES (administrator,'admin');
    IF (SELECT array_agg(role) FROM public.user_roles WHERE user_id=administrator)
        IS DISTINCT FROM ARRAY['admin']::text[] THEN
        RAISE EXCEPTION 'Unexpected administrator role assignment';
    END IF;

    INSERT INTO public.users(phone_e164, display_name)
        VALUES ('+919000000003', 'Disposable bootstrap reviewer') RETURNING id INTO reviewer;
    INSERT INTO public.user_roles(user_id,role) VALUES (reviewer,'admin');
    INSERT INTO public.platform_legal_profiles
        (legal_name, trade_name, entity_type, registered_address, state_code, created_by, is_synthetic_profile)
        VALUES ('ABASHYAKA','OdSaathi','other','Disposable validation address','21',administrator,true)
        RETURNING id INTO profile;
    INSERT INTO public.tax_hsn_sac_master(code, code_type, description, default_gst_bps, created_by)
        VALUES ('000000','HSN','Disposable validation classification',0,administrator);
    INSERT INTO public.tax_rules(rule_name, scope_type, gst_rate_bps, created_by)
        VALUES ('Disposable validation rule','global',0,administrator) RETURNING id INTO tax_rule;

    BEGIN
        UPDATE public.platform_legal_profiles SET status='approved', approved_by=administrator,
            approved_at=now() WHERE id=profile;
        RAISE EXCEPTION 'The profile creator could approve their own submission';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE public.tax_rules SET status='approved', approved_by=administrator,
            approved_at=now() WHERE id=tax_rule;
        RAISE EXCEPTION 'The tax rule creator could approve their own submission';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    UPDATE public.platform_legal_profiles SET status='approved', approved_by=reviewer,
        approved_at=now() WHERE id=profile;
    UPDATE public.tax_rules SET status='approved', approved_by=reviewer,
        approved_at=now() WHERE id=tax_rule;
END
$$;
ROLLBACK;
SELECT 'PASS: first-admin assignment and legal and tax approval constraints, rolled back.';

BEGIN;
DO $$
BEGIN
    IF current_user <> 'odsaathi_app' OR current_database() <> 'odsaathi'
       OR NOT pg_has_role(current_user, 'abashyaka_api', 'MEMBER')
       OR pg_has_role(current_user, 'abashyaka_accounting_writer', 'MEMBER')
       OR pg_has_role(current_user, 'abashyaka_cod_projection_writer', 'MEMBER')
       OR has_schema_privilege(current_user, 'public', 'CREATE')
       OR has_database_privilege(current_user, current_database(), 'CREATE,TEMP')
       OR EXISTS (SELECT 1 FROM pg_roles WHERE rolname=current_user
                  AND (rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls)) THEN
        RAISE EXCEPTION 'Unexpected runtime login or role privileges';
    END IF;

    PERFORM slug FROM public.categories WHERE slug='grocery';
    PERFORM customer_status FROM public.customer_cod_payment_projection LIMIT 1;
    PERFORM oid FROM pg_catalog.pg_extension WHERE extname='postgis';
    INSERT INTO public.users(phone_e164, display_name)
        VALUES ('+919000000002', 'Disposable permission verification');

    BEGIN
        PERFORM source_collection_id FROM public.customer_cod_payment_projection LIMIT 1;
        RAISE EXCEPTION 'Restricted COD source identifier was readable';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        UPDATE public.customer_cod_payment_projection SET customer_status='under_review' WHERE false;
        RAISE EXCEPTION 'COD projection was directly writable';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        UPDATE public.financial_feature_config SET real_money_enabled=true WHERE false;
        RAISE EXCEPTION 'The runtime login could enable real money';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        DELETE FROM public.financial_journals WHERE false;
        RAISE EXCEPTION 'The runtime login could delete journals';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$$;
ROLLBACK;
SELECT 'PASS: actual runtime login, inherited column access, denied privileged writes and rollback.';

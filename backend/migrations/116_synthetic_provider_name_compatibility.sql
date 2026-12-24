BEGIN;

-- Keep every previously accepted provider value: historical events and
-- refunds remain immutable and must still satisfy their original checks.
-- Extend only the four affected checks with the current synthetic providers.
DO $migration$
DECLARE
  item record;
  old_expression text;
BEGIN
  FOR item IN SELECT * FROM (VALUES
    ('payment_provider_events', 'payment_provider_events_provider_check', 'abashyaka_sandbox'),
    ('payment_reconciliation_events', 'payment_reconciliation_events_provider_check', 'abashyaka_sandbox'),
    ('payment_refunds', 'payment_refunds_provider_check', 'abashyaka_sandbox'),
    ('payout_transfer_attempts', 'payout_transfer_attempts_provider_check', 'abashyaka_qa_payout')
  ) AS checks(table_name, constraint_name, provider_name)
  LOOP
    SELECT pg_catalog.pg_get_expr(c.conbin, c.conrelid)
      INTO STRICT old_expression
      FROM pg_catalog.pg_constraint c
      JOIN pg_catalog.pg_class t ON t.oid = c.conrelid
      JOIN pg_catalog.pg_namespace n ON n.oid = t.relnamespace
     WHERE n.nspname = 'public' AND t.relname = item.table_name
       AND c.conname = item.constraint_name AND c.contype = 'c';

    EXECUTE pg_catalog.format(
      'ALTER TABLE public.%I DROP CONSTRAINT %I, ADD CONSTRAINT %I CHECK ((%s) OR provider = %L)',
      item.table_name, item.constraint_name, item.constraint_name,
      old_expression, item.provider_name);
  END LOOP;
END
$migration$;

ALTER TABLE public.payment_refunds ALTER COLUMN provider SET DEFAULT 'abashyaka_sandbox';


-- Refuse drift before replacing the six existing provider guards.
DO $preflight$
BEGIN
  IF pg_catalog.md5(pg_catalog.pg_get_functiondef('public.protect_payment_attempt_identity()'::pg_catalog.regprocedure)) <> '4e80d1a3343f260fb85edd270bf29b64' THEN RAISE EXCEPTION 'unexpected provider guard definition: protect_payment_attempt_identity'; END IF;
  IF pg_catalog.md5(pg_catalog.pg_get_functiondef('public.protect_payment_refund()'::pg_catalog.regprocedure)) <> '43c2d45e40108b1402a60dbb0ed204a3' THEN RAISE EXCEPTION 'unexpected provider guard definition: protect_payment_refund'; END IF;
  IF pg_catalog.md5(pg_catalog.pg_get_functiondef('public.process_qa_merchant_accounting()'::pg_catalog.regprocedure)) <> '0a42b2b5b2667711c1099252c8af5eef' THEN RAISE EXCEPTION 'unexpected provider guard definition: process_qa_merchant_accounting'; END IF;
  IF pg_catalog.md5(pg_catalog.pg_get_functiondef('public.qa_component_refund_plan(uuid, uuid)'::pg_catalog.regprocedure)) <> '43a55e9cc2e1209b24d534aeccc81851' THEN RAISE EXCEPTION 'unexpected provider guard definition: qa_component_refund_plan'; END IF;
  IF pg_catalog.md5(pg_catalog.pg_get_functiondef('public.qa_full_merchant_refund_document(uuid, uuid)'::pg_catalog.regprocedure)) <> '3a80904b633a844c64aa561e62acb794' THEN RAISE EXCEPTION 'unexpected provider guard definition: qa_full_merchant_refund_document'; END IF;
  IF pg_catalog.md5(pg_catalog.pg_get_functiondef('public.system_receipt_allocation_lines(uuid)'::pg_catalog.regprocedure)) <> '8c93481ea1460175a198a719f512457d' THEN RAISE EXCEPTION 'unexpected provider guard definition: system_receipt_allocation_lines'; END IF;
END
$preflight$;

CREATE OR REPLACE FUNCTION public.protect_payment_attempt_identity()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE intent_amount BIGINT; intent_currency CHAR(3); allowed_transition BOOLEAN; attempts_enabled BOOLEAN;
BEGIN
    IF TG_OP='DELETE' THEN RAISE EXCEPTION 'payment attempts cannot be deleted'; END IF;
    IF TG_OP='UPDATE' THEN
        IF (NEW.id,NEW.payment_intent_id,NEW.attempt_number,NEW.provider,NEW.amount_minor,NEW.currency,NEW.provider_idempotency_key,NEW.expires_at,NEW.created_at)
           IS DISTINCT FROM (OLD.id,OLD.payment_intent_id,OLD.attempt_number,OLD.provider,OLD.amount_minor,OLD.currency,OLD.provider_idempotency_key,OLD.expires_at,OLD.created_at)
           OR (OLD.provider_reference IS NOT NULL AND NEW.provider_reference IS DISTINCT FROM OLD.provider_reference) THEN
            RAISE EXCEPTION 'payment attempt identity is immutable';
        END IF;
        allowed_transition := CASE OLD.status
            WHEN 'initialized' THEN NEW.status IN ('session_created','pending','failed','reconciliation_required')
            WHEN 'session_created' THEN NEW.status IN ('pending','succeeded','failed','expired','reconciliation_required')
            WHEN 'pending' THEN NEW.status IN ('succeeded','failed','expired','reconciliation_required')
            WHEN 'failed' THEN NEW.status IN ('succeeded','reconciliation_required')
            WHEN 'expired' THEN NEW.status IN ('succeeded','reconciliation_required')
            WHEN 'reconciliation_required' THEN NEW.status IN ('session_created','succeeded','failed','expired')
            ELSE false
        END;
        IF NOT allowed_transition OR NEW.updated_at < OLD.updated_at THEN RAISE EXCEPTION 'invalid payment attempt state transition'; END IF;
        RETURN NEW;
    END IF;
    SELECT payment_attempt_creation_enabled AND sandbox_payment_enabled AND NOT upi_enabled AND NOT real_money_enabled
      INTO attempts_enabled FROM financial_feature_config WHERE singleton=true FOR SHARE;
    IF NOT COALESCE(attempts_enabled,false) THEN RAISE EXCEPTION 'sandbox payment attempts are disabled'; END IF;
    SELECT amount_minor,currency INTO intent_amount,intent_currency FROM payment_intents WHERE id=NEW.payment_intent_id;
    IF NOT FOUND OR NEW.amount_minor <> intent_amount OR NEW.currency <> intent_currency THEN RAISE EXCEPTION 'payment attempt must match immutable intent'; END IF;
    IF NEW.provider <> 'abashyaka_sandbox' THEN RAISE EXCEPTION 'provider is not allowlisted for sandbox'; END IF;
    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.protect_payment_refund()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE refunded BIGINT; captured BIGINT; allowed BOOLEAN;
BEGIN
    IF TG_OP='DELETE' THEN RAISE EXCEPTION 'refund records cannot be deleted'; END IF;
    IF TG_OP='INSERT' THEN
        IF NEW.status <> 'requested' OR NEW.approved_by IS NOT NULL OR NEW.provider_reference IS NOT NULL OR NEW.financial_journal_id IS NOT NULL THEN
            RAISE EXCEPTION 'refund requests must start in requested state';
        END IF;
        SELECT a.amount_minor INTO captured FROM payment_attempts a JOIN payment_intents i ON i.id=a.payment_intent_id
          JOIN customer_orders o ON o.id=i.order_id
          WHERE a.id=NEW.payment_attempt_id AND a.payment_intent_id=NEW.payment_intent_id AND i.order_id=NEW.order_id
            AND i.customer_user_id=NEW.customer_user_id AND o.customer_user_id=NEW.customer_user_id
            AND (
              o.order_source='platform_catalog'
              OR (
                o.order_source IN ('merchant','merchant_catalog')
                AND EXISTS (SELECT 1 FROM businesses b WHERE b.id=o.business_id AND b.is_synthetic=true)
              )
            )
            AND o.payment_status='paid' AND a.status='succeeded' AND a.provider='abashyaka_sandbox';
        IF NOT FOUND OR NEW.amount_minor > captured THEN RAISE EXCEPTION 'refund request exceeds a verified sandbox capture'; END IF;
        SELECT sandbox_payment_enabled AND financial_posting_enabled AND NOT upi_enabled AND NOT cod_enabled AND NOT merchant_settlement_enabled AND NOT real_money_enabled
          INTO allowed FROM financial_feature_config WHERE singleton=true;
        IF NOT COALESCE(allowed,false) THEN RAISE EXCEPTION 'sandbox refund requests are disabled'; END IF;
        RETURN NEW;
    END IF;
    IF (NEW.id,NEW.payment_intent_id,NEW.payment_attempt_id,NEW.order_id,NEW.customer_user_id,NEW.amount_minor,NEW.currency,NEW.reason_code,NEW.idempotency_key,NEW.request_fingerprint,NEW.requested_by,NEW.created_at)
       IS DISTINCT FROM (OLD.id,OLD.payment_intent_id,OLD.payment_attempt_id,OLD.order_id,OLD.customer_user_id,OLD.amount_minor,OLD.currency,OLD.reason_code,OLD.idempotency_key,OLD.request_fingerprint,OLD.requested_by,OLD.created_at) THEN
        RAISE EXCEPTION 'refund request identity is immutable';
    END IF;
    IF OLD.approved_by IS NOT NULL AND NEW.approved_by IS DISTINCT FROM OLD.approved_by THEN RAISE EXCEPTION 'refund approver is immutable'; END IF;
    IF OLD.provider_reference IS NOT NULL AND NEW.provider_reference IS DISTINCT FROM OLD.provider_reference THEN RAISE EXCEPTION 'provider refund reference is immutable'; END IF;
    IF OLD.financial_journal_id IS NOT NULL AND NEW.financial_journal_id IS DISTINCT FROM OLD.financial_journal_id THEN RAISE EXCEPTION 'refund journal reference is immutable'; END IF;
    IF NOT ((OLD.status='requested' AND NEW.status IN ('approved','rejected')) OR
            (OLD.status='approved' AND NEW.status IN ('processing','reconciliation_required')) OR
            (OLD.status='processing' AND NEW.status IN ('succeeded','failed','reconciliation_required')) OR
            (OLD.status='failed' AND NEW.status='succeeded') OR
            (OLD.status='reconciliation_required' AND NEW.status IN ('processing','succeeded','failed')))
       THEN RAISE EXCEPTION 'invalid refund state transition'; END IF;
    IF NEW.status='approved' AND (NEW.approved_by IS NULL OR NEW.approved_by=NEW.requested_by) THEN RAISE EXCEPTION 'refund approval requires a different finance principal'; END IF;
    IF NEW.status='succeeded' AND (NEW.provider_event_id IS NULL OR NEW.financial_journal_id IS NULL) THEN RAISE EXCEPTION 'verified refund success requires provider event and journal'; END IF;
    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.process_qa_merchant_accounting()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
DECLARE
    work public.qa_fulfillment_accounting_events%ROWTYPE;
    terms RECORD;
    evidence_id UUID;
    evidence_type TEXT;
    payment_source TEXT;
    journal UUID;
    commission BIGINT;
    commission_gst BIGINT;
    tcs BIGINT;
    tds BIGINT;
    payable BIGINT;
    product_gst BIGINT;
    refund_parts BIGINT[];
    refunded_supply BIGINT;
    failure TEXT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.financial_feature_config f WHERE f.singleton AND f.financial_posting_enabled
        AND (f.sandbox_payment_enabled OR f.sandbox_cod_enabled) AND f.sandbox_merchant_settlement_enabled
        AND NOT (f.upi_enabled OR f.cod_enabled OR f.merchant_settlement_enabled OR f.payout_enabled
                 OR f.real_money_enabled OR f.statutory_tax_enabled OR f.statutory_billing_enabled)) THEN
        RETURN 'disabled';
    END IF;
    -- Refund confirmation takes the order lock before it can update the event.
    -- Claim in the same order and skip orders with an in-flight transaction.
    SELECT e.* INTO work FROM public.qa_fulfillment_accounting_events e
    JOIN public.customer_orders o ON o.id=e.order_id
    WHERE e.processing_state='pending' AND e.next_attempt_at<=clock_timestamp()
      AND EXISTS (SELECT 1 FROM public.financial_feature_config f WHERE f.singleton AND ((o.payment_method='upi' AND f.sandbox_payment_enabled) OR
                (o.payment_method='cash_on_delivery' AND f.sandbox_cod_enabled)))
      AND (o.payment_method<>'cash_on_delivery' OR EXISTS (
          SELECT 1 FROM public.order_tax_snapshots s
          JOIN public.checkout_commercial_terms c ON c.checkout_tax_snapshot_id=s.quote_snapshot_id
          JOIN public.qa_cod_accounting_policies p ON p.commercial_policy_id=c.commercial_commission_policy_id
          WHERE s.order_id=o.id))
    ORDER BY e.next_attempt_at,e.order_id LIMIT 1 FOR UPDATE OF o SKIP LOCKED;
    IF NOT FOUND THEN RETURN 'idle'; END IF;

    SELECT e.* INTO work FROM public.qa_fulfillment_accounting_events e
    WHERE e.order_id=work.order_id AND e.processing_state='pending'
      AND e.next_attempt_at<=clock_timestamp()
    FOR UPDATE;
    IF NOT FOUND THEN RETURN 'idle'; END IF;

    BEGIN
        SELECT o.business_id,o.payment_method,s.id AS snapshot_id,s.grand_total_minor,
               s.item_gross_minor-s.merchant_discount_minor AS supply,
               s.merchant_discount_minor,s.platform_discount_minor,
               c.commission_policy_id,c.commission_policy_version,c.commercial_commission_policy_id,
               c.commercial_rate_bps,c.commercial_flat_minor,c.commission_gst_bps
        INTO terms
        FROM public.customer_orders o JOIN public.businesses b ON b.id=o.business_id AND b.is_synthetic
        JOIN public.order_tax_snapshots s ON s.order_id=o.id AND s.seller_business_id=b.id
             AND s.customer_user_id=o.customer_user_id AND s.is_synthetic_qa AND s.currency='INR'
        JOIN public.checkout_tax_snapshots q ON q.id=s.quote_snapshot_id AND q.seller_business_id=b.id
             AND q.customer_user_id=o.customer_user_id AND q.is_synthetic_qa AND q.currency='INR'
        JOIN public.checkout_commercial_terms c ON c.checkout_tax_snapshot_id=q.id
        JOIN public.delivery_execution_events e ON e.id=work.fulfillment_event_id AND e.event_type='customer_otp_verified'
             AND e.actor_type='rider' AND e.from_state='en_route' AND e.to_state='delivered'
        JOIN public.delivery_jobs j ON j.id=e.job_id AND j.order_id=o.id AND j.business_id=b.id AND j.execution_state='delivered'
        WHERE o.id=work.order_id AND o.status='delivered' AND o.currency='INR'
          AND o.order_source IN ('merchant','merchant_catalog') AND o.payment_method IN ('upi','cash_on_delivery')
          AND c.commission_policy_id IS NOT NULL AND c.commercial_commission_policy_id IS NOT NULL
          AND EXISTS (SELECT 1 FROM public.delivery_verification_codes v WHERE v.job_id=j.id
              AND v.purpose='delivery' AND v.consumed_at IS NOT NULL)
          AND EXISTS (SELECT 1 FROM public.delivery_assignments a WHERE a.job_id=j.id
              AND a.rider_user_id=e.actor_user_id AND a.state='released');

        IF NOT FOUND THEN
            failure := 'unsupported_order_or_missing_pinned_terms';
        ELSIF EXISTS (SELECT 1 FROM public.merchant_payable_snapshots p WHERE p.order_id=work.order_id) THEN
            failure := 'existing_merchant_recognition';
        ELSIF EXISTS (
            SELECT 1 FROM public.payment_refunds r WHERE r.order_id=work.order_id AND r.status<>'rejected'
              AND (r.status<>'succeeded' OR NOT EXISTS (
                  SELECT 1 FROM public.payment_provider_events e
                  WHERE e.refund_id=r.id AND e.event_type='refund.succeeded' AND e.processing_state='processed'
                    AND e.financial_journal_id=r.financial_journal_id AND e.amount_minor=r.amount_minor AND e.currency=r.currency
              ))
        ) THEN
            failure := 'refund_requires_review';
        ELSE
            IF EXISTS (SELECT 1 FROM public.payment_refunds r WHERE r.order_id=work.order_id AND r.status='succeeded') THEN
                refund_parts := public.qa_pre_recognition_refund_components(work.order_id,NULL);
                IF refund_parts IS NULL THEN
                    failure := 'refund_requires_review';
                ELSE
                    refunded_supply := refund_parts[1]+refund_parts[2]+refund_parts[3]+refund_parts[4];
                    IF refunded_supply>=terms.supply OR
                        (SELECT sum(x) FROM unnest(refund_parts) x) <>
                            (SELECT sum(r.amount_minor) FROM public.payment_refunds r WHERE r.order_id=work.order_id AND r.status='succeeded')
                        OR refunded_supply <> (SELECT COALESCE(sum(d.grand_total_minor),0) FROM public.billing_documents d
                             WHERE d.order_id=work.order_id AND d.document_type='credit_note' AND d.status='issued')
                        OR refund_parts[4] <> (SELECT COALESCE(sum(t.total_tcs_minor),0) FROM public.gst_tcs_entries t
                             WHERE t.order_id=work.order_id AND t.entry_type='refund_reversal') THEN
                        failure := 'refund_requires_review';
                    END IF;
                END IF;
            END IF;
            IF failure IS NOT NULL THEN
                UPDATE public.qa_fulfillment_accounting_events
                SET processing_state='failed',attempts=attempts+1,last_failure_code=failure
                WHERE order_id=work.order_id;
                RETURN 'deferred';
            END IF;
            IF terms.payment_method='cash_on_delivery' THEN
                evidence_type := 'verified_cod_collection';
                payment_source := 'synthetic_cod_collection';
                SELECT c.collection_id INTO evidence_id
                FROM public.qa_verified_cod_receipt(work.order_id,work.fulfillment_event_id) c
                WHERE c.amount_minor=terms.grand_total_minor;
            ELSE
                evidence_type := 'verified_payment_capture';
                payment_source := 'sandbox_upi_capture';
                SELECT a.id INTO evidence_id
            FROM public.payment_intents i JOIN public.payment_attempts a ON a.payment_intent_id=i.id
            JOIN public.financial_journals j ON j.source_type='sandbox_payment_capture' AND j.source_id=a.id::text
                AND j.source_event='verified_capture' AND j.status='posted'
            JOIN public.customer_orders o ON o.id=i.order_id AND o.customer_user_id=i.customer_user_id AND o.payment_status='paid'
            WHERE i.order_id=work.order_id AND i.currency='INR' AND i.amount_minor=terms.grand_total_minor
              AND a.status='succeeded' AND a.provider='abashyaka_sandbox'
              AND a.currency=i.currency AND a.amount_minor=i.amount_minor
              AND NOT EXISTS (SELECT 1 FROM public.payment_attempts x JOIN public.payment_intents y ON y.id=x.payment_intent_id
                              WHERE y.order_id=i.order_id AND x.status='succeeded' AND x.id<>a.id);
            END IF;
            IF evidence_id IS NULL THEN
                failure := CASE WHEN terms.payment_method='cash_on_delivery' THEN 'verified_cod_collection_pending'
                                ELSE 'verified_capture_pending' END;
            ELSE
                -- Same half-up commission and GST math as the manual version 2 accrual.
                commission := round(terms.supply::numeric * terms.commercial_rate_bps / 10000)::bigint + terms.commercial_flat_minor;
                commission_gst := round(commission::numeric * terms.commission_gst_bps / 10000)::bigint;
                SELECT COALESCE(sum(CASE WHEN entry_type='deduction' THEN total_tcs_minor ELSE -total_tcs_minor END),0) INTO tcs
                FROM public.gst_tcs_entries WHERE order_id=work.order_id AND business_id=terms.business_id AND is_synthetic_qa;
                SELECT COALESCE(sum(tds_amount_minor),0) INTO tds FROM public.income_tax_tds_entries
                WHERE order_id=work.order_id AND business_id=terms.business_id AND is_synthetic_qa
                    AND source_event_type=evidence_type AND source_event_id=evidence_id AND entry_type='deduction';
                SELECT COALESCE(sum(cgst_minor+sgst_minor+igst_minor+cess_minor),0) INTO product_gst
                FROM public.order_line_tax_components WHERE order_snapshot_id=terms.snapshot_id AND liability_owner='merchant';
                IF refund_parts IS NOT NULL THEN
                    terms.supply := terms.supply-refunded_supply;
                    terms.grand_total_minor := terms.grand_total_minor-(SELECT sum(x) FROM unnest(refund_parts) x);
                    commission := commission-refund_parts[2];
                    commission_gst := commission_gst-refund_parts[3];
                    product_gst := product_gst-(SELECT COALESCE(sum(d.total_tax_minor),0) FROM public.billing_documents d
                        WHERE d.order_id=work.order_id AND d.document_type='credit_note' AND d.status='issued');
                END IF;
                payable := terms.supply-commission-commission_gst-tcs-tds;

                IF terms.supply<=0 OR payable<0 OR tcs<0 OR tds<0 OR commission<0 OR commission_gst<0 OR product_gst<0 THEN
                    failure := 'invalid_pinned_payable';
                ELSE
                    INSERT INTO public.financial_journals(currency,source_type,source_id,source_event,idempotency_key,
                        request_fingerprint,description,reason,system_actor)
                    VALUES('INR','merchant_payable_accrual',work.order_id::text,'delivered_payment_verified','merchant-payable:'||work.order_id,
                        sha256(convert_to(concat_ws(':',work.fulfillment_event_id,evidence_id,terms.commercial_commission_policy_id,
                            terms.supply,commission,commission_gst,tcs,tds,payable),'UTF8')),
                        'Recognize synthetic merchant payable','Verified fulfillment and synthetic customer receipt','qa_accounting')
                    RETURNING id INTO journal;
                    INSERT INTO public.financial_postings(journal_id,account_id,currency,side,amount_minor)
                    SELECT journal,a.id,'INR',v.side,v.amount
                    FROM (VALUES ('merchant_fulfillment_cost','debit',terms.supply),
                        ('merchant_payable_liability','credit',payable),('platform_commission_revenue','credit',commission),
                        ('platform_output_gst_liability','credit',commission_gst),('gst_tcs_payable_liability','credit',tcs),
                        ('income_tax_tds_payable_liability','credit',tds)) v(code,side,amount)
                    JOIN public.financial_accounts a ON a.account_code=v.code AND a.currency='INR' AND a.is_enabled
                    WHERE v.amount>0;
                    IF NOT EXISTS (SELECT 1 FROM public.financial_postings p WHERE p.journal_id=journal
                        HAVING sum(p.amount_minor) FILTER (WHERE p.side='debit')=terms.supply
                           AND sum(p.amount_minor) FILTER (WHERE p.side='credit')=terms.supply) THEN
                        RAISE EXCEPTION 'configured merchant ledger accounts do not balance';
                    END IF;
                    UPDATE public.financial_journals SET status='posted',posted_at=now() WHERE id=journal;
                    INSERT INTO public.merchant_payable_snapshots(order_id,business_id,policy_id,policy_version,currency,
                        customer_gross_minor,partner_gross_minor,commission_basis_minor,commission_minor,
                        authorized_deductions_minor,net_payable_minor,calculation_version,source_event_id,source_event,
                        payment_source,snapshot_hash,financial_journal_id,system_actor,product_gst_collected_minor,
                        commission_gst_minor,gst_tcs_minor,income_tax_tds_minor,merchant_discount_minor,platform_discount_minor)
                    SELECT work.order_id,terms.business_id,terms.commission_policy_id,terms.commission_policy_version,'INR',
                        terms.grand_total_minor,terms.supply,terms.supply,commission,commission_gst+tcs+tds,payable,2,
                        work.fulfillment_event_id::text,'delivered_payment_verified',payment_source,
                        j.request_fingerprint,j.id,'qa_accounting',product_gst,commission_gst,tcs,tds,
                        terms.merchant_discount_minor,terms.platform_discount_minor
                    FROM public.financial_journals j WHERE j.id=journal;
                    UPDATE public.qa_fulfillment_accounting_events SET processing_state='merchant_posted',attempts=attempts+1,
                        merchant_journal_id=journal,last_failure_code=NULL WHERE order_id=work.order_id;
                    RETURN 'merchant_posted';
                END IF;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        failure := 'database_'||SQLSTATE;
    END;

    UPDATE public.qa_fulfillment_accounting_events
    SET attempts=attempts+1, last_failure_code=failure,
        processing_state=CASE WHEN attempts<4 AND (failure='verified_capture_pending' OR failure LIKE 'database_%')
                             THEN 'pending' ELSE 'failed' END,
        next_attempt_at=clock_timestamp()+make_interval(secs=>15*(1<<least(attempts,4)))
    WHERE order_id=work.order_id;
    RETURN 'deferred';
END;
$function$;

CREATE OR REPLACE FUNCTION public.qa_component_refund_plan(refund uuid, evidence uuid)
 RETURNS TABLE(payable_id uuid, capture_id uuid, original_id uuid, allocation_id uuid, invoice_id uuid, receipt_account uuid, provider_account uuid, settled boolean, tcs_id uuid, tds_id uuid, parts bigint[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
WITH eligible AS (
    SELECT p.id AS pid,capture.id AS capture,original.id AS original,allocation.id AS allocation,d.id AS invoice,
           rec.account_id AS receipt,provider.account_id AS provider,r.amount_minor,
           CASE WHEN sb.id IS NULL THEN false ELSE true END AS settled,t.id AS tcs,deducted.id AS tds,net.parts AS pre_refunded,
           ARRAY[p.net_payable_minor,p.commission_minor,p.commission_gst_minor,p.gst_tcs_minor,
                 s.delivery_fee_minor-COALESCE(net.parts[5],0),s.platform_fee_minor-COALESCE(net.parts[6],0),p.income_tax_tds_minor] AS buckets
    FROM public.payment_refunds r
    JOIN public.payment_provider_events e ON e.id=evidence AND e.provider=r.provider AND e.provider_reference=r.provider_reference
        AND e.event_type='refund.succeeded' AND e.processing_state='received' AND e.amount_minor=r.amount_minor AND e.currency=r.currency
    JOIN public.payment_attempts a ON a.id=r.payment_attempt_id AND a.payment_intent_id=r.payment_intent_id
        AND a.provider='abashyaka_sandbox' AND a.status='succeeded' AND a.currency='INR'
    JOIN public.payment_intents i ON i.id=a.payment_intent_id AND i.order_id=r.order_id
        AND i.customer_user_id=r.customer_user_id AND i.amount_minor=a.amount_minor AND i.currency='INR'
    JOIN public.customer_orders o ON o.id=i.order_id AND o.customer_user_id=i.customer_user_id
    JOIN public.businesses b ON b.id=o.business_id AND b.is_synthetic
    JOIN public.merchant_payable_snapshots p ON p.order_id=o.id AND p.business_id=b.id AND p.calculation_version=2

    JOIN public.financial_journals original ON original.id=p.financial_journal_id AND original.status='posted'
        AND original.source_type='merchant_payable_accrual' AND original.source_id=o.id::text
    JOIN public.financial_journals capture ON capture.source_type='sandbox_payment_capture' AND capture.source_id=a.id::text
        AND capture.source_event='verified_capture' AND capture.status='posted'
    JOIN public.financial_postings rec ON rec.journal_id=capture.id AND rec.side='credit' AND rec.amount_minor=a.amount_minor
    JOIN public.payment_ledger_account_mappings rc ON rc.account_id=rec.account_id AND rc.purpose='customer_receipts_unapplied'
    JOIN public.financial_postings provider ON provider.journal_id=capture.id AND provider.side='debit' AND provider.amount_minor=a.amount_minor
    JOIN public.payment_ledger_account_mappings pc ON pc.account_id=provider.account_id AND pc.purpose='provider_clearing'
    JOIN public.order_tax_snapshots s ON s.order_id=o.id AND s.seller_business_id=b.id AND s.is_synthetic_qa
        AND s.customer_user_id=o.customer_user_id AND s.grand_total_minor=a.amount_minor
    JOIN public.checkout_commercial_terms c ON c.checkout_tax_snapshot_id=s.quote_snapshot_id
    JOIN public.qa_component_refund_policies policy ON policy.commercial_policy_id=c.commercial_commission_policy_id
    JOIN public.billing_documents d ON d.order_id=o.id AND d.seller_business_id=b.id AND d.customer_user_id=o.customer_user_id
        AND d.is_synthetic_qa AND d.issuer_type='merchant' AND d.document_type='tax_invoice'
        AND d.status='issued' AND d.grand_total_minor=s.item_gross_minor
    LEFT JOIN public.financial_journals allocation ON allocation.source_type='order_receipt_allocation'
        AND allocation.source_id=o.id::text AND allocation.status='posted' AND allocation.system_actor='qa_accounting'
    LEFT JOIN LATERAL (
       SELECT public.qa_pre_recognition_refund_components(o.id,NULL) AS parts
       WHERE p.customer_gross_minor<a.amount_minor AND p.system_actor='qa_accounting' AND allocation.id IS NOT NULL
         AND EXISTS (SELECT 1 FROM public.qa_fulfillment_accounting_events f WHERE f.order_id=o.id
           AND f.processing_state='posted' AND f.merchant_journal_id=original.id AND f.allocation_journal_id=allocation.id)
    ) net ON true
    LEFT JOIN public.merchant_settlement_active_allocations active ON active.payable_id=p.id
    LEFT JOIN public.merchant_settlement_batches sb ON sb.id=active.batch_id
    LEFT JOIN public.merchant_settlement_batch_items bi ON bi.batch_id=sb.id AND bi.payable_id=p.id
    LEFT JOIN public.gst_tcs_entries t ON t.order_id=o.id AND t.business_id=b.id AND t.is_synthetic_qa AND t.entry_type='deduction'
    LEFT JOIN public.income_tax_tds_entries deducted ON deducted.order_id=o.id AND deducted.business_id=b.id
        AND deducted.is_synthetic_qa AND deducted.entry_type='deduction'
        AND deducted.source_event_type='verified_payment_capture' AND deducted.source_event_id=a.id
    WHERE r.id=refund AND r.status IN ('processing','failed','reconciliation_required') AND r.approved_by IS NOT NULL
      AND r.currency='INR' AND o.payment_method='upi'
      AND s.delivery_tax_minor=0 AND s.platform_fee_tax_minor=0 AND s.merchant_discount_minor=0
      AND s.platform_discount_minor=0 AND s.rounding_adjustment_minor=0
      AND p.customer_gross_minor=a.amount_minor-COALESCE((SELECT sum(x) FROM unnest(net.parts) x),0)
      AND p.customer_gross_minor=p.partner_gross_minor+s.delivery_fee_minor+s.platform_fee_minor-COALESCE(net.parts[5],0)-COALESCE(net.parts[6],0)
      AND COALESCE(t.total_tcs_minor,0)-COALESCE(net.parts[4],0)=p.gst_tcs_minor
      AND COALESCE(deducted.tds_amount_minor,0)=p.income_tax_tds_minor
      AND (deducted.id IS NULL OR (policy.allow_tds_reversal AND deducted.period_month=to_char(now() AT TIME ZONE 'Asia/Kolkata','YYYY-MM')))
      AND NOT EXISTS (
          SELECT 1 FROM (VALUES ('merchant_fulfillment_cost','debit',p.partner_gross_minor),
              ('merchant_payable_liability','credit',p.net_payable_minor),('platform_commission_revenue','credit',p.commission_minor),
              ('platform_output_gst_liability','credit',p.commission_gst_minor),('gst_tcs_payable_liability','credit',p.gst_tcs_minor),
              ('income_tax_tds_payable_liability','credit',p.income_tax_tds_minor))
          v(code,side,amount)
          WHERE v.amount<>COALESCE((SELECT sum(l.amount_minor) FROM public.financial_postings l
              JOIN public.financial_accounts fa ON fa.id=l.account_id
              WHERE l.journal_id=original.id AND l.side=v.side AND fa.account_code=v.code),0)
      )
      AND (allocation.id IS NULL OR NOT EXISTS (
          SELECT 1 FROM (VALUES ('merchant_fulfillment_cost',p.partner_gross_minor),
              ('delivery_fee_revenue',s.delivery_fee_minor-COALESCE(net.parts[5],0)),('platform_fee_revenue',s.platform_fee_minor-COALESCE(net.parts[6],0))) v(code,amount)
          WHERE v.amount<>COALESCE((SELECT sum(l.amount_minor) FROM public.financial_postings l
              JOIN public.financial_accounts fa ON fa.id=l.account_id
              WHERE l.journal_id=allocation.id AND l.side='credit' AND fa.account_code=v.code),0)
      ))
      AND NOT EXISTS (SELECT 1 FROM public.income_tax_tds_entries x WHERE x.order_id=o.id
          AND x.id IS DISTINCT FROM deducted.id AND (x.entry_type<>'reversal' OR x.reverses_entry_id IS DISTINCT FROM deducted.id))
      AND (sb.id IS NULL OR (sb.status='reconciled' AND bi.amount_minor=p.net_payable_minor AND allocation.id IS NOT NULL
          AND EXISTS (SELECT 1 FROM public.financial_journals j WHERE j.id=sb.financial_journal_id AND j.status='posted'
              AND j.source_type='merchant_settlement_simulation' AND j.source_id=sb.id::text)))
      AND NOT EXISTS (SELECT 1 FROM public.merchant_payable_adjustments x WHERE x.payable_id=p.id AND x.status='approved')
      AND NOT EXISTS (SELECT 1 FROM public.payment_refunds x WHERE x.order_id=o.id AND x.status='succeeded'
          AND NOT EXISTS (SELECT 1 FROM public.qa_component_refunds done WHERE done.refund_id=x.id)
          AND NOT (net.parts IS NOT NULL AND EXISTS (SELECT 1 FROM public.financial_journals j
              WHERE j.id=x.financial_journal_id AND j.source_type='sandbox_payment_refund' AND j.status='posted')))
      AND NOT EXISTS (SELECT 1 FROM public.billing_documents x WHERE x.order_id=o.id AND x.id<>d.id AND x.status='issued'
          AND (x.document_type<>'credit_note' OR (x.idempotency_key<>'refund:'||r.id||':merchant'
              AND NOT EXISTS (SELECT 1 FROM public.qa_component_refunds done WHERE done.credit_note_id=x.id)
              AND NOT (net.parts IS NOT NULL AND x.original_document_id=d.id AND EXISTS (
                SELECT 1 FROM public.payment_refunds old JOIN public.financial_journals j ON j.id=old.financial_journal_id
                WHERE old.order_id=o.id AND old.status='succeeded' AND x.idempotency_key='refund:'||old.id
                  AND j.source_type='sandbox_payment_refund' AND j.status='posted')))))
      AND EXISTS (SELECT 1 FROM public.financial_feature_config f WHERE f.singleton AND f.financial_posting_enabled
          AND f.sandbox_payment_enabled AND NOT (f.upi_enabled OR f.cod_enabled OR f.merchant_settlement_enabled
              OR f.payout_enabled OR f.real_money_enabled OR f.statutory_tax_enabled OR f.statutory_billing_enabled))
), candidate AS (
    SELECT * FROM eligible WHERE (SELECT count(*) FROM eligible)=1
), remaining AS (
    SELECT e.pid,i,e.buckets[i]-COALESCE((SELECT sum(x.components[i]) FROM public.qa_component_refunds x WHERE x.payable_id=e.pid),0) AS amount,
        e.buckets[i]+COALESCE(e.pre_refunded[i],0) AS original_amount
    FROM candidate e CROSS JOIN generate_series(1,7) i
), bounds AS (
    SELECT i,amount,original_amount,sum(amount) OVER (ORDER BY i) AS upper_bound,sum(amount) OVER () AS total,
        sum(original_amount) OVER (ORDER BY i) AS original_upper,sum(original_amount) OVER () AS original_total
    FROM remaining
), deltas AS (
    SELECT b.i,b.amount,CASE WHEN e.pre_refunded IS NULL THEN
        floor(b.upper_bound*e.amount_minor/NULLIF(b.total,0))-floor((b.upper_bound-b.amount)*e.amount_minor/NULLIF(b.total,0))
    ELSE
        floor(b.original_upper*(b.original_total-b.total+e.amount_minor)/NULLIF(b.original_total,0))
        -floor((b.original_upper-b.original_amount)*(b.original_total-b.total+e.amount_minor)/NULLIF(b.original_total,0))
        -(b.original_amount-b.amount) END::bigint AS delta
    FROM bounds b CROSS JOIN candidate e
    WHERE b.total>=e.amount_minor AND NOT EXISTS (SELECT 1 FROM remaining WHERE amount<0)
), plan AS (
    SELECT array_agg(delta ORDER BY i) AS parts FROM deltas
    HAVING count(*)=7 AND bool_and(delta>=0 AND delta<=amount)
)
SELECT e.pid,e.capture,e.original,e.allocation,e.invoice,e.receipt,e.provider,e.settled,e.tcs,e.tds,p.parts
FROM candidate e CROSS JOIN plan p WHERE p.parts IS NOT NULL;
$function$;

CREATE OR REPLACE FUNCTION public.qa_full_merchant_refund_document(refund uuid, evidence uuid)
 RETURNS TABLE(invoice_id uuid, invoice_minor bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
    SELECT d.id,d.grand_total_minor
    FROM public.payment_refunds r
    JOIN public.payment_provider_events e ON e.id=evidence AND e.provider=r.provider
        AND e.provider_reference=r.provider_reference AND e.event_type='refund.succeeded'
        AND e.amount_minor=r.amount_minor AND e.currency=r.currency AND e.processing_state='received'
    JOIN public.payment_intents i ON i.id=r.payment_intent_id AND i.order_id=r.order_id AND i.customer_user_id=r.customer_user_id
    JOIN public.payment_attempts a ON a.id=r.payment_attempt_id AND a.payment_intent_id=i.id
        AND a.provider='abashyaka_sandbox' AND a.status='succeeded' AND a.currency='INR' AND a.amount_minor=r.amount_minor
    JOIN public.customer_orders o ON o.id=i.order_id AND o.customer_user_id=i.customer_user_id
    JOIN public.businesses b ON b.id=o.business_id AND b.is_synthetic
    JOIN public.financial_journals capture ON capture.source_type='sandbox_payment_capture'
        AND capture.source_id=a.id::text AND capture.source_event='verified_capture' AND capture.status='posted'
    JOIN public.merchant_payable_snapshots p ON p.order_id=o.id AND p.business_id=b.id AND p.calculation_version=2
        AND p.customer_gross_minor=r.amount_minor AND p.income_tax_tds_minor=0
    JOIN public.financial_journals accrual ON accrual.id=p.financial_journal_id AND accrual.status='posted'
        AND accrual.source_type='merchant_payable_accrual' AND accrual.source_id=o.id::text
    JOIN public.order_tax_snapshots s ON s.order_id=o.id AND s.is_synthetic_qa AND s.seller_business_id=b.id
        AND s.grand_total_minor=r.amount_minor AND s.delivery_tax_minor=0 AND s.platform_fee_tax_minor=0
        AND s.merchant_discount_minor=0 AND s.platform_discount_minor=0 AND s.rounding_adjustment_minor=0
    JOIN public.checkout_commercial_terms c ON c.checkout_tax_snapshot_id=s.quote_snapshot_id
    JOIN public.qa_full_refund_policies policy ON policy.commercial_policy_id=c.commercial_commission_policy_id
    JOIN public.billing_documents d ON d.order_id=o.id AND d.seller_business_id=b.id AND d.is_synthetic_qa
        AND d.issuer_type='merchant' AND d.document_type='tax_invoice' AND d.status='issued'
        AND d.grand_total_minor=p.partner_gross_minor AND d.currency='INR'
    WHERE r.id=refund AND r.status IN ('processing','failed','reconciliation_required') AND r.approved_by IS NOT NULL
        AND r.currency='INR' AND o.payment_method='upi'
        AND EXISTS (SELECT 1 FROM public.financial_postings p JOIN public.payment_ledger_account_mappings m ON m.account_id=p.account_id
            WHERE p.journal_id=capture.id AND p.side='credit' AND m.purpose='customer_receipts_unapplied' AND p.amount_minor=r.amount_minor)
        AND EXISTS (SELECT 1 FROM public.financial_postings p JOIN public.payment_ledger_account_mappings m ON m.account_id=p.account_id
            WHERE p.journal_id=capture.id AND p.side='debit' AND m.purpose='provider_clearing' AND p.amount_minor=r.amount_minor)
        AND EXISTS (SELECT 1 FROM public.financial_feature_config f WHERE f.singleton AND f.financial_posting_enabled
            AND f.sandbox_payment_enabled AND NOT (f.upi_enabled OR f.cod_enabled OR f.merchant_settlement_enabled
                OR f.payout_enabled OR f.real_money_enabled OR f.statutory_tax_enabled OR f.statutory_billing_enabled))
        AND NOT EXISTS (SELECT 1 FROM public.financial_journals x WHERE x.source_type='order_receipt_allocation'
            AND x.source_id=o.id::text AND x.status='posted')
        AND NOT EXISTS (SELECT 1 FROM public.merchant_settlement_active_allocations x WHERE x.payable_id=p.id)
        AND NOT EXISTS (SELECT 1 FROM public.merchant_payable_adjustments x WHERE x.payable_id=p.id AND x.status='approved')
        AND NOT EXISTS (SELECT 1 FROM public.payment_refunds x WHERE x.order_id=o.id AND x.id<>r.id AND x.status<>'rejected')
        AND NOT EXISTS (SELECT 1 FROM public.billing_documents x WHERE x.order_id=o.id AND x.id<>d.id AND x.status='issued'
            AND (x.document_type<>'credit_note' OR x.idempotency_key<>'refund:'||r.id||':merchant'))
        AND NOT EXISTS (SELECT 1 FROM public.income_tax_tds_entries x WHERE x.order_id=o.id)
        AND NOT EXISTS (SELECT 1 FROM public.gst_tcs_entries x WHERE x.order_id=o.id AND x.entry_type<>'deduction')
        AND p.gst_tcs_minor=(SELECT COALESCE(sum(x.total_tcs_minor),0) FROM public.gst_tcs_entries x
            WHERE x.order_id=o.id AND x.business_id=b.id AND x.is_synthetic_qa AND x.entry_type='deduction');
$function$;

CREATE OR REPLACE FUNCTION public.system_receipt_allocation_lines(target_order uuid)
 RETURNS TABLE(account_id uuid, side text, amount_minor bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
    WITH eligible AS (
        SELECT p.customer_gross_minor AS grand_total_minor,p.partner_gross_minor,
               s.delivery_fee_minor-COALESCE(net.parts[5],0) AS delivery_fee_minor,
               s.platform_fee_minor-COALESCE(net.parts[6],0) AS platform_fee_minor,s.delivery_tax_minor+s.platform_fee_tax_minor AS fee_tax,
               receipt.account_id AS receipt_account
        FROM public.customer_orders o
        JOIN public.businesses b ON b.id=o.business_id AND b.is_synthetic
        JOIN public.order_tax_snapshots s ON s.order_id=o.id AND s.seller_business_id=b.id AND s.is_synthetic_qa
        JOIN public.merchant_payable_snapshots p ON p.order_id=o.id AND p.business_id=b.id
        JOIN public.financial_journals accrual ON accrual.id=p.financial_journal_id AND accrual.status='posted'
             AND accrual.source_type='merchant_payable_accrual' AND accrual.source_id=o.id::text
        JOIN public.payment_intents i ON i.order_id=o.id AND i.amount_minor=s.grand_total_minor AND i.currency='INR'
        JOIN public.payment_attempts a ON a.payment_intent_id=i.id AND a.provider='abashyaka_sandbox'
             AND a.status='succeeded' AND a.amount_minor=i.amount_minor AND a.currency=i.currency
        JOIN public.financial_journals capture ON capture.source_type='sandbox_payment_capture'
             AND capture.source_id=a.id::text AND capture.source_event='verified_capture' AND capture.status='posted'
        JOIN public.financial_postings receipt ON receipt.journal_id=capture.id AND receipt.side='credit'
             AND receipt.amount_minor=s.grand_total_minor
        JOIN public.payment_ledger_account_mappings mapping ON mapping.account_id=receipt.account_id
             AND mapping.purpose='customer_receipts_unapplied'
        LEFT JOIN LATERAL (
            SELECT public.qa_pre_recognition_refund_components(o.id,NULL) AS parts
            WHERE p.customer_gross_minor<s.grand_total_minor AND p.system_actor='qa_accounting'
              AND EXISTS (SELECT 1 FROM public.qa_fulfillment_accounting_events e
                  WHERE e.order_id=o.id AND e.processing_state='merchant_posted' AND e.merchant_journal_id=accrual.id)
              AND EXISTS (SELECT 1 FROM public.checkout_commercial_terms c
                  JOIN public.qa_worker_receipt_allocation_policies policy ON policy.commercial_policy_id=c.commercial_commission_policy_id
                  WHERE c.checkout_tax_snapshot_id=s.quote_snapshot_id)
              AND NOT EXISTS (
                SELECT 1 FROM public.payment_refunds r WHERE r.order_id=o.id AND r.status<>'rejected' AND (
                    r.status<>'succeeded' OR r.payment_attempt_id<>a.id OR NOT EXISTS (
                        SELECT 1 FROM public.financial_journals j
                        JOIN public.financial_postings l ON l.journal_id=j.id AND l.side='debit' AND l.account_id=receipt.account_id
                            AND l.amount_minor=r.amount_minor AND l.currency='INR'
                        JOIN public.payment_provider_events e ON e.refund_id=r.id AND e.financial_journal_id=j.id
                            AND e.event_type='refund.succeeded' AND e.processing_state='processed'
                            AND e.amount_minor=r.amount_minor AND e.currency=r.currency
                        WHERE j.id=r.financial_journal_id AND j.source_type='sandbox_payment_refund'
                            AND j.source_id=r.id::text AND j.status='posted'
                    )
                )
              )
        ) net ON true
        WHERE o.id=target_order AND o.status='delivered' AND o.payment_status='paid' AND o.payment_method='upi'
          AND s.currency='INR' AND p.currency='INR' AND p.partner_gross_minor>0
          AND (
              (p.customer_gross_minor=s.grand_total_minor AND p.partner_gross_minor=s.item_gross_minor
               AND NOT EXISTS (SELECT 1 FROM public.payment_refunds r WHERE r.order_id=o.id AND r.status<>'rejected'))
              OR
              (net.parts IS NOT NULL AND p.customer_gross_minor=s.grand_total_minor-(SELECT sum(x) FROM unnest(net.parts) x)
               AND p.partner_gross_minor=s.item_gross_minor-net.parts[1]-net.parts[2]-net.parts[3]-net.parts[4]
               AND net.parts[5]<=s.delivery_fee_minor AND net.parts[6]<=s.platform_fee_minor
               AND NOT EXISTS (SELECT 1 FROM public.qa_component_refunds x WHERE x.payable_id=p.id))
          )
          AND p.customer_gross_minor=p.partner_gross_minor+s.delivery_fee_minor-COALESCE(net.parts[5],0)
              +s.platform_fee_minor-COALESCE(net.parts[6],0)+s.delivery_tax_minor+s.platform_fee_tax_minor
          AND s.delivery_fee_minor>=0 AND s.platform_fee_minor>=0 AND s.delivery_tax_minor>=0 AND s.platform_fee_tax_minor>=0
          AND s.platform_discount_minor=0 AND s.merchant_discount_minor=0 AND s.rounding_adjustment_minor=0
          AND NOT EXISTS (SELECT 1 FROM public.order_line_tax_components l WHERE l.order_snapshot_id=s.id AND l.is_section_9_5)
          AND NOT EXISTS (SELECT 1 FROM public.merchant_payable_adjustments x WHERE x.payable_id=p.id AND x.status='approved')
          AND NOT EXISTS (SELECT 1 FROM public.merchant_settlement_active_allocations x WHERE x.payable_id=p.id)
          AND EXISTS (
              SELECT 1 FROM public.financial_postings l JOIN public.financial_accounts fa ON fa.id=l.account_id
              WHERE l.journal_id=accrual.id AND l.side='debit' AND fa.account_code='merchant_fulfillment_cost'
                AND l.amount_minor=p.partner_gross_minor
          )
          AND EXISTS (
              SELECT 1 FROM public.financial_feature_config f WHERE f.singleton AND f.financial_posting_enabled
                AND f.sandbox_payment_enabled AND f.sandbox_merchant_settlement_enabled
                AND NOT (f.upi_enabled OR f.cod_enabled OR f.merchant_settlement_enabled OR f.payout_enabled
                         OR f.real_money_enabled OR f.statutory_tax_enabled OR f.statutory_billing_enabled)
          )

        UNION ALL
        SELECT p.customer_gross_minor,p.partner_gross_minor,s.delivery_fee_minor,s.platform_fee_minor,
               s.delivery_tax_minor+s.platform_fee_tax_minor, clearing.id
        FROM public.qa_fulfillment_accounting_events e
        JOIN public.customer_orders o ON o.id=e.order_id AND o.payment_method='cash_on_delivery'
        JOIN public.order_tax_snapshots s ON s.order_id=o.id AND s.seller_business_id=o.business_id
             AND s.customer_user_id=o.customer_user_id AND s.is_synthetic_qa AND s.currency='INR'
        JOIN public.checkout_commercial_terms c ON c.checkout_tax_snapshot_id=s.quote_snapshot_id
        JOIN public.qa_cod_accounting_policies policy ON policy.commercial_policy_id=c.commercial_commission_policy_id
        JOIN public.merchant_payable_snapshots p ON p.order_id=o.id AND p.business_id=o.business_id
             AND p.currency='INR' AND p.payment_source='synthetic_cod_collection'
             AND p.system_actor='qa_accounting' AND p.financial_journal_id=e.merchant_journal_id
        JOIN public.financial_journals accrual ON accrual.id=p.financial_journal_id AND accrual.status='posted'
             AND accrual.source_type='merchant_payable_accrual' AND accrual.source_id=o.id::text
        JOIN LATERAL public.qa_verified_cod_receipt(o.id,e.fulfillment_event_id) receipt
             ON receipt.amount_minor=s.grand_total_minor
        JOIN public.financial_accounts clearing ON clearing.account_code='cod_collection_clearing'
             AND clearing.currency='INR' AND clearing.is_enabled
        WHERE o.id=target_order AND e.processing_state='merchant_posted'
          AND p.customer_gross_minor=receipt.amount_minor AND p.partner_gross_minor=s.item_gross_minor
          AND p.partner_gross_minor>0 AND s.platform_discount_minor=0 AND s.merchant_discount_minor=0
          AND s.rounding_adjustment_minor=0
          AND receipt.amount_minor=p.partner_gross_minor+s.delivery_fee_minor+s.platform_fee_minor
              +s.delivery_tax_minor+s.platform_fee_tax_minor
          AND NOT EXISTS (SELECT 1 FROM public.order_line_tax_components l WHERE l.order_snapshot_id=s.id AND l.is_section_9_5)
          AND NOT EXISTS (SELECT 1 FROM public.payment_refunds x WHERE x.order_id=o.id AND x.status<>'rejected')
          AND NOT EXISTS (SELECT 1 FROM public.merchant_payable_adjustments x WHERE x.payable_id=p.id AND x.status='approved')
          AND NOT EXISTS (SELECT 1 FROM public.merchant_settlement_active_allocations x WHERE x.payable_id=p.id)
          AND EXISTS (SELECT 1 FROM public.financial_postings l
              JOIN public.financial_accounts fa ON fa.id=l.account_id
              WHERE l.journal_id=accrual.id AND l.side='debit' AND fa.account_code='merchant_fulfillment_cost'
                AND l.amount_minor=p.partner_gross_minor)
    ), single_receipt AS (
        SELECT * FROM eligible WHERE (SELECT count(*) FROM eligible)=1
    )
    SELECT receipt_account,'debit',grand_total_minor FROM single_receipt
    UNION ALL
    SELECT a.id,'credit',v.amount
    FROM single_receipt e
    CROSS JOIN LATERAL (VALUES ('merchant_fulfillment_cost',e.partner_gross_minor),
        ('delivery_fee_revenue',e.delivery_fee_minor),('platform_fee_revenue',e.platform_fee_minor),
        ('platform_output_gst_liability',e.fee_tax)) v(code,amount)
    JOIN public.financial_accounts a ON a.account_code=v.code AND a.currency='INR' AND a.is_enabled
    WHERE v.amount>0;
$function$;

COMMIT;

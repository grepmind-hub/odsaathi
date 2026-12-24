-- Migration 113: product HSN / service SAC classification (Phase 9B.8A Batch B).
--
-- Until now the statutory engine resolved classifications only from approved
-- tax_rules (scope product/service/category/global). This adds the catalog-side
-- classification codes so merchants/admins can assign them per item/service:
--   products.hsn_code            (4-8 digits when present)
--   platform_catalog_products.hsn_code (same shape; platform-owned catalog)
--   services.sac_code            (6 digits when present)
--   services.gst_rate_bps        (catalogue display rate, 0..10000 like products)
-- Checkout line builders populate statutory lines from these columns; the
-- engine's existing precedence (line code -> rule code) is preserved, and
-- historical snapshots are untouched. No values are backfilled: classification
-- is never inferred from product names.
-- Also extends businesses.onboarding_source with 'admin' for Admin-created
-- merchants (Phase 9B.8A admin operations).

BEGIN;

ALTER TABLE public.products ADD COLUMN IF NOT EXISTS hsn_code TEXT;
ALTER TABLE public.products ADD CONSTRAINT products_hsn_code_shape
    CHECK (hsn_code IS NULL OR hsn_code ~ '^[0-9]{4,8}$');
CREATE INDEX IF NOT EXISTS products_hsn_code_idx
    ON public.products (hsn_code) WHERE hsn_code IS NOT NULL;

ALTER TABLE public.platform_catalog_products ADD COLUMN IF NOT EXISTS hsn_code TEXT;
ALTER TABLE public.platform_catalog_products ADD CONSTRAINT platform_catalog_products_hsn_code_shape
    CHECK (hsn_code IS NULL OR hsn_code ~ '^[0-9]{4,8}$');

ALTER TABLE public.services ADD COLUMN IF NOT EXISTS sac_code TEXT;
ALTER TABLE public.services ADD CONSTRAINT services_sac_code_shape
    CHECK (sac_code IS NULL OR sac_code ~ '^[0-9]{6}$');
ALTER TABLE public.services ADD COLUMN IF NOT EXISTS gst_rate_bps INTEGER;
ALTER TABLE public.services ADD CONSTRAINT services_gst_rate_bounds
    CHECK (gst_rate_bps IS NULL OR (gst_rate_bps >= 0 AND gst_rate_bps <= 10000));
CREATE INDEX IF NOT EXISTS services_sac_code_idx
    ON public.services (sac_code) WHERE sac_code IS NOT NULL;

ALTER TABLE public.businesses DROP CONSTRAINT IF EXISTS businesses_onboarding_source_check;
ALTER TABLE public.businesses ADD CONSTRAINT businesses_onboarding_source_check
    CHECK (onboarding_source IN ('self', 'field_executive', 'admin'));

COMMIT;

# Abashyaka — Admin Finance Monthly Operations Guide

Companion to `ABASHYAKA_BUSINESS_FINANCE_ADMIN_ACCEPTANCE.md` (9B.8A). For the founder/CA
monthly cycle. All amounts exclude synthetic QA data unless scope is explicitly changed.

## 1. Merchant onboarding (Admin Portal → Merchant Management)

1. **Add merchant** (Registry → Add merchant): business name, category slug, owner mobile
   (this becomes the OTP login identity — no password is set by Admin), address/locality/
   city/PIN, GPS coordinates. Creates a **pending** listing.
2. Open the listing (drawer) → verify details offline → **Verify & approve** with an
   offline-evidence reference (min 8 chars, no sensitive numbers in the note).
   - If the merchant registered with a GSTIN, a **pending tax profile draft** is created
     automatically for Finance verification — check Business Compliance → Merchant Tax Profiles.
3. **Edit listing** in the drawer for corrections (name, category, address, phones).
   **Suspend** stops customer visibility immediately (reasons via the decision note field);
   **Reactivate** restores an approved listing.
4. Merchant completes tax profile + licences themselves:
   - Mobile app → Workspace → **Tax & Licences**; or Merchant Web → Compliance.
   - Admin verifies each submission under Business Compliance (maker-checker enforced).

## 2. Tax configuration (Finance & Taxation → GST Tax Master)

1. Maintain **HSN/SAC master** rows (code, description, default GST rate, effective dates) —
   create → approve (creator cannot approve own row).
2. Maintain **tax rules** by scope (global/category/product/service) with effective dates;
   use the **simulator** to preview inclusive/exclusive + CGST/SGST/IGST outcomes.
3. Merchants assign HSN on products and SAC/GST on services in their catalog forms.
   Catalog GST rate alone does **not** satisfy statutory checkout — an approved rule
   (or product/service-scoped rule) must exist, otherwise quotes fail closed.
4. Daily hygiene: Merchant Product Catalog → **Missing HSN only** toggle lists products
   still unclassified; fix before month-end (see §5 checklist).

## 3. Operating the month

- Orders flow through existing checkout; statutory quotes snapshot taxes at order time.
- Invoices issue automatically from order flows (merchant legal name on merchant supplies;
  Abashyaka as ECO only where Section 9(5) applies). Download PDFs from Billing & Invoices
  (Admin), Merchant Web/Mobile (merchant), or My Activity (customer). Issued documents are
  immutable — corrections happen via **credit notes** (Billing → issue against the document;
  finance.post permission + idempotency key required).
- COD: collections/remittances tracked in reconciliation views; no live COD until gates open.

## 4. Month-end reporting (GST & Financial Reports → Accounting & Reports)

1. Set **scope = Non-synthetic** (default). Never file from synthetic/combined scopes.
2. Select period: Financial year (`YYYY-YY`), or Month / Quarter quick-range, or custom
   From–To (Asia/Kolkata, inclusive). Business filter optional.
3. Run registers as needed: Invoice register, HSN/SAC summary, Classification summary,
   GST rate summary, B2B / B2C registers, Exempt register, Section 9(5) register,
   Credit notes, Platform revenue, TCS/TDS registers, Trial balance (combined scope only).
4. Verify on-screen totals against the summary cards (GMV, merchant/platform GST,
   credit notes, TCS/TDS net). Exports (CSV/XLSX) use identical filters/logic.
5. Hand the export package to the CA. GSTR-1/3B/8 outputs are **preparation extracts** —
   CA validates formats before any filing (§6 of acceptance report).

## 5. Month-end checklist (manual until period-lock is approved)

- [ ] Missing-HSN / missing-SAC products assigned (Catalog → Missing HSN only).
- [ ] No failed PDF generations (Billing → generation status filter).
- [ ] Credit notes issued for all post-supply adjustments; none over original amounts.
- [ ] Reconciliation queue cleared (Payments → Reconciliation); exceptions explained.
- [ ] COD outstanding reviewed (Finance Overview → COD remittances).
- [ ] Payables reviewed (Settlements); beneficiaries verified (queue, not UUID paste).
- [ ] Trial balance balanced (Accounting & Reports); journals balanced.
- [ ] Exports downloaded with scope=non_synthetic and handed to CA.

## 6. Period closing (proposal — not yet implemented)

See acceptance report §8. Until approved: do not edit historical documents/journals;
use credit notes/reversals in the open period for late adjustments.

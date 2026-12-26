# Handover & Completion Verification Engine — Revised Implementation Plan (Conditional GO)

> **Review Status:** APPROVED WITH MANDATORY CHANGES (Conditional GO)  
> **Code Status:** No application code modified yet; awaiting final user approval of this revised plan.  
> **Scope:** `D:\odsaathi-code` (Go modular monolith, PostgreSQL migrations, Mobile, Customer Web, Merchant Web, Admin Web).

---

## 1. Current State Summary (Verified in `odsaathi-code`)

| Vertical / Flow | Current Implementation | Key Gaps Against Approved Design |
| :--- | :--- | :--- |
| **Delivery Dispatch** (`backend/internal/deliverydispatch/execution.go`, `027_delivery_execution.sql`) | Manual 8-digit OTP (`IssuePickupCode`, `IssueDeliveryCode`), `crypto/rand`, HMAC-SHA256 keyed from `JWTSecret`, 5-attempt invalidation, 5-min fixed TTL, no redisplay. | Must switch to automatic 6-digit OTPs, independent versioned HMAC + AES-256-GCM keys, shared `handover_verifications` schema, persistent lockout, idempotent auto-generation, dedicated non-cacheable retrieval, controlled exception maker-checker, and optional GPS hook. |
| **Transport** (`backend/internal/transport/service.go`) | 4-digit pickup-only OTP (`GeneratePickupOTP`), unkeyed `sha256(bookingID:otp)`, no expiry, no attempt limit, no completion/handover OTP. | Must migrate to shared 6-digit engine for `trip_start` (cab/auto/goods) and `goods_handover` (goods transport), with scheduled-booking activation timing. |
| **Home Services** (`service_requests` in `backend/cmd/api/main.go`) | Direct status transition (`UPDATE service_requests SET status=$1`), no OTP. | Must add configurable 6-digit `service_completion` OTP with long-duration service activation timing. |
| **Auth & Recovery** (`backend/internal/auth/fast2sms.go`) | 6-digit Fast2SMS + DLT OTPs. | Preserved untouched for login and account recovery. |

---

## 2. Mandatory Reviewer Corrections (All 14 Points)

1. **Independent, Versioned Keys (Fail Closed):**
   - Configure dedicated, independent, versioned keys for handover OTPs:
     - `HANDOVER_OTP_HMAC_KEY` + `HANDOVER_OTP_KEY_VERSION` (and key-ring map for rotating/verifying prior versions).
     - `HANDOVER_OTP_AES_KEY` (32-byte AES-256-GCM key for encrypted redisplay).
   - **Never** derive handover OTP keys from `JWTSecret`.
   - **Fail closed** on startup/invocation if required handover key configuration is missing or malformed when the engine is enabled.

2. **Strict Cryptographic & State Binding:**
   - Every verification code and HMAC digest is bound to:
     `subject_type`, `subject_id`, `purpose`, `active_assignment_id` (or authorized assignee/provider), `verification_id`, and `key_version`.
   - During verification, validate **both** the HMAC digest and the **current** active assignment and business/order state inside the same database transaction.

3. **Single Shared `handover_verifications` Schema (No RLS):**
   - Add a new versioned migration preserving all existing migrations (`001`–`117`) and historical `delivery_verification_codes` records.
   - Tables:
     - `handover_verifications`: `id`, `subject_type`, `subject_id`, `purpose`, `assignment_id`, `key_version`, `code_hmac` (32 bytes), `code_ciphertext` (AES-256-GCM for authorized redisplay), `recipient_user_id`, `issued_by`, `issued_at`, `expires_at`, `attempts`, `max_attempts`, `locked_until`, `consumed_at`, `invalidated_at`, `invalidation_reason`, `gps_evidence_jsonb`.
     - `handover_verification_events` (append-only, immutable via trigger): records `issued`, `viewed`, `renewed`, `regenerated`, `sms_fallback_sent`, `verify_failed`, `locked_out`, `verified`, `invalidated`, `exception_requested`, `exception_approved`, `exception_rejected`.
   - Do **not** implement PostgreSQL RLS in this activity.

4. **Idempotent, Transactionally Consistent Automatic Generation:**
   - Automatically ensure/issue the active 6-digit OTP inside the same transaction as the activating business event:
     - **Delivery Pickup:** Triggered both when merchant marks `ready_for_pickup` (`platformfulfillment`) **and** when a rider is assigned (`deliverydispatch`) — whichever happens second activates the code idempotently (handles merchant-ready-first, rider-assigned-first, duplicate events, and concurrent `FOR UPDATE` requests).
     - **Delivery Customer Handover:** Automatically generated when pickup is verified (`picked_up`).
   - Reassigning a rider/driver atomically invalidates any open code for the previous assignment and issues a fresh code for the new assignment.

5. **Clear Separation of View, Resend, Expiry Renewal, and Regeneration:**
   - **View (`GET`):** Decrypts and returns the active `code_ciphertext` to the authorized owner without mutating or regenerating the code.
   - **Resend (SMS fallback only when enabled):** Re-sends the **existing** valid code (or renews expiry if expired) without resetting `attempts`.
   - **Expiry Renewal:** Extends `expires_at` on a valid, non-locked, unconsumed code when needed (e.g., rural delays) without resetting `attempts`.
   - **Regeneration:** Explicitly invalidates the previous open code and issues a new 6-digit code, **carrying forward** accumulated `attempts` and any active `locked_until` window so regeneration cannot bypass brute-force protection.

6. **Persistent Attempt Limits, Escalating Lockout & Atomic Consumption:**
   - Constant-time comparison (`hmac.Equal`) against the keyed HMAC digest.
   - **5 max failed attempts** → persistent `locked_until` (initial 5-minute temporary lockout, escalating on repeated lockouts).
   - **Crucial:** Failed-attempt increments and lockout timestamps **must commit in their own transaction** (or not be rolled back when returning HTTP 401/423) so failed attempts survive unsuccessful verification responses.
   - Atomic single-use consumption (`UPDATE ... WHERE consumed_at IS NULL AND invalidated_at IS NULL AND expires_at > now() ... RETURNING id`).

7. **GPS Validation Integration (Dependency Pending):**
   - Integrate with the planned shared **Location Tracking** module via a clean Go interface (e.g., `LocationProximityChecker`) that validates location **freshness**, **accuracy**, **active assignment**, and **proximity** (100m merchant pickup / 150m customer delivery / rural address exception).
   - **Do not** build a duplicate GPS tracking system and **do not** claim GPS validation is active until the shared Location Tracking module is wired; until then, keep GPS validation behind a configurable feature flag (`HANDOVER_GPS_VALIDATION_ENABLED=false` by default) and record submitted location metadata as non-blocking evidence only when provided.

8. **Controlled Fast2SMS Fallback (Approval Pending — Disabled by Default):**
   - Implement Fast2SMS fallback behind a strict feature flag (`HANDOVER_SMS_FALLBACK_ENABLED=false` until DLT template approval).
   - Restricted to verified authorized recipients only, using approved DLT templates, per-subject and per-user rate limits, daily cost controls, and full audit logging in `handover_verification_events`.

9. **Controlled Exception-Resolution Workflow (No Unrestricted Admin Override):**
   - Replace unrestricted admin override with a structured exception-resolution workflow:
     - Requires explicit admin permission check, supporting evidence, and mandatory reason (`10–500` chars).
     - High-risk exceptions (e.g., delivery completion without customer OTP, high-value/COD orders) require **maker-checker** (two-person) approval before resolution.
     - **Never** bypasses payment, COD collection accountability, or financial settlement/ledger controls.

10. **Preserve Financial, COD & Accounting Integrity:**
    - Preserve all existing `deliverydispatch` completion logic, COD collection recording (`codCollectionRecorder`), merchant payable, rider earnings (`completionRecorder`), financial journal, and reconciliation (`record_qa_fulfillment_accounting`) intact.
    - OTP consumption and business completion remain transactionally atomic and idempotent.

11. **Transport & Home Service Activation Timing:**
    - **Cab & Auto (`transport`):** For immediate bookings, activate `trip_start` OTP on confirmation/driver assignment; for **scheduled bookings**, activate within a configurable pre-pickup window (e.g., 30–60 min before scheduled pickup) or on driver `arrived`/en-route, with TTL covering the pickup window.
    - **Goods Transport (`transport`):** Activate `trip_start` OTP for pickup and `goods_handover` OTP upon `in_progress`, allowing an **authorized goods recipient** (e.g., consignee phone/user or booking customer) to view/receive the handover code.
    - **Home Services (`service_requests`):** Activate `service_completion` OTP only when service execution starts (`in_progress` / arrival) rather than at initial booking, with configurable long-duration TTL (supporting multi-hour services) and category-level enablement.

12. **Full Frontend Coverage (Mobile + Customer Web + Merchant Web + Admin Web):**
    - Update **Mobile** (Customer, Merchant, Rider, Driver, Service Pro), **Customer Web** (`apps/customer-web`), **Merchant Web** (`apps/merchant-web`), and **Admin Web** (`apps/admin-web`, including exception maker-checker UI).
    - Preserve English/Odia (`app_strings.dart` / web i18n), Light & Dark themes, and existing OdSaathi branding.

13. **Dedicated Authorized, Non-Cacheable Retrieval & Zero Plaintext Leakage:**
    - Serve active OTPs **only** via dedicated, role-authorized endpoints with `Cache-Control: no-store, no-cache, must-revalidate` and `Pragma: no-cache`.
    - **Never** expose plaintext OTPs in application logs, general order/job/booking responses, SSE events, FCM push notifications, or analytics payloads.

14. **Phased Execution (`HOV-01` through `HOV-06`) & Consolidated Acceptance:**
    - **HOV-01:** Config keys (fail-closed), migration (`handover_verifications` + `handover_verification_events`), and core `backend/internal/handoverotp` engine + security unit tests (HMAC, AES-GCM, binding, lockout persistence, constant-time compare, concurrency).
    - **HOV-02:** `deliverydispatch` & `platformfulfillment` integration (auto-generation on both `ready_for_pickup` and rider assignment, 6-digit verification, dedicated non-cacheable GET/renew/regenerate endpoints, COD/financial preservation, integration tests).
    - **HOV-03:** `transport` (cab/auto `trip_start` + goods `goods_handover`, scheduled activation, authorized recipient) and `service_requests` (home service `service_completion` with long-duration timing) + integration tests.
    - **HOV-04:** Controlled exception-resolution workflow (maker-checker) + disabled-by-default Fast2SMS fallback + Location Tracking interface stub (`HANDOVER_GPS_VALIDATION_ENABLED=false`).
    - **HOV-05:** Frontend updates across Mobile (`apps/mobile`), Customer Web (`apps/customer-web`), Merchant Web (`apps/merchant-web`), and Admin Web (`apps/admin-web`) with English/Odia & Light/Dark parity.
    - **HOV-06:** Targeted security/integration test run, one consolidated release build check across Go/Flutter/Next.js apps, and final acceptance report (documenting test evidence, unresolved dependencies like Location Tracking & Fast2SMS DLT approval, and remaining risks).

---

## 3. Execution Constraints Acknowledged

- Work strictly in `D:\odsaathi-code`; preserve Go modular monolith and existing business architecture.
- No PostgreSQL RLS in this activity.
- No unnecessary QA environments, servers, or containers.
- No rewriting of working financial or authentication modules; no enabling real-money features or unapproved SMS/payment integrations.
- Avoid repeated full builds; perform one consolidated build/verification pass in `HOV-06`.

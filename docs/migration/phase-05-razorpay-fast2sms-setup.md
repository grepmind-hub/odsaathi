# Razorpay & Fast2SMS DLT Configuration Guide

This guide describes how to configure **Fast2SMS DLT** (production OTP delivery) and **Razorpay** (Test Mode and Live Mode payments) for OdSaathi once provider approvals and credentials are issued.

> [!IMPORTANT]
> - Keep all API keys, secrets, and environment files **outside Git** (for example in `/opt/odsaathi/secrets/deployment.env` with `chmod 600`).
> - **ABASHYAKA** remains the registered legal entity for Razorpay KYC, bank settlement accounts, and DLT entity/header registration. **OdSaathi** is the product and technical identifier.

---

## 1. Fast2SMS DLT Setup (Production OTP)

The backend already implements Fast2SMS DLT delivery in [fast2sms.go](../../backend/internal/auth/fast2sms.go) and validates configuration in [config.go](../../backend/pkg/config/config.go). OdSaathi generates and verifies all OTP codes server-side; Fast2SMS is used strictly for SMS transport.

### Step 1: Obtain DLT & Fast2SMS Credentials
1. Log in to your DLT portal under the **ABASHYAKA** legal entity and confirm:
   - **6-letter Sender ID (Header)**: uppercase ASCII letters only (e.g., `ABASHY` or `ODSTHI`).
   - **Approved OTP SMS Template**: must contain one `{#var#}` for the 6-digit OTP (and optionally a second `{#var#}` for expiry minutes).
2. Log in to the **Fast2SMS** dashboard:
   - Copy your **API Authorization Key** (`FAST2SMS_API_KEY`).
   - Under **DLT SMS**, link your DLT Entity ID, Sender ID, and approved template, and note the numeric **Fast2SMS Message ID** (`FAST2SMS_DLT_MESSAGE_ID`).

### Step 2: Configure Environment Variables
In `/opt/odsaathi/secrets/deployment.env` (copied from [deploy/odsaathi/.env.example](../../deploy/odsaathi/.env.example)), set:

```dotenv
FAST2SMS_API_KEY=<your-fast2sms-api-key>
FAST2SMS_DLT_SENDER_ID=<6-LETTER-UPPERCASE-SENDER-ID>
FAST2SMS_DLT_MESSAGE_ID=<numeric-fast2sms-message-id>
FAST2SMS_OTP_VARIABLES=OdSaathi|{otp}|{minutes}
```

**Rules for `FAST2SMS_OTP_VARIABLES`** (enforced by `ValidateFast2SMSTemplate` and `SendOTP`):
- Pipe-separated (`|`) in the exact variable order of your approved DLT template.
- Must contain `{otp}` **exactly once**.
- Use `{minutes}` only if your approved DLT template includes an expiry-minutes placeholder.
- Do **not** set `FAST2SMS_OTP_TEMPLATE_ID` (Smart OTP) when using DLT; DLT requires `FAST2SMS_OTP_TEMPLATE_ID` to be unset.

### Step 3: Activate & Verify
1. Start the API with the production overlay ([compose.production.yaml](../../deploy/odsaathi/compose.production.yaml)), which sets `APP_ENV=production` and `SMS_PROVIDER=fast2sms`:
   ```bash
   docker compose -f deploy/odsaathi/compose.yaml \
     -f deploy/odsaathi/compose.firebase.yaml \
     -f deploy/odsaathi/compose.production.yaml \
     --env-file /opt/odsaathi/secrets/deployment.env \
     up -d api
   ```
2. Trigger a login OTP for an approved test phone number and confirm:
   - The SMS arrives with the OdSaathi message and 6-digit code.
   - `docker logs odsaathi-api` reports delivery success without logging the OTP code or API key.

> [!NOTE]
> While `APP_ENV=qa` is active (base [compose.yaml](../../deploy/odsaathi/compose.yaml)), OdSaathi uses `SMS_PROVIDER=qa_http` and `FCM_TEST_OTP_ENABLED` as before, so QA/staging testing does not require Fast2SMS credentials.

---

## 2. Razorpay Setup (Test Mode & Live Mode)

The backend already implements `RazorpayProvider` in [production_providers.go](../../backend/internal/payments/production_providers.go) and wires sessions, webhooks (`POST /api/v1/payments/webhooks/razorpay`), refunds, and reconciliation in [sandbox_service.go](../../backend/internal/payments/sandbox_service.go) and [refunds.go](../../backend/internal/payments/refunds.go).

### Step 1: Generate Razorpay API Keys
1. Log in to the **Razorpay Dashboard** (under **ABASHYAKA**).
2. Switch to **Test Mode** first (or **Live Mode** after full approval).
3. Go to **Account & Settings → API Keys** and generate a key pair:
   - `RAZORPAY_KEY_ID` (`rzp_test_...` for Test Mode, `rzp_live_...` for Live Mode)
   - `RAZORPAY_KEY_SECRET`

### Step 2: Configure the Razorpay Webhook
1. In the Razorpay Dashboard, go to **Account & Settings → Webhooks → + Add New Webhook**.
2. Set:
   - **Webhook URL**: `https://api.odsaathi.com/api/v1/payments/webhooks/razorpay`
   - **Secret**: generate a strong random secret (minimum 16 characters) for `RAZORPAY_WEBHOOK_SECRET`.
   - **Active Events**:
     - `payment.captured`
     - `payment.failed`
     - `refund.processed`
     - `refund.failed`

### Step 3: Update Environment Variables
In `/opt/odsaathi/secrets/deployment.env`, set:

```dotenv
PAYMENT_PROVIDER=razorpay
RAZORPAY_KEY_ID=<rzp_test_or_live_key_id>
RAZORPAY_KEY_SECRET=<razorpay_key_secret>
RAZORPAY_WEBHOOK_SECRET=<razorpay_webhook_secret>
```

Keep `PAYMENT_SANDBOX_ENABLED=false`. When `PAYMENT_PROVIDER=disabled` or any of the three Razorpay variables are missing/invalid, the backend fails closed (`UnconfiguredProvider`).

### Step 4: Database & Feature Flag Readiness (Required Before Live/Test Mode Activation)
1. **Migration for `'razorpay'` provider constraints**:
   - The pinned `001–117` schema currently allowlists only sandbox providers (`odsaathi_sandbox` / `abashyaka_sandbox`) in `payment_provider_events`, `payment_reconciliation_events`, `payment_refunds`, `protect_payment_attempt_identity()`, `protect_payment_refund()`, and `prevent_posted_financial_journal_mutation()`.
   - Before enabling Razorpay in a live/shared database, apply a versioned migration (migration `118`) that adds `'razorpay'` to those check constraints and allows `live_payment_capture` / `live_payment_refund` journals when `upi_enabled` and `real_money_enabled` are active.
2. **Enable feature flags in `financial_feature_config`**:
   - Ensure `sandbox_payment_enabled = false`, `payment_intent_creation_enabled = true`, `payment_attempt_creation_enabled = true`, `financial_posting_enabled = true`, `upi_enabled = true`, and `real_money_enabled = true`.

### Step 5: Verify Razorpay Integration
1. Recreate the API service with the production overlay and updated `.env`:
   ```bash
   docker compose -f deploy/odsaathi/compose.yaml \
     -f deploy/odsaathi/compose.firebase.yaml \
     -f deploy/odsaathi/compose.production.yaml \
     --env-file /opt/odsaathi/secrets/deployment.env \
     up -d api
   ```
2. Create a test order and call `POST /api/v1/orders/{id}/payment-sessions`:
   - Confirm `"provider": "razorpay"` and a valid `order_...` `provider_reference` are returned.
3. Complete a Razorpay Test Mode payment and confirm:
   - Razorpay delivers `payment.captured` to `https://api.odsaathi.com/api/v1/payments/webhooks/razorpay` with HTTP `200`.
   - `payment_attempts.status`, `payment_intents.status`, and `customer_orders.payment_status` transition to `succeeded` / `paid`.
   - A `live_payment_capture` financial journal is posted.

---

## 3. Fail-Closed Rollback

To immediately disable live/test payments without removing keys:
1. Set `PAYMENT_PROVIDER=disabled` in `/opt/odsaathi/secrets/deployment.env` and recreate `api`.
2. Set `upi_enabled = false` and `real_money_enabled = false` in `financial_feature_config`.

# Phase 05 — External Integrations

## Local configuration

Keep provider inputs in a protected directory such as `/opt/odsaathi/secrets`, with a separate owner-only environment file. `deploy/odsaathi/.env.example` lists the expected inputs without credentials. The preserved Abashyaka environment uses separate credentials and services.

The selected providers are Razorpay in Test Mode and Fast2SMS DLT. With approval to reuse the existing `abashyaka` Firebase project, both `com.odsaathi.app.dev` and `com.odsaathi.app` were registered and verified through the Firebase Management API. The development signing fingerprints were added. The provider-issued client files match their Android package IDs and share one Google web OAuth audience. The client files are installed at Git-ignored Android flavor paths. The service account and Firebase environment file are stored in owner-only WSL files under `~/.config/odsaathi/firebase`.

The supplied Cloudflare file contains a connector token within a saved command. After extracting the token locally, its tunnel ID and credential matched the running Abashyaka connector. The connector's latest reported ingress includes Abashyaka hostnames and has no explicit rules for the four proposed OdSaathi hostnames. The token was left unused for OdSaathi. The credential folder did not contain Razorpay test credentials or the approved Fast2SMS DLT configuration.

The verified development APK uses these public signing fingerprints for `com.odsaathi.app.dev`:

- SHA-1 `b78ad43c0146207e0a0f4c512941443ebabe258b`
- SHA-256 `fea85170fd8ffd1f493716b7e8d8dcc9f6bd63896790e7b11ec4e478b7684785`

Record the production signing certificate separately when that signing identity is approved.

| Integration | Prepared and verified locally | Pending before activation |
| --- | --- | --- |
| Firebase and FCM | Both Android packages are registered in the approved existing project. The developer certificate fingerprints are registered, and the provider-issued client files and protected service-account inputs passed local verification. The Firebase overlay mounts the service-account file read-only. Existing FCM HTTP v1 tests pass. | Production signing fingerprints and delivery to a real device. |
| Google Sign-In | Android accepts the web client ID via `GOOGLE_SERVER_CLIENT_ID`; the backend validates that audience through `GOOGLE_OAUTH_CLIENT_ID`. | Live Android sign-in. Customer Web still has a placeholder Google button. Google-first account creation also needs a phone-linking or identity-only registration design because the existing unique phone field accepts only one empty value. Keep Google-first rollout pending these changes and account tests. |
| Domains and Cloudflare | Nginx has OdSaathi host mappings (`odsaathi.com`, `api.odsaathi.com`, `admin.odsaathi.com`, `merchant.odsaathi.com`, and `abashyaka.com` 301 redirect). `compose.tunnel.yaml` runs `odsaathi-cloudflared` with the approved tunnel token, and public HTTPS checks returned `200` for Customer Web, API `/healthz`, Merchant Web, and Admin Web (`/admin/login`), and `301` for `abashyaka.com`. | Confirm Admin Access policy if additional restriction is desired. |
| DLT SMS | The Fast2SMS DLT route sends the OdSaathi-generated code using the approved sender, Fast2SMS Message ID and ordered variables. The existing Smart OTP configuration remains available when its own template ID is explicitly selected. The DLT request passed a local HTTP test. | ABASHYAKA provider account access, approved DLT sender/template mapping, service eligibility and delivery to an approved test number. |
| Payments | The QA configuration can enable the existing isolated `odsaathi_sandbox` simulator. `RazorpayProvider` is wired end-to-end across session creation, `POST /api/v1/payments/webhooks/{provider}`, refunds, reconciliation, `PostLivePaymentJournalTx`, `compose.production.yaml`, and `.env.example`, while staying fail-closed (`PAYMENT_PROVIDER=disabled`) until keys are supplied. Existing Razorpay and Cashfree adapter tests pass. | Supply the approved Razorpay Test/Live credentials and apply migration `118` for `'razorpay'` DB constraints before enabling `upi_enabled` and `real_money_enabled` in `financial_feature_config`. |

Use the approved Fast2SMS variable order, substituting `{otp}` exactly once and `{minutes}` only when the approved template needs expiry minutes. Keep the Fast2SMS key and SMS template inputs outside Git. The server remains responsible for OTP verification and expiry.

For step-by-step instructions on configuring Razorpay and Fast2SMS DLT once credentials are issued, see [phase-05-razorpay-fast2sms-setup.md](phase-05-razorpay-fast2sms-setup.md).

## Validation commands

Validate the base, Firebase and production configurations with synthetic inputs during local development. The production overlay is a configuration preview. Keep `up` and public route changes out of this validation.

```bash
cd deploy/odsaathi
docker compose -f compose.yaml config --no-interpolate --no-env-resolution --quiet
docker compose -f compose.yaml -f compose.firebase.yaml -f compose.production.yaml \
  --profile tunnel config --no-interpolate --no-env-resolution --quiet
```

Before copying the provider-issued Android client JSON into the ignored flavor-specific build locations, validate it using the protected files and the approved public project and audience identifiers:

```bash
python3 -B deploy/odsaathi/validate-firebase-files.py \
  --project "$FCM_PROJECT_ID" --audience "$GOOGLE_OAUTH_CLIENT_ID" \
  --service-account "$FCM_SERVICE_ACCOUNT_FILE" \
  --development-client "$ODSAATHI_FIREBASE_DEVELOPMENT_FILE" \
  --production-client "$ODSAATHI_FIREBASE_PRODUCTION_FILE"
```

The validator checks local consistency and file placement. It cannot establish project access, IAM grants, signing registration or message delivery.

The backend suite passed. A local mock confirmed the DLT route submits the server-generated code and template variables in order and rejects a configuration without the OTP placeholder. Synthetic Compose rendering confirmed that production clears QA credentials and flags, detaches the QA inbox network from the API, and keeps payments disabled. The Firebase validator accepted matching synthetic inputs and rejected incorrect file permissions and cross-flavor package configuration.

## Provider references

- [Firebase Android Google Sign-In](https://firebase.google.com/docs/auth/android/google-signin)
- [Firebase FCM HTTP v1](https://firebase.google.com/docs/cloud-messaging/send/v1-api)
- [Google Identity Services setup](https://developers.google.com/identity/gsi/web/guides/get-google-api-clientid)
- [Cloudflare published applications](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/routing-to-tunnel/)
- [Fast2SMS DLT SMS API](https://www.fast2sms.com/help/dlt-sms-api-guide/)
- [Razorpay test and live modes](https://razorpay.com/docs/payments/dashboard/test-live-modes)
- [Cashfree payment environments](https://www.cashfree.com/docs/api-reference/payments/latest/overview)

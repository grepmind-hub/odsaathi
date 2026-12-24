# Phase 05 — External Integrations

## Local configuration

Keep provider inputs in a protected directory such as `/opt/odsaathi/secrets`, with a separate owner-only environment file. `deploy/odsaathi/.env.example` lists the expected inputs without credentials. The preserved Abashyaka environment uses separate credentials and services.

The selected providers are Razorpay in Test Mode and Fast2SMS DLT. The supplied folder contains a Firebase service account for the existing `abashyaka` project and a Cloudflare tunnel token. A read-only Firebase Management API check found neither `com.odsaathi.app.dev` nor `com.odsaathi.app` registered in that project. The supplied tunnel token differs from the running Abashyaka connector's mounted token. Its tunnel and zone association still need confirmation. The folder did not contain Razorpay test credentials or the approved Fast2SMS DLT configuration. No supplied credentials were copied into the repository or connected to a tunnel.

The verified development APK uses these public signing fingerprints for `com.odsaathi.app.dev`:

- SHA-1 `b78ad43c0146207e0a0f4c512941443ebabe258b`
- SHA-256 `fea85170fd8ffd1f493716b7e8d8dcc9f6bd63896790e7b11ec4e478b7684785`

Record the production signing certificate separately when that signing identity is approved.

| Integration | Prepared and verified locally | Pending before activation |
| --- | --- | --- |
| Firebase and FCM | The Firebase Compose overlay mounts the selected service-account file read-only without creating missing host paths. The Android Firebase validator checks both package IDs and the web OAuth audience against the dedicated project. Existing FCM HTTP v1 tests pass. | Dedicated project access, Android configuration files, signing fingerprints, service-account permissions and delivery to a real device. |
| Google Sign-In | Android accepts the web client ID via `GOOGLE_SERVER_CLIENT_ID`; the backend validates that audience through `GOOGLE_OAUTH_CLIENT_ID`. | Live Android sign-in. Customer Web still has a placeholder Google button. Google-first account creation also needs a phone-linking or identity-only registration design because the existing unique phone field accepts only one empty value. Keep Google-first rollout pending these changes and account tests. |
| Domains and Cloudflare | Nginx has OdSaathi host mappings. The Cloudflare connector is available only in the production overlay and reads a token file. The QA Compose file has no tunnel service. A public DNS check found two apex A responses and NXDOMAIN for `api.odsaathi.com`, `admin.odsaathi.com` and `merchant.odsaathi.com`. | Confirm zone ownership, the dedicated tunnel, DNS targets and Admin Access policy. No DNS, tunnel or Access changes were applied. |
| DLT SMS | The Fast2SMS DLT route sends the OdSaathi-generated code using the approved sender, Fast2SMS Message ID and ordered variables. The existing Smart OTP configuration remains available when its own template ID is explicitly selected. The DLT request passed a local HTTP test. | ABASHYAKA provider account access, approved DLT sender/template mapping, service eligibility and delivery to an approved test number. |
| Payments | The QA configuration can enable the existing isolated `odsaathi_sandbox` simulator. The production preview disables payments and clears QA keys. Existing Razorpay and Cashfree adapter tests pass. | Supply the approved Razorpay Test Mode credentials. Real provider events still need a verified checkout and webhook path. The current payment webhook route dispatches to the sandbox handler. No payments, payouts or live finance flags were enabled. |

Use the approved Fast2SMS variable order, substituting `{otp}` exactly once and `{minutes}` only when the approved template needs expiry minutes. Keep the Fast2SMS key and SMS template inputs outside Git. The server remains responsible for OTP verification and expiry.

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

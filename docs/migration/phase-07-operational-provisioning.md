# Phase 07 — Operational Provisioning & Release Readiness

## Initial Administrator

- Provisioned the initial active administrator account in `odsaathi` (`users` + `user_roles` with `role = 'admin'`, `phone_e164 = '+910000000000'`, `email = 'admin@odsaathi.com'`).
- Verified live login via `POST https://api.odsaathi.com/api/v1/auth/admin-password-login` (`HTTP 200`).
- **Action required**: Rotate the temporary password immediately after signing in at `https://admin.odsaathi.com/admin/login` and enroll Admin MPIN if required by your security policy.

## Operational Data to Provision via Admin Web

1. **Legal & Statutory Profile**: Enter the registered **ABASHYAKA** legal entity details (GSTIN, registered office, bank settlement details, statutory invoice issuer metadata) and approve via maker-checker if applicable.
2. **HSN/SAC & Tax Schedules**: Configure approved GST/TCS/TDS tax classifications.
3. **Locality & Coverage Activation**: Activate target districts and delivery localities (currently seeded inactive in Phase 03).
4. **External Provider Activation** (when approvals arrive): Add **Fast2SMS DLT** and **Razorpay** credentials to `/opt/odsaathi/secrets/deployment.env` per [phase-05-razorpay-fast2sms-setup.md](phase-05-razorpay-fast2sms-setup.md).

## Repository & Release Hygiene

- Secrets, Firebase service-account JSON, and Cloudflare tunnel tokens remain outside Git under `/opt/odsaathi/secrets/` and `~/.config/odsaathi/`.
- Build outputs (`apps/mobile/build/`, `.dart_tool/`) are excluded from Git tracking.

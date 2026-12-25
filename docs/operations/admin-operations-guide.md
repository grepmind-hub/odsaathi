# OdSaathi Admin Operations User Guide

This guide walks a new administrator through setting up and operating the **OdSaathi Admin Portal** (`https://admin.odsaathi.com/admin/login`) from a fresh installation.

---

## 1. First-Time Sign-In & Security

1. Open **`https://admin.odsaathi.com/admin/login`**.
2. Sign in with your initial administrator credentials (`admin@odsaathi.com`).
3. Immediately **change your temporary password** under **Users & Access Control → Admins & Access** (or your profile security settings) and enroll your **Admin MPIN** if required.

---

## 2. Create a Second Admin (Maker-Checker Requirement)

OdSaathi enforces **Maker-Checker (Separation of Duties)** on all statutory, compliance, and financial approvals:
- **Admin A (Maker)** submits drafts (Legal Profile, GST/TCS registrations, Tax Rules, Refunds).
- **Admin B (Checker)** reviews and approves them. **The same admin cannot self-approve.**

Before configuring Business Compliance:
1. Go to **Users & Access Control → Admins & Access**.
2. Create or invite a **second administrator** with compliance/finance approval permissions.
3. Keep Admin A and Admin B on separate logins so you can submit with one and approve with the other.

---

## 3. Business Compliance Setup (Follow in Exact Order)

> [!IMPORTANT]
> **Why "Submit for approval" is disabled on GST & TCS Registration:**
> The **Approved legal profile** dropdown is required and only lists **approved** Platform Legal Profiles. You must create and approve **Platform Legal Profile** first before submitting **GST & TCS Registration**.

### Step 1 — Platform Legal Profile
1. Go to **Business Compliance → Platform Legal Profile**.
2. Fill in the registered legal business details:
   - **Legal entity name**: `ABASHYAKA`
   - **Trade name**: `OdSaathi`
   - **Entity type**: Select your registered entity type (e.g., Proprietorship / Partnership / Private Limited).
   - **Registered address**: Full registered business address.
   - **State code**: `21` (Odisha)
   - **PAN / TAN / CIN or LLPIN / CA reference**: Enter your statutory identifiers.
   - Leave **Synthetic profile (isolated QA only)** **unchecked**.
3. Click **Submit for approval**.
4. Sign in as **Admin B (Checker)** → open **Business Compliance → Verification Queue** → **Approve** the Platform Legal Profile.

### Step 2 — GST & TCS Registration
1. Return to **Business Compliance → GST & TCS Registration**.
2. Now select **`ABASHYAKA`** in the **Approved legal profile** dropdown.
3. Fill in:
   - **Registration type**: `GST registration` (and repeat for `GST TCS registration` if applicable).
   - **Registration number**: Your 15-character GSTIN (e.g., `21CUPPK8387K1ZW`).
   - **State code**: `21`
   - **Issuing authority**: `CBIC / GSTN` *(or `Government of India` — not `ABASHYAKA`)*.
   - **Issued on / Expires on**: Select the certificate dates.
4. Click **Submit for approval** (now enabled).
5. Approve the registration in **Business Compliance → Verification Queue** using **Admin B**.

### Step 3 — FSSAI & Trademark / Licences (If Applicable)
- Use **Business Compliance → FSSAI Management** and **Trademark & Licences** for food/marketplace licences, then approve them in **Verification Queue** via **Admin B**.

---

## 4. Finance & Taxation Configuration

1. **Finance & Taxation → GST Tax Master**:
   - Add HSN (goods) and SAC (services) tax rates and Section 9(5) classifications, then approve via **Admin B**.
2. **Finance & Taxation → Commercial Policies**:
   - Configure platform fees and merchant commission policies.
3. **Monitoring & Accounting**:
   - Use **Payments**, **Settlements**, **TCS & TDS**, **COD Finance**, **Reconciliation Queue**, and **Accounting & Reports** for daily reconciliation and CA exports.

---

## 5. Activate Service Areas & PIN Codes

On a fresh database, all districts and localities start **inactive** so customers cannot place orders in unlaunched areas.

1. Go to **Platform Settings → Service Areas & PINs**.
2. Select your target district (e.g., `Cuttack`, `Jajpur`) and activate the approved localities and PIN codes.
3. Enable the supported capabilities per locality (customer registration, delivery, local services, transport).

---

## 6. Daily Operations Overview

| Section | Sidebar Items | Purpose |
| --- | --- | --- |
| **Merchant Management** | Merchant Registry, Listing Verification, Doctors & Healthcare, Ownership claims | Review merchant KYC/licences, approve new stores, doctors, and ownership claims. |
| **Catalog Management** | Platform Catalog | Manage platform catalog products and fulfillment partners. |
| **Orders & Fulfillment** | Reports & Disputes, Delivery Dispatch, Field Executive performance | Handle customer disputes, monitor rider dispatch jobs, and track onboarding. |
| **Local Services** | Overview, Appointments & Jobs, Quotations, Reviews & Ratings, Transport & Vehicles | Monitor service requests, quotations, review moderation, and cab/auto/goods fleet. |
| **App Experience & Marketing** | App UI Control, Customer Experience, Offers & Promos | Configure customer home banners/slides, recommendations, and promo moderation. |
| **Users & Access Control** | Customer Hub, Rider Management, Admins & Access, Audit Trail | Manage customer accounts, approve rider applications, manage admin roles, and inspect audit logs. |

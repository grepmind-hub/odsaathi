# OdSaathi Doctor & Healthcare Operations User Guide

This guide covers the complete end-to-end workflow for onboarding doctors under a Pharmacy or Clinic (e.g., **OdSaathi Demo Pharmacy & Healthcare**), verifying credentials in Admin, configuring schedules so **Today** and **Tomorrow** availability appears to customers, inviting existing verified doctors, managing **Walk-in Tokens**, and handling **Appointments**.

---

## Live Status Check: OdSaathi Demo Pharmacy & Healthcare

- **Business**: `OdSaathi Demo Pharmacy & Healthcare` (`medical`, `approved`, `verified`)
- **Doctors currently linked**:
  1. **Dr.Sanidhi Nayak** (`MBBS, MD`, `DR9876543210`, Fee: ₹300)
     - Profile Verification: `pending_verification` (`is_public_approved = false`)
     - Location Association: `pending_admin_approval`
     - Schedule Rules: **0** (not yet configured)
  2. **Dr.Manoj Dash** (`MBBS, MD`, `DR12345678890`, Fee: ₹400)
     - Profile Verification: `pending_verification` (`is_public_approved = false`)
     - Location Association: `pending_admin_approval`
     - Schedule Rules: **0** (not yet configured)

> **Why they are not visible in Today / Tomorrow availability yet:**
> Customer discovery (`GET /api/v1/doctors`) only lists doctors when **all three** are true:
> 1. `verification_status = 'verified'` and `is_public_approved = true`
> 2. `association_status = 'approved'` and `is_active = true`
> 3. At least one active schedule rule in `doctor_schedule_rules` has materialized slots for **Today** or **Tomorrow** (`Asia/Kolkata`).

---

## Step 1: Add a New Doctor (Merchant App)

1. Open the **OdSaathi Mobile App** signed in as the Pharmacy/Clinic merchant.
2. Go to **Profile -> Merchant Workspace -> Healthcare & Doctors**.
3. Tap **Add Doctor** and fill in:
   - **Full Name** (e.g., `Dr. Sanidhi Nayak`)
   - **Qualifications** (e.g., `MBBS, MD`)
   - **Primary Specialization** & optional secondary specializations
   - **Medical Registration Number** & **Registration Authority** (e.g., `Odisha Council of Medical Registration`)
   - **Consultation Fee (₹)** and **Languages Spoken** (e.g., `English, Odia`)
4. Submit. This creates:
   - A centralized `doctor_profiles` record (`pending_verification`)
   - A `doctor_locations` link to your Pharmacy/Clinic (`pending_admin_approval`)

---

## Step 2: Approve Doctor & Location Association (Admin Web)

1. Sign in to **Admin Web** (`https://admin.odsaathi.com/admin/login`).
2. Open **Healthcare Admin** from the left sidebar.
3. Under **Pending Doctor Verifications**:
   - Review the doctor's registration number and authority.
   - Click **Verify / Approve** (`verification_status -> verified`, `is_public_approved -> true`).
4. Under **Pending Doctor-Location Associations**:
   - Approve the association linking the doctor to **OdSaathi Demo Pharmacy & Healthcare** (`association_status -> approved`).

---

## Step 3: Invite an Existing Verified Doctor (Merchant App)

If a doctor is already registered and verified on OdSaathi (for example, at another clinic):
1. In **Merchant Workspace -> Healthcare & Doctors**, tap **Invite Doctor** (**Invite Verified Doctor**).
2. Search or enter the verified doctor's details and set your clinic's **Consultation Fee (₹)**.
3. Tap **Invite**.
4. The doctor accepts from their **Doctor Workspace**, and Admin approves the new location link if required.

---

## Step 4: Configure Schedule & Availability (Merchant or Doctor)

Once the doctor's profile and location association are **approved**:
1. Open **Merchant Workspace -> Healthcare & Doctors -> Schedules** (or **Doctor Workspace -> Schedules**).
2. Tap **Create Schedule**:
   - **Doctor**: Select the approved visiting doctor (e.g., `Dr. Sanidhi Nayak` or `Dr. Manoj Dash`).
   - **Recurrence**: `Weekly`, `Daily`, or `Specific Date`.
   - **Weekdays**: Select active days (make sure **Saturday** and **Sunday** are included if validating Today & Tomorrow).
   - **Session Timing**: Set **Start Time** (e.g., `09:00`) and **End Time** (e.g., `13:00` or `20:00`), plus optional **Break Start / End**.
   - **Appointment Duration (mins)**: e.g., `15` or `20` mins.
   - **Booking Mode**:
     - `Appointment Only` — pre-booked time slots only
     - `Walk-in Only` — walk-in queue tokens only
     - `Both (Appointment & Walk-in)` — supports online slot booking + walk-in tokens
   - **Walk-in Quota**: Number of walk-in tokens allowed per session (when walk-in is enabled).
3. Tap **Save**. The backend validates that there is no time conflict with the doctor's other clinic locations and immediately materializes bookable `Asia/Kolkata` slots.

---

## Step 5: View Today & Tomorrow Availability & Book Appointment (Customer App)

1. Open the **OdSaathi Customer App** -> **Explore / Doctors** (or open **OdSaathi Demo Pharmacy & Healthcare** -> **Doctors** tab).
2. Use the availability filter pills:
   - **Today**: Shows doctors with open/available slots today (`Asia/Kolkata`).
   - **Tomorrow**: Shows doctors with open/available slots tomorrow.
   - **This Week**: Shows doctors available in the next 7 days.
3. Tap a doctor card to open **Doctor Profile**, view their clinic locations, fee, and next available session, then tap **View Slots**.
4. Select **Today** or **Tomorrow**, pick an available time slot, enter patient details, and tap **Confirm Booking**.

---

## Step 6: Walk-in Token & Appointment Queue Management

### Issuing a Walk-in Token (At the Pharmacy / Clinic Desk)
1. In **Merchant Workspace -> Healthcare & Doctors -> Appointments / Walk-ins**, select **Issue Walk-in Token**.
2. Choose the doctor, active session, and patient name/phone.
3. The system assigns the next sequential token number within the session's `walk_in_quota`.

### Managing Appointments
1. View incoming bookings under **Appointments**.
2. Update appointment status as the patient arrives:
   - **Confirm** (if pending)
   - **Check In / In Consultation**
   - **Complete** (after consultation)
   - **Cancel** or **No-Show** (releases slot capacity where applicable)

### Blocking Leave / Half-Day Exceptions
- In **Schedules -> Exceptions**, add a date exception (`unavailable` or `modified_hours`) for a specific date to immediately block or adjust slots for that day without deleting the weekly rule.

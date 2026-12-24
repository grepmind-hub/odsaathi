package main

import (
	"database/sql"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strings"

	"abashyaka/backend/internal/platformcatalog"
	"abashyaka/backend/pkg/database"
	"github.com/google/uuid"
)

// Phase 9B.8A Stage 1: Admin merchant operations.
// Admin-created businesses use the SAME underlying records and lifecycle as
// self-registration (pending -> approve -> verified); no parallel registry.
// Owner accounts are resolved/created by phone (passwordless OTP login
// applies unchanged); creator != later approver is preserved by routing
// approvals through the existing maker-checker endpoints.

type adminCreateBusinessRequest struct {
	Name           string   `json:"name"`
	CategorySlug   string   `json:"category_slug"`
	OwnerPhoneE164 string   `json:"owner_phone_e164"`
	Description    *string  `json:"description"`
	PhoneE164      *string  `json:"phone_e164"`
	WhatsAppE164   *string  `json:"whatsapp_e164"`
	AddressText    string   `json:"address_text"`
	Locality       string   `json:"locality"`
	City           string   `json:"city"`
	PostalCode     string   `json:"postal_code"`
	Latitude       *float64 `json:"latitude"`
	Longitude      *float64 `json:"longitude"`
}

func adminCreateBusiness(db *database.DB, w http.ResponseWriter, r *http.Request, adminID string) {
	r.Body = http.MaxBytesReader(w, r.Body, 32<<10)
	decoder := json.NewDecoder(r.Body)
	decoder.DisallowUnknownFields()
	var req adminCreateBusinessRequest
	if err := decoder.Decode(&req); err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Invalid business details.")
		return
	}
	if err := decoder.Decode(&struct{}{}); !errors.Is(err, io.EOF) {
		writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Invalid business details.")
		return
	}
	trim := func(s string) string { return strings.TrimSpace(s) }
	req.Name, req.CategorySlug = trim(req.Name), trim(req.CategorySlug)
	req.AddressText, req.Locality = trim(req.AddressText), trim(req.Locality)
	req.City, req.PostalCode = trim(req.City), trim(req.PostalCode)
	ownerPhone := canonicalIndianBusinessPhone(req.OwnerPhoneE164)
	bizPhone := ownerPhone
	if req.PhoneE164 != nil && trim(*req.PhoneE164) != "" {
		bizPhone = canonicalIndianBusinessPhone(*req.PhoneE164)
	}
	whatsApp := bizPhone
	if req.WhatsAppE164 != nil && trim(*req.WhatsAppE164) != "" {
		whatsApp = canonicalIndianBusinessPhone(*req.WhatsAppE164)
	}
	description := ""
	if req.Description != nil {
		description = trim(*req.Description)
	}
	city := strings.ToLower(req.City)
	if len([]rune(req.Name)) < 2 || len([]rune(req.Name)) > 100 || req.CategorySlug == "" || len(req.CategorySlug) > 100 ||
		len([]rune(req.AddressText)) < 5 || len([]rune(req.AddressText)) > 240 ||
		len([]rune(req.Locality)) < 2 || len([]rune(req.Locality)) > 100 || len(req.PostalCode) != 6 || !digitsOnly(req.PostalCode) ||
		city != "cuttack" && city != "jajpur" ||
		!validIndianMobile(ownerPhone) || !validIndianMobile(bizPhone) || !validOptionalIndianMobile(whatsApp) ||
		req.Latitude == nil || req.Longitude == nil ||
		*req.Latitude < -90 || *req.Latitude > 90 || *req.Longitude < -180 || *req.Longitude > 180 {
		writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Review the required business name, category, owner phone, address, PIN and location fields.")
		return
	}
	ctx := r.Context()
	tx, err := db.BeginTxx(ctx, nil)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to start business creation.")
		return
	}
	defer tx.Rollback()
	covered, err := platformcatalog.MerchantRegistrationCovered(ctx, tx, req.City, req.Locality, req.PostalCode, *req.Latitude, *req.Longitude)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to verify business location coverage.")
		return
	}
	if !covered {
		writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Enter the approved locality and its PIN code, and place the GPS pin within that service area.")
		return
	}
	var storedCategory string
	if err := tx.QueryRowxContext(ctx, `
		SELECT storage.slug FROM categories storage
		WHERE storage.slug = $1 AND storage.is_active`, merchantRegistrationStorageSlug(req.CategorySlug)).Scan(&storedCategory); err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Choose an active business category.")
		return
	}
	if _, err := tx.ExecContext(ctx, `SELECT pg_advisory_xact_lock(hashtextextended(
		'merchant-premises:'||merchant_premises_key($1,$2,$3,$4),0))`, req.Name, req.AddressText, req.City, req.PostalCode); err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to check existing registrations.")
		return
	}
	var existingID string
	err = tx.QueryRowxContext(ctx, `SELECT id::text FROM businesses
		WHERE merchant_premises_key(name,address_text,city,postal_code) = merchant_premises_key($1,$2,$3,$4)
		AND status IN ('pending','pending_review','draft','approved') LIMIT 1`,
		req.Name, req.AddressText, req.City, req.PostalCode).Scan(&existingID)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to check existing registrations.")
		return
	}
	if existingID != "" {
		writeJSON(w, http.StatusConflict, envelope{"error": map[string]any{
			"code": "BUSINESS_REGISTRATION_CONFLICT", "message": "An application already exists for these premises.",
			"business_id": existingID,
		}})
		return
	}
	// Resolve or create the owner user by phone (passwordless OTP applies unchanged).
	var ownerID string
	ownerCreated := false
	err = tx.QueryRowxContext(ctx, `INSERT INTO users (phone_e164, status, preferred_language)
		VALUES ($1, 'active', 'en') ON CONFLICT (phone_e164) DO NOTHING RETURNING id::text`, ownerPhone).Scan(&ownerID)
	if errors.Is(err, sql.ErrNoRows) {
		if err := tx.QueryRowxContext(ctx, `SELECT id::text FROM users WHERE phone_e164 = $1`, ownerPhone).Scan(&ownerID); err != nil {
			writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to resolve the merchant owner account.")
			return
		}
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to resolve the merchant owner account.")
		return
	} else {
		ownerCreated = true
	}
	for _, role := range []string{"customer", "merchant"} {
		if _, err := tx.ExecContext(ctx, `INSERT INTO user_roles (user_id, role) VALUES ($1, $2) ON CONFLICT DO NOTHING`, ownerID, role); err != nil {
			writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to activate merchant access.")
			return
		}
	}
	id := uuid.NewString()
	slug := slugify(req.Name) + "-" + strings.ReplaceAll(id[:8], "-", "")
	var businessID string
	err = tx.QueryRowxContext(ctx, `
		INSERT INTO businesses (id,owner_user_id,name,slug,description,category_slug,phone_e164,whatsapp_e164,address_text,locality,city,postal_code,location,status,verification_status,time_zone,onboarding_source,delivery_enabled)
		VALUES ($1,$2,$3,$4,NULLIF($5,''),$6,$7,$8,$9,$10,$11,$12,ST_SetSRID(ST_MakePoint($13,$14),4326)::geography,'pending','pending','Asia/Kolkata','admin',false)
		RETURNING id::text
	`, id, ownerID, req.Name, slug, description, storedCategory, bizPhone, whatsApp, req.AddressText, req.Locality, city, req.PostalCode, *req.Longitude, *req.Latitude).Scan(&businessID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to save the business listing.")
		return
	}
	if _, err := tx.ExecContext(ctx, `INSERT INTO professional_profiles (business_id, service_radius_m)
		VALUES ($1, 5000) ON CONFLICT (business_id) DO UPDATE SET service_radius_m = EXCLUDED.service_radius_m`, businessID); err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to configure service coverage radius.")
		return
	}
	if _, err := tx.ExecContext(ctx, `INSERT INTO business_members (business_id, user_id, role, status) VALUES ($1,$2,'owner','active')`, businessID, ownerID); err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to link the owner to the new business.")
		return
	}
	for weekday := 0; weekday < 7; weekday++ {
		if _, err := tx.ExecContext(ctx, `INSERT INTO business_hours (business_id, weekday, opens_at, closes_at, is_closed) VALUES ($1,$2,'09:00','21:00',false)`, businessID, weekday); err != nil {
			writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to save operating hours.")
			return
		}
	}
	if _, err := tx.ExecContext(ctx, `INSERT INTO audit_logs (actor_user_id, action, target_type, target_id, reason, created_at)
		VALUES ($1,'create_business_admin','business',$2,'Created by administrator',now())`, adminID, businessID); err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to record listing activity.")
		return
	}
	if err := tx.Commit(); err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to complete business creation.")
		return
	}
	writeJSON(w, http.StatusCreated, envelope{"data": map[string]interface{}{
		"id": businessID, "slug": slug, "status": "pending",
		"owner_user_id": ownerID, "owner_created": ownerCreated,
	}})
}

func adminUpdateBusiness(db *database.DB, w http.ResponseWriter, r *http.Request, adminID string) {
	bizID := r.PathValue("id")
	var req struct {
		Name         *string `json:"name"`
		Description  *string `json:"description"`
		CategorySlug *string `json:"category_slug"`
		AddressText  *string `json:"address_text"`
		Locality     *string `json:"locality"`
		City         *string `json:"city"`
		PostalCode   *string `json:"postal_code"`
		PhoneE164    *string `json:"phone_e164"`
		WhatsAppE164 *string `json:"whatsapp_e164"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 32<<10)).Decode(&req); err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Invalid business details.")
		return
	}
	trim := func(s string) string { return strings.TrimSpace(s) }
	setParts := []string{}
	args := []interface{}{bizID}
	argIdx := 2
	add := func(col string, val interface{}) {
		setParts = append(setParts, col+" = $"+itoa(argIdx))
		args = append(args, val)
		argIdx++
	}
	if req.Name != nil {
		if n := len([]rune(trim(*req.Name))); n < 2 || n > 100 {
			writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Business name must be 2-100 characters.")
			return
		}
		add("name", trim(*req.Name))
	}
	if req.Description != nil {
		add("description", trim(*req.Description))
	}
	if req.CategorySlug != nil {
		var stored string
		if err := db.QueryRowxContext(r.Context(), `SELECT slug FROM categories WHERE slug = $1 AND is_active`, merchantRegistrationStorageSlug(trim(*req.CategorySlug))).Scan(&stored); err != nil {
			writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Choose an active business category.")
			return
		}
		add("category_slug", stored)
	}
	if req.AddressText != nil {
		add("address_text", trim(*req.AddressText))
	}
	if req.Locality != nil {
		add("locality", trim(*req.Locality))
	}
	if req.City != nil {
		city := strings.ToLower(trim(*req.City))
		if city != "cuttack" && city != "jajpur" {
			writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Only Cuttack and Jajpur are supported.")
			return
		}
		add("city", city)
	}
	if req.PostalCode != nil {
		if len(trim(*req.PostalCode)) != 6 || !digitsOnly(trim(*req.PostalCode)) {
			writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Postal code must be 6 digits.")
			return
		}
		add("postal_code", trim(*req.PostalCode))
	}
	if req.PhoneE164 != nil {
		phone := canonicalIndianBusinessPhone(*req.PhoneE164)
		if !validOptionalIndianMobile(phone) {
			writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Use a valid Indian mobile number.")
			return
		}
		add("phone_e164", phone)
	}
	if req.WhatsAppE164 != nil {
		phone := canonicalIndianBusinessPhone(*req.WhatsAppE164)
		if !validOptionalIndianMobile(phone) {
			writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Use a valid Indian mobile number.")
			return
		}
		add("whatsapp_e164", phone)
	}
	if len(setParts) == 0 {
		writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "No fields to update.")
		return
	}
	setParts = append(setParts, "updated_at = now()")
	query := "UPDATE businesses SET " + strings.Join(setParts, ", ") + " WHERE id = $1"
	result, err := db.ExecContext(r.Context(), query, args...)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to update the business.")
		return
	}
	if n, _ := result.RowsAffected(); n == 0 {
		writeError(w, http.StatusNotFound, "NOT_FOUND", "Business not found.")
		return
	}
	if _, err := db.ExecContext(r.Context(), `INSERT INTO audit_logs (actor_user_id, action, target_type, target_id, reason, created_at)
		VALUES ($1,'edit_business_admin','business',$2,'Edited by administrator',now())`, adminID, bizID); err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to record the edit.")
		return
	}
	writeJSON(w, http.StatusOK, envelope{"data": map[string]interface{}{"id": bizID, "status": "updated"}})
}

func adminTransitionBusiness(db *database.DB, w http.ResponseWriter, r *http.Request, adminID, from, to, action, defaultReason string) {
	bizID := r.PathValue("id")
	var body struct {
		Reason string `json:"reason"`
	}
	_ = json.NewDecoder(http.MaxBytesReader(w, r.Body, 16<<10)).Decode(&body)
	reason := strings.TrimSpace(body.Reason)
	if len([]rune(reason)) > 500 {
		writeError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Reason is too long.")
		return
	}
	if reason == "" {
		reason = defaultReason
	}
	ctx := r.Context()
	tx, err := db.BeginTxx(ctx, nil)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to update business status.")
		return
	}
	defer tx.Rollback()
	result, err := tx.ExecContext(ctx, `UPDATE businesses SET status=$3, updated_at=now() WHERE id=$1 AND status=$2`, bizID, from, to)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to update business status.")
		return
	}
	if n, _ := result.RowsAffected(); n == 0 {
		var exists bool
		if err := tx.GetContext(ctx, &exists, `SELECT EXISTS(SELECT 1 FROM businesses WHERE id=$1)`, bizID); err != nil {
			writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to check business status.")
		} else if exists {
			writeError(w, http.StatusConflict, "BUSINESS_STATE_CONFLICT", "Business is not in a state that allows this action.")
		} else {
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Business not found.")
		}
		return
	}
	if _, err := tx.ExecContext(ctx, `INSERT INTO audit_logs (actor_user_id, action, target_type, target_id, reason, created_at)
		VALUES ($1,$2,'business',$3,$4,now())`, adminID, action, bizID, reason); err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to record the status change.")
		return
	}
	if err := tx.Commit(); err != nil {
		writeError(w, http.StatusInternalServerError, "INTERNAL_ERROR", "Unable to complete the status change.")
		return
	}
	writeJSON(w, http.StatusOK, envelope{"data": map[string]interface{}{"id": bizID, "status": to}})
}

func adminSuspendBusiness(db *database.DB, w http.ResponseWriter, r *http.Request, adminID string) {
	adminTransitionBusiness(db, w, r, adminID, "approved", "suspended", "suspend_business", "Suspended by administrator")
}

func adminReactivateBusiness(db *database.DB, w http.ResponseWriter, r *http.Request, adminID string) {
	adminTransitionBusiness(db, w, r, adminID, "suspended", "approved", "reactivate_business", "Reactivated by administrator")
}


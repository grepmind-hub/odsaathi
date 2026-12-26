package handoverotp

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"strings"

	"github.com/jmoiron/sqlx"
)

type ExceptionRequest struct {
	SubjectType SubjectType    `json:"subject_type"`
	SubjectID   string         `json:"subject_id"`
	Purpose     Purpose        `json:"purpose"`
	Reason      string         `json:"reason"`
	Evidence    map[string]any `json:"evidence"`
	HighRisk    bool           `json:"high_risk"`
}

// RequestException creates a controlled exception-resolution request. High-risk
// exceptions (delivery/goods handover or explicitly flagged) require maker-checker
// approval by a second admin before taking effect.
func (e *Engine) RequestException(ctx context.Context, adminID string, req ExceptionRequest) (string, error) {
	reason := strings.TrimSpace(req.Reason)
	if len([]rune(reason)) < 10 || len([]rune(reason)) > 500 {
		return "", newError(http.StatusBadRequest, "VALIDATION_ERROR", "Exception reason must be 10–500 characters.")
	}
	if req.SubjectType == "" || strings.TrimSpace(req.SubjectID) == "" || req.Purpose == "" {
		return "", newError(http.StatusBadRequest, "VALIDATION_ERROR", "subject_type, subject_id, and purpose are required.")
	}
	highRisk := req.HighRisk || req.Purpose == PurposeDelivery || req.Purpose == PurposeGoodsHandover
	evBytes, _ := json.Marshal(req.Evidence)
	if len(evBytes) == 0 {
		evBytes = []byte("{}")
	}

	var exceptionID string
	err := e.db.Transaction(ctx, func(tx *sqlx.Tx) error {
		var verID sql.NullString
		_ = tx.GetContext(ctx, &verID, `
			SELECT id::text FROM handover_verifications
			WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3
			ORDER BY issued_at DESC LIMIT 1`, string(req.SubjectType), req.SubjectID, string(req.Purpose))

		if err := tx.QueryRowxContext(ctx, `
			INSERT INTO handover_verification_exceptions (
				subject_type, subject_id, purpose, verification_id, requested_by, reason, evidence, high_risk, status
			) VALUES ($1, $2::uuid, $3, NULLIF($4,'')::uuid, $5::uuid, $6, $7::jsonb, $8, 'pending_approval')
			RETURNING id::text`,
			string(req.SubjectType), req.SubjectID, string(req.Purpose), verID.String, adminID, reason, string(evBytes), highRisk,
		).Scan(&exceptionID); err != nil {
			return err
		}
		return e.appendEventTx(ctx, tx, verID.String, req.SubjectType, req.SubjectID, req.Purpose, adminID, "admin", "exception_requested", map[string]any{
			"exception_id": exceptionID,
			"high_risk":    highRisk,
		})
	})
	return exceptionID, err
}

// DecideException approves or rejects a pending exception, enforcing maker-checker
// separation (checker must differ from maker). Never bypasses payment or COD controls.
func (e *Engine) DecideException(ctx context.Context, checkerAdminID, exceptionID, decision, notes string) error {
	if decision != "approved" && decision != "rejected" {
		return newError(http.StatusBadRequest, "VALIDATION_ERROR", "Decision must be approved or rejected.")
	}
	trimmedNotes := strings.TrimSpace(notes)
	if len([]rune(trimmedNotes)) < 5 || len([]rune(trimmedNotes)) > 500 {
		return newError(http.StatusBadRequest, "VALIDATION_ERROR", "Decision notes must be 5–500 characters.")
	}

	return e.db.Transaction(ctx, func(tx *sqlx.Tx) error {
		var subjectType, subjectID, purpose, requestedBy, status string
		var verificationID sql.NullString
		err := tx.QueryRowxContext(ctx, `
			SELECT subject_type, subject_id::text, purpose, requested_by::text, status, verification_id::text
			FROM handover_verification_exceptions
			WHERE id = $1::uuid FOR UPDATE`, exceptionID).
			Scan(&subjectType, &subjectID, &purpose, &requestedBy, &status, &verificationID)
		if errors.Is(err, sql.ErrNoRows) {
			return newError(http.StatusNotFound, "NOT_FOUND", "Exception request not found.")
		}
		if err != nil {
			return err
		}
		if status != "pending_approval" {
			return newError(http.StatusConflict, "ALREADY_DECIDED", "This exception request has already been decided.")
		}
		if requestedBy == checkerAdminID {
			return newError(http.StatusForbidden, "MAKER_CHECKER_VIOLATION", "A different admin must approve or reject this exception.")
		}
		if _, err := tx.ExecContext(ctx, `
			UPDATE handover_verification_exceptions
			SET status = $2, approved_by = $3::uuid, decision_notes = $4, decided_at = now()
			WHERE id = $1::uuid`, exceptionID, decision, checkerAdminID, trimmedNotes); err != nil {
			return err
		}
		if decision == "approved" {
			if _, err := tx.ExecContext(ctx, `
				UPDATE handover_verifications
				SET invalidated_at = now(), invalidation_reason = 'exception_approved'
				WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3
				  AND consumed_at IS NULL AND invalidated_at IS NULL`, subjectType, subjectID, purpose); err != nil {
				return err
			}
		}
		evType := "exception_rejected"
		if decision == "approved" {
			evType = "exception_approved"
		}
		return e.appendEventTx(ctx, tx, verificationID.String, SubjectType(subjectType), subjectID, Purpose(purpose), checkerAdminID, "admin", evType, map[string]any{
			"exception_id": exceptionID,
		})
	})
}

func (e *Engine) ListExceptions(ctx context.Context, statusFilter string) ([]map[string]any, error) {
	q := `SELECT id::text, subject_type, subject_id::text, purpose, requested_by::text, reason, evidence, high_risk, status, approved_by::text, decision_notes, created_at, decided_at
	      FROM handover_verification_exceptions`
	var args []any
	if statusFilter != "" {
		q += ` WHERE status = $1`
		args = append(args, statusFilter)
	}
	q += ` ORDER BY created_at DESC LIMIT 100`
	rows, err := e.db.QueryxContext(ctx, q, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []map[string]any
	for rows.Next() {
		m := map[string]any{}
		if err := rows.MapScan(m); err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

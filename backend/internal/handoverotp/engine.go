package handoverotp

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jmoiron/sqlx"
	"odsaathi/backend/pkg/config"
	"odsaathi/backend/pkg/database"
)

// Engine implements the reusable Handover & Completion Verification Engine.
type Engine struct {
	db               *database.DB
	keys             *KeyRing
	policy           Policy
	proximityChecker LocationProximityChecker
}

// NewEngine constructs an Engine from validated configuration. Fails closed if
// independent handover keys are missing or invalid.
func NewEngine(db *database.DB, cfg *config.Config) (*Engine, error) {
	kr, err := NewKeyRingFromConfig(cfg)
	if err != nil {
		return nil, err
	}
	return &Engine{
		db:   db,
		keys: kr,
		policy: Policy{
			PickupTTL:   cfg.HandoverOTPPickupTTL,
			DeliveryTTL: cfg.HandoverOTPDeliveryTTL,
			ServiceTTL:  cfg.HandoverOTPServiceTTL,
			MaxAttempts: cfg.HandoverOTPMaxAttempts,
			LockoutBase: cfg.HandoverOTPLockoutBase,
			Cooldown:    cfg.HandoverOTPCooldown,
			GPSRequired: cfg.HandoverGPSValidationEnabled,
			SMSFallback: cfg.HandoverSMSFallbackEnabled,
		},
	}, nil
}

// NewEngineWithKeys constructs an Engine with explicit KeyRing & Policy (for tests).
func NewEngineWithKeys(db *database.DB, kr *KeyRing, policy Policy) *Engine {
	return &Engine{db: db, keys: kr, policy: policy}
}

// SetProximityChecker attaches the shared Location Tracking proximity checker.
func (e *Engine) SetProximityChecker(checker LocationProximityChecker) {
	e.proximityChecker = checker
}

func (e *Engine) Policy() Policy { return e.policy }

// EnsureActive idempotently returns an open, valid verification code for the
// subject+purpose+assignment, or creates one transactionally. If an open code
// exists for a stale assignment, it invalidates the stale code and issues a new
// one without resetting lockout state.
func (e *Engine) EnsureActive(ctx context.Context, tx *sqlx.Tx, p IssueParams) (*VerificationView, error) {
	if tx == nil {
		var out *VerificationView
		err := e.db.Transaction(ctx, func(inner *sqlx.Tx) error {
			var e2 error
			out, e2 = e.ensureActiveTx(ctx, inner, p)
			return e2
		})
		return out, err
	}
	return e.ensureActiveTx(ctx, tx, p)
}

func (e *Engine) ensureActiveTx(ctx context.Context, tx *sqlx.Tx, p IssueParams) (*VerificationView, error) {
	if strings.TrimSpace(p.SubjectID) == "" {
		return nil, newError(http.StatusBadRequest, "INVALID_SUBJECT", "Subject ID is required.")
	}
	ttl := p.TTL
	if ttl <= 0 {
		ttl = e.policy.TTLForPurpose(p.Purpose)
	}

	var id string
	var assignmentID, assigneeID, recipientID sql.NullString
	var keyVersion, attempts, maxAttempts int
	var ciphertext []byte
	var issuedAt, expiresAt time.Time
	var lockedUntil sql.NullTime

	err := tx.QueryRowxContext(ctx, `
		SELECT id::text, assignment_id::text, assignee_user_id::text, recipient_user_id::text,
		       key_version, code_ciphertext, issued_at, expires_at, attempts, max_attempts, locked_until
		FROM handover_verifications
		WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3
		  AND consumed_at IS NULL AND invalidated_at IS NULL
		ORDER BY issued_at DESC LIMIT 1 FOR UPDATE`,
		string(p.SubjectType), p.SubjectID, string(p.Purpose),
	).Scan(&id, &assignmentID, &assigneeID, &recipientID, &keyVersion, &ciphertext, &issuedAt, &expiresAt, &attempts, &maxAttempts, &lockedUntil)

	now := time.Now().UTC()
	if err == nil {
		sameAssignment := strings.TrimSpace(assignmentID.String) == strings.TrimSpace(p.AssignmentID) &&
			strings.TrimSpace(assigneeID.String) == strings.TrimSpace(p.AssigneeUserID)
		if sameAssignment && expiresAt.After(now) {
			code, decErr := e.keys.Decrypt(keyVersion, id, p.SubjectType, p.SubjectID, p.Purpose, ciphertext)
			if decErr == nil {
				var lu *time.Time
				if lockedUntil.Valid && lockedUntil.Time.After(now) {
					t := lockedUntil.Time
					lu = &t
				}
				return &VerificationView{
					VerificationID:   id,
					SubjectType:      string(p.SubjectType),
					SubjectID:        p.SubjectID,
					Purpose:          string(p.Purpose),
					Code:             code,
					IssuedAt:         issuedAt,
					ExpiresAt:        expiresAt,
					ExpiresInSeconds: int(expiresAt.Sub(now).Seconds()),
					Attempts:         attempts,
					MaxAttempts:      maxAttempts,
					LockedUntil:      lu,
				}, nil
			}
		}
		reason := "replaced_by_auto_issue"
		if !sameAssignment {
			reason = "assignment_changed"
		} else if !expiresAt.After(now) {
			reason = "expired_replaced"
		}
		if _, invErr := tx.ExecContext(ctx, `
			UPDATE handover_verifications SET invalidated_at = now(), invalidation_reason = $2
			WHERE id = $1::uuid`, id, reason); invErr != nil {
			return nil, invErr
		}
	} else if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}

	// Carry forward accumulated attempts and lockout state across same-subject codes.
	prevAttempts, prevLockouts, prevLockedUntil, err := e.latestLockoutStateTx(ctx, tx, p.SubjectType, p.SubjectID, p.Purpose)
	if err != nil {
		return nil, err
	}
	return e.insertNewVerificationTx(ctx, tx, p, ttl, prevAttempts, prevLockouts, prevLockedUntil, "issued")
}

func (e *Engine) latestLockoutStateTx(ctx context.Context, tx *sqlx.Tx, st SubjectType, sid string, purpose Purpose) (int, int, sql.NullTime, error) {
	var attempts, lockouts int
	var lockedUntil sql.NullTime
	err := tx.QueryRowxContext(ctx, `
		SELECT attempts, lockout_count, locked_until
		FROM handover_verifications
		WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3
		ORDER BY issued_at DESC LIMIT 1`,
		string(st), sid, string(purpose),
	).Scan(&attempts, &lockouts, &lockedUntil)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, 0, sql.NullTime{}, nil
	}
	if err != nil {
		return 0, 0, sql.NullTime{}, err
	}
	if lockedUntil.Valid && !lockedUntil.Time.After(time.Now().UTC()) {
		// Lockout window expired; reset attempt counter for the new window, retain lockout_count for escalation.
		return 0, lockouts, sql.NullTime{}, nil
	}
	return attempts, lockouts, lockedUntil, nil
}

func (e *Engine) insertNewVerificationTx(ctx context.Context, tx *sqlx.Tx, p IssueParams, ttl time.Duration, attempts, lockoutCount int, lockedUntil sql.NullTime, eventType string) (*VerificationView, error) {
	code, err := GenerateSixDigitCode()
	if err != nil {
		return nil, err
	}
	verificationID := uuid.NewString()
	ver := e.keys.ActiveVersion
	digest, err := e.keys.ComputeHMAC(ver, verificationID, p.SubjectType, p.SubjectID, p.Purpose, p.AssignmentID, code)
	if err != nil {
		return nil, err
	}
	ciphertext, err := e.keys.Encrypt(ver, verificationID, p.SubjectType, p.SubjectID, p.Purpose, code)
	if err != nil {
		return nil, err
	}
	maxAtt := e.policy.MaxAttempts
	if maxAtt <= 0 {
		maxAtt = 5
	}
	now := time.Now().UTC()
	expiresAt := now.Add(ttl)
	role := p.ActorRole
	if role == "" {
		role = "system"
	}

	_, err = tx.ExecContext(ctx, `
		INSERT INTO handover_verifications (
			id, subject_type, subject_id, purpose, assignment_id, assignee_user_id, recipient_user_id,
			key_version, code_hmac, code_ciphertext, issued_by, issued_at, expires_at,
			attempts, max_attempts, lockout_count, locked_until
		) VALUES (
			$1::uuid, $2, $3::uuid, $4, NULLIF($5,'')::uuid, NULLIF($6,'')::uuid, NULLIF($7,'')::uuid,
			$8, $9, $10, NULLIF($11,'')::uuid, $12, $13,
			$14, $15, $16, $17
		)`,
		verificationID, string(p.SubjectType), p.SubjectID, string(p.Purpose),
		strings.TrimSpace(p.AssignmentID), strings.TrimSpace(p.AssigneeUserID), strings.TrimSpace(p.RecipientUserID),
		ver, digest, ciphertext, strings.TrimSpace(p.IssuedBy), now, expiresAt,
		attempts, maxAtt, lockoutCount, lockedUntil,
	)
	if err != nil {
		return nil, err
	}
	if err := e.appendEventTx(ctx, tx, verificationID, p.SubjectType, p.SubjectID, p.Purpose, p.IssuedBy, role, eventType, map[string]any{
		"key_version": ver,
		"ttl_seconds": int(ttl.Seconds()),
	}); err != nil {
		return nil, err
	}

	var lu *time.Time
	if lockedUntil.Valid && lockedUntil.Time.After(now) {
		t := lockedUntil.Time
		lu = &t
	}
	return &VerificationView{
		VerificationID:   verificationID,
		SubjectType:      string(p.SubjectType),
		SubjectID:        p.SubjectID,
		Purpose:          string(p.Purpose),
		Code:             code,
		IssuedAt:         now,
		ExpiresAt:        expiresAt,
		ExpiresInSeconds: int(ttl.Seconds()),
		Attempts:         attempts,
		MaxAttempts:      maxAtt,
		LockedUntil:      lu,
	}, nil
}

// ViewActive decrypts and returns the active verification code without regenerating it.
func (e *Engine) ViewActive(ctx context.Context, p ViewParams) (*VerificationView, error) {
	var out *VerificationView
	err := e.db.Transaction(ctx, func(tx *sqlx.Tx) error {
		var id string
		var recipientID sql.NullString
		var keyVersion, attempts, maxAttempts int
		var ciphertext []byte
		var issuedAt, expiresAt time.Time
		var lockedUntil sql.NullTime

		err := tx.QueryRowxContext(ctx, `
			SELECT id::text, recipient_user_id::text, key_version, code_ciphertext,
			       issued_at, expires_at, attempts, max_attempts, locked_until
			FROM handover_verifications
			WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3
			  AND consumed_at IS NULL AND invalidated_at IS NULL
			ORDER BY issued_at DESC LIMIT 1`,
			string(p.SubjectType), p.SubjectID, string(p.Purpose),
		).Scan(&id, &recipientID, &keyVersion, &ciphertext, &issuedAt, &expiresAt, &attempts, &maxAttempts, &lockedUntil)
		if errors.Is(err, sql.ErrNoRows) {
			return newError(http.StatusNotFound, "VERIFICATION_NOT_FOUND", "No active verification code exists.")
		}
		if err != nil {
			return err
		}
		if recipientID.Valid && strings.TrimSpace(p.ViewerUserID) != "" && recipientID.String != p.ViewerUserID {
			return newError(http.StatusForbidden, "FORBIDDEN", "You are not authorized to view this verification code.")
		}
		now := time.Now().UTC()
		if !expiresAt.After(now) {
			return newError(http.StatusConflict, "CODE_EXPIRED", "Verification code has expired; renew or regenerate it.")
		}
		code, err := e.keys.Decrypt(keyVersion, id, p.SubjectType, p.SubjectID, p.Purpose, ciphertext)
		if err != nil {
			return err
		}
		role := p.ViewerRole
		if role == "" {
			role = "customer"
		}
		if err := e.appendEventTx(ctx, tx, id, p.SubjectType, p.SubjectID, p.Purpose, p.ViewerUserID, role, "viewed", nil); err != nil {
			return err
		}
		var lu *time.Time
		if lockedUntil.Valid && lockedUntil.Time.After(now) {
			t := lockedUntil.Time
			lu = &t
		}
		out = &VerificationView{
			VerificationID:   id,
			SubjectType:      string(p.SubjectType),
			SubjectID:        p.SubjectID,
			Purpose:          string(p.Purpose),
			Code:             code,
			IssuedAt:         issuedAt,
			ExpiresAt:        expiresAt,
			ExpiresInSeconds: int(expiresAt.Sub(now).Seconds()),
			Attempts:         attempts,
			MaxAttempts:      maxAttempts,
			LockedUntil:      lu,
		}
		return nil
	})
	return out, err
}

// RenewExpiry extends expires_at on an active, non-locked code without resetting attempts.
func (e *Engine) RenewExpiry(ctx context.Context, p RenewParams) (*VerificationView, error) {
	ttl := p.TTL
	if ttl <= 0 {
		ttl = e.policy.TTLForPurpose(p.Purpose)
	}
	var out *VerificationView
	err := e.db.Transaction(ctx, func(tx *sqlx.Tx) error {
		var id string
		var keyVersion, attempts, maxAttempts int
		var ciphertext []byte
		var issuedAt, expiresAt time.Time
		var lockedUntil sql.NullTime

		err := tx.QueryRowxContext(ctx, `
			SELECT id::text, key_version, code_ciphertext, issued_at, expires_at, attempts, max_attempts, locked_until
			FROM handover_verifications
			WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3
			  AND consumed_at IS NULL AND invalidated_at IS NULL
			ORDER BY issued_at DESC LIMIT 1 FOR UPDATE`,
			string(p.SubjectType), p.SubjectID, string(p.Purpose),
		).Scan(&id, &keyVersion, &ciphertext, &issuedAt, &expiresAt, &attempts, &maxAttempts, &lockedUntil)
		if errors.Is(err, sql.ErrNoRows) {
			return newError(http.StatusNotFound, "VERIFICATION_NOT_FOUND", "No open verification code to renew.")
		}
		if err != nil {
			return err
		}
		now := time.Now().UTC()
		if lockedUntil.Valid && lockedUntil.Time.After(now) {
			return lockoutError(lockedUntil.Time.Sub(now))
		}
		newExpiry := now.Add(ttl)
		if _, err := tx.ExecContext(ctx, `UPDATE handover_verifications SET expires_at = $2 WHERE id = $1::uuid`, id, newExpiry); err != nil {
			return err
		}
		code, err := e.keys.Decrypt(keyVersion, id, p.SubjectType, p.SubjectID, p.Purpose, ciphertext)
		if err != nil {
			return err
		}
		if err := e.appendEventTx(ctx, tx, id, p.SubjectType, p.SubjectID, p.Purpose, p.ActorUserID, p.ActorRole, "renewed", map[string]any{
			"ttl_seconds": int(ttl.Seconds()),
		}); err != nil {
			return err
		}
		out = &VerificationView{
			VerificationID:   id,
			SubjectType:      string(p.SubjectType),
			SubjectID:        p.SubjectID,
			Purpose:          string(p.Purpose),
			Code:             code,
			IssuedAt:         issuedAt,
			ExpiresAt:        newExpiry,
			ExpiresInSeconds: int(ttl.Seconds()),
			Attempts:         attempts,
			MaxAttempts:      maxAttempts,
		}
		return nil
	})
	return out, err
}

// Regenerate invalidates any open code and issues a new 6-digit code while
// preserving accumulated failed attempts and lockout state.
func (e *Engine) Regenerate(ctx context.Context, p RegenerateParams) (*VerificationView, error) {
	ttl := p.TTL
	if ttl <= 0 {
		ttl = e.policy.TTLForPurpose(p.Purpose)
	}
	var out *VerificationView
	err := e.db.Transaction(ctx, func(tx *sqlx.Tx) error {
		var openID string
		var issuedAt time.Time
		var lockedUntil sql.NullTime
		err := tx.QueryRowxContext(ctx, `
			SELECT id::text, issued_at, locked_until
			FROM handover_verifications
			WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3
			  AND consumed_at IS NULL AND invalidated_at IS NULL
			ORDER BY issued_at DESC LIMIT 1 FOR UPDATE`,
			string(p.SubjectType), p.SubjectID, string(p.Purpose),
		).Scan(&openID, &issuedAt, &lockedUntil)

		now := time.Now().UTC()
		if err == nil {
			if lockedUntil.Valid && lockedUntil.Time.After(now) {
				return lockoutError(lockedUntil.Time.Sub(now))
			}
			if e.policy.Cooldown > 0 && now.Sub(issuedAt) < e.policy.Cooldown {
				return newError(http.StatusTooManyRequests, "CODE_COOLDOWN", "Wait before requesting a new verification code.")
			}
			if _, invErr := tx.ExecContext(ctx, `
				UPDATE handover_verifications SET invalidated_at = now(), invalidation_reason = 'regenerated'
				WHERE id = $1::uuid`, openID); invErr != nil {
				return invErr
			}
		} else if !errors.Is(err, sql.ErrNoRows) {
			return err
		}

		prevAttempts, prevLockouts, prevLockedUntil, err := e.latestLockoutStateTx(ctx, tx, p.SubjectType, p.SubjectID, p.Purpose)
		if err != nil {
			return err
		}
		if prevLockedUntil.Valid && prevLockedUntil.Time.After(now) {
			return lockoutError(prevLockedUntil.Time.Sub(now))
		}

		out, err = e.insertNewVerificationTx(ctx, tx, IssueParams{
			SubjectType:     p.SubjectType,
			SubjectID:       p.SubjectID,
			Purpose:         p.Purpose,
			AssignmentID:    p.AssignmentID,
			AssigneeUserID:  p.AssigneeUserID,
			RecipientUserID: p.RecipientUserID,
			IssuedBy:        p.ActorUserID,
			ActorRole:       p.ActorRole,
			TTL:             ttl,
		}, ttl, prevAttempts, prevLockouts, prevLockedUntil, "regenerated")
		return err
	})
	return out, err
}

// Verify checks binding, lockout, expiry, optional GPS proximity, and constant-time HMAC.
// Failed attempt increments are committed in an independent transaction so they persist
// even when the caller's outer transaction is rolled back.
func (e *Engine) Verify(ctx context.Context, tx *sqlx.Tx, p VerifyParams) error {
	trimmed := strings.TrimSpace(p.Code)
	if len(trimmed) != 6 {
		return newError(http.StatusBadRequest, "VALIDATION_ERROR", "Enter the 6-digit verification code.")
	}
	for _, r := range trimmed {
		if r < '0' || r > '9' {
			return newError(http.StatusBadRequest, "VALIDATION_ERROR", "Enter the 6-digit verification code.")
		}
	}

	var id string
	var assignmentID, assigneeID sql.NullString
	var keyVersion, attempts, maxAttempts, lockoutCount int
	var digest []byte
	var expiresAt time.Time
	var lockedUntil sql.NullTime

	err := e.db.QueryRowxContext(ctx, `
		SELECT id::text, assignment_id::text, assignee_user_id::text, key_version, code_hmac,
		       expires_at, attempts, max_attempts, lockout_count, locked_until
		FROM handover_verifications
		WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3
		  AND consumed_at IS NULL AND invalidated_at IS NULL
		ORDER BY issued_at DESC LIMIT 1`,
		string(p.SubjectType), p.SubjectID, string(p.Purpose),
	).Scan(&id, &assignmentID, &assigneeID, &keyVersion, &digest, &expiresAt, &attempts, &maxAttempts, &lockoutCount, &lockedUntil)
	if errors.Is(err, sql.ErrNoRows) {
		return newError(http.StatusConflict, "VERIFICATION_CODE_REQUIRED", "No active verification code is available.")
	}
	if err != nil {
		return err
	}

	now := time.Now().UTC()
	if lockedUntil.Valid && lockedUntil.Time.After(now) {
		return lockoutError(lockedUntil.Time.Sub(now))
	}
	if strings.TrimSpace(assignmentID.String) != strings.TrimSpace(p.AssignmentID) {
		return newError(http.StatusConflict, "ASSIGNMENT_MISMATCH", "Verification code is bound to a different assignment.")
	}
	if assigneeID.Valid && strings.TrimSpace(p.AssigneeUserID) != "" && assigneeID.String != p.AssigneeUserID {
		return newError(http.StatusForbidden, "ASSIGNMENT_MISMATCH", "Verification code is bound to a different assignee.")
	}
	if !expiresAt.After(now) {
		return newError(http.StatusUnauthorized, "INVALID_OR_EXPIRED_CODE", "Verification code has expired.")
	}

	ok, err := e.keys.VerifyHMAC(digest, keyVersion, id, p.SubjectType, p.SubjectID, p.Purpose, p.AssignmentID, trimmed)
	if err != nil {
		return err
	}
	if !ok {
		return e.recordFailedAttempt(ctx, id, p, attempts, maxAttempts, lockoutCount)
	}

	var gpsEvidenceJSON []byte
	if e.policy.GPSRequired && e.proximityChecker != nil {
		prox, proxErr := e.proximityChecker.CheckProximity(ctx, p.SubjectType, p.SubjectID, p.Purpose, p.AssigneeUserID, p.GPS)
		if proxErr != nil {
			return proxErr
		}
		if !prox.WithinRadius && strings.TrimSpace(p.GPS.ExceptionNote) == "" {
			return newError(http.StatusConflict, "GPS_PROXIMITY_FAILED", "Move closer to the handover location or provide an exception reason.")
		}
		gpsEvidenceJSON, _ = json.Marshal(prox)
	} else if p.GPS.Latitude != nil && p.GPS.Longitude != nil {
		gpsEvidenceJSON, _ = json.Marshal(map[string]any{
			"checked":         false,
			"latitude":        *p.GPS.Latitude,
			"longitude":       *p.GPS.Longitude,
			"accuracy_meters": p.GPS.AccuracyMeters,
		})
	}

	consumeFn := func(cTx *sqlx.Tx) error {
		res, execErr := cTx.ExecContext(ctx, `
			UPDATE handover_verifications
			SET consumed_at = now(), consumed_by = NULLIF($2,'')::uuid, gps_evidence = COALESCE($3::jsonb, gps_evidence)
			WHERE id = $1::uuid AND consumed_at IS NULL AND invalidated_at IS NULL AND expires_at > now()`,
			id, strings.TrimSpace(p.ActorUserID), nullJSON(gpsEvidenceJSON))
		if execErr != nil {
			return execErr
		}
		n, _ := res.RowsAffected()
		if n != 1 {
			return newError(http.StatusConflict, "CODE_ALREADY_USED", "Verification code is no longer active.")
		}
		return e.appendEventTx(ctx, cTx, id, p.SubjectType, p.SubjectID, p.Purpose, p.ActorUserID, p.ActorRole, "verified", nil)
	}
	if tx != nil {
		return consumeFn(tx)
	}
	return e.db.Transaction(ctx, consumeFn)
}

// recordFailedAttempt commits in its own transaction so failed attempts and lockouts
// persist even when the outer business transaction is aborted.
func (e *Engine) recordFailedAttempt(ctx context.Context, verificationID string, p VerifyParams, attempts, maxAttempts, lockoutCount int) error {
	var lockoutApplied bool
	var retryAfter time.Duration

	err := e.db.Transaction(ctx, func(tx *sqlx.Tx) error {
		newAttempts := attempts + 1
		if newAttempts >= maxAttempts {
			lockoutApplied = true
			// Escalating lockout: base * 2^lockoutCount (capped at 4x base).
			mult := 1 << lockoutCount
			if mult > 4 {
				mult = 4
			}
			base := e.policy.LockoutBase
			if base <= 0 {
				base = 5 * time.Minute
			}
			retryAfter = base * time.Duration(mult)
			if _, execErr := tx.ExecContext(ctx, `
				UPDATE handover_verifications
				SET attempts = $2, lockout_count = lockout_count + 1,
				    locked_until = now() + ($3 * interval '1 second'),
				    invalidated_at = now(), invalidation_reason = 'max_attempts_lockout'
				WHERE id = $1::uuid`,
				verificationID, newAttempts, int(retryAfter.Seconds())); execErr != nil {
				return execErr
			}
			return e.appendEventTx(ctx, tx, verificationID, p.SubjectType, p.SubjectID, p.Purpose, p.ActorUserID, p.ActorRole, "locked_out", map[string]any{
				"attempts":            newAttempts,
				"lockout_seconds":     int(retryAfter.Seconds()),
			})
		}
		if _, execErr := tx.ExecContext(ctx, `UPDATE handover_verifications SET attempts = $2 WHERE id = $1::uuid`, verificationID, newAttempts); execErr != nil {
			return execErr
		}
		return e.appendEventTx(ctx, tx, verificationID, p.SubjectType, p.SubjectID, p.Purpose, p.ActorUserID, p.ActorRole, "verify_failed", map[string]any{
			"attempts": newAttempts,
		})
	})
	if err != nil {
		return err
	}
	if lockoutApplied {
		return lockoutError(retryAfter)
	}
	return newError(http.StatusUnauthorized, "INVALID_OR_EXPIRED_CODE", "Verification code is invalid.")
}

// InvalidateOpen invalidates any open codes for a subject (and optional purpose).
func (e *Engine) InvalidateOpen(ctx context.Context, tx *sqlx.Tx, st SubjectType, subjectID string, purpose Purpose, actorID, actorRole, reason string) error {
	run := func(cTx *sqlx.Tx) error {
		q := `UPDATE handover_verifications SET invalidated_at = now(), invalidation_reason = $3
		      WHERE subject_type = $1 AND subject_id = $2::uuid AND consumed_at IS NULL AND invalidated_at IS NULL`
		args := []any{string(st), subjectID, reason}
		if purpose != "" {
			q += ` AND purpose = $4`
			args = append(args, string(purpose))
		}
		if _, err := cTx.ExecContext(ctx, q, args...); err != nil {
			return err
		}
		evPurpose := purpose
		if evPurpose == "" {
			evPurpose = PurposePickup
		}
		return e.appendEventTx(ctx, cTx, "", st, subjectID, evPurpose, actorID, actorRole, "invalidated", map[string]any{"reason": reason})
	}
	if tx != nil {
		return run(tx)
	}
	return e.db.Transaction(ctx, run)
}

func (e *Engine) appendEventTx(ctx context.Context, tx *sqlx.Tx, verificationID string, st SubjectType, subjectID string, purpose Purpose, actorID, actorRole, eventType string, meta map[string]any) error {
	var metaJSON []byte
	if len(meta) > 0 {
		metaJSON, _ = json.Marshal(meta)
	}
	if actorRole == "" {
		actorRole = "system"
	}
	_, err := tx.ExecContext(ctx, `
		INSERT INTO handover_verification_events (verification_id, subject_type, subject_id, purpose, actor_user_id, actor_role, event_type, metadata)
		VALUES (NULLIF($1,'')::uuid, $2, $3::uuid, $4, NULLIF($5,'')::uuid, $6, $7, $8::jsonb)`,
		strings.TrimSpace(verificationID), string(st), subjectID, string(purpose),
		strings.TrimSpace(actorID), actorRole, eventType, nullJSON(metaJSON),
	)
	return err
}

func nullJSON(b []byte) any {
	if len(b) == 0 {
		return nil
	}
	return string(b)
}

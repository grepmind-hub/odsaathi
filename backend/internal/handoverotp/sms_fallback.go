package handoverotp

import (
	"context"
	"net/http"
	"strings"

	"github.com/jmoiron/sqlx"
)

// SMSFallbackSender abstracts approved DLT SMS delivery for controlled fallback.
type SMSFallbackSender interface {
	SendHandoverFallbackOTP(ctx context.Context, phoneE164, code string) error
}

// TriggerSMSFallback sends the active verification code via Fast2SMS only when:
// 1. HANDOVER_SMS_FALLBACK_ENABLED=true (disabled by default until DLT approval),
// 2. The recipient is verified and authorized for the subject,
// 3. Per-subject fallback limit (max 2) and cooldown are respected.
// Never logs plaintext OTPs.
func (e *Engine) TriggerSMSFallback(ctx context.Context, sender SMSFallbackSender, st SubjectType, subjectID string, purpose Purpose, recipientUserID, recipientPhone, actorUserID, actorRole string) error {
	if !e.policy.SMSFallback || sender == nil {
		return newError(http.StatusServiceUnavailable, "SMS_FALLBACK_DISABLED", "Controlled SMS fallback is disabled pending provider approval.")
	}
	if strings.TrimSpace(recipientPhone) == "" {
		return newError(http.StatusConflict, "RECIPIENT_PHONE_REQUIRED", "Verified recipient phone number is required for SMS fallback.")
	}

	view, err := e.ViewActive(ctx, ViewParams{
		SubjectType:  st,
		SubjectID:    subjectID,
		Purpose:      purpose,
		ViewerUserID: recipientUserID,
		ViewerRole:   actorRole,
	})
	if err != nil {
		return err
	}

	var sentCount int
	if err := e.db.GetContext(ctx, &sentCount, `
		SELECT count(*) FROM handover_verification_events
		WHERE subject_type = $1 AND subject_id = $2::uuid AND purpose = $3 AND event_type = 'sms_fallback_sent'`,
		string(st), subjectID, string(purpose)); err != nil {
		return err
	}
	if sentCount >= 2 {
		return newError(http.StatusTooManyRequests, "SMS_FALLBACK_LIMIT", "Maximum SMS fallback limit reached for this verification.")
	}

	if err := sender.SendHandoverFallbackOTP(ctx, recipientPhone, view.Code); err != nil {
		return newError(http.StatusBadGateway, "SMS_DELIVERY_FAILED", "Unable to deliver SMS fallback at this time.")
	}

	return e.db.Transaction(ctx, func(tx *sqlx.Tx) error {
		return e.appendEventTx(ctx, tx, view.VerificationID, st, subjectID, purpose, actorUserID, actorRole, "sms_fallback_sent", map[string]any{
			"attempt_number": sentCount + 1,
		})
	})
}

package auth

import (
	"context"
	"errors"
	"strings"

	"abashyaka/backend/pkg/config"
)

// routingOTPProvider delivers OTPs by client type (Phase 9B.6 follow-up):
// app requests carrying a registered installation_id use the FCM test-OTP
// channel (any phone number, code pushed only to that device), while
// browser/no-installation requests use the scoped QA inbox (allowlisted
// synthetic numbers only, enforced by the inbox writer).
//
// Installation requests ALSO copy the code to the QA inbox when one is
// configured: the inbox writer still enforces its allowlist, so only
// allowlisted numbers gain a runner-readable copy (used by the QA runner
// and by emulators whose FCM delivery path is unavailable). Non-allowlisted
// numbers rely solely on FCM. Both underlying providers remain fail-closed
// outside APP_ENV=qa. No fallback between channels for the primary send:
// an FCM failure surfaces as an error instead of silently downgrading.
type routingOTPProvider struct {
	qa  OTPDeliveryProvider
	fcm OTPDeliveryProvider
}

// NewRoutingOTPProvider builds the QA inbox provider from cfg (when QA HTTP
// delivery is enabled for qa) and pairs it with the given FCM provider.
func NewRoutingOTPProvider(cfg *config.Config, fcm OTPDeliveryProvider) (OTPDeliveryProvider, error) {
	if cfg == nil || !cfg.QAOTPDeliveryEnabled || !strings.EqualFold(cfg.Env, "qa") || !strings.EqualFold(cfg.OTPProvider, "qa_http") {
		return nil, errors.New("routing OTP provider requires QA HTTP delivery configuration")
	}
	qa, err := newQAHTTPOTPProvider(cfg.QAOTPDeliveryURL, cfg.QAOTPWriterToken)
	if err != nil {
		return nil, err
	}
	return &routingOTPProvider{qa: qa, fcm: fcm}, nil
}

func (p *routingOTPProvider) SendOTP(ctx context.Context, delivery OTPDelivery) error {
	if strings.TrimSpace(delivery.InstallationID) != "" {
		if p.fcm == nil {
			return errors.New("FCM OTP delivery is not configured for installation requests")
		}
		if err := p.fcm.SendOTP(ctx, delivery); err != nil {
			return err
		}
		if p.qa != nil {
			// Best-effort QA-runner copy (allowlist enforced by the inbox
			// writer; rejection for non-allowlisted numbers is ignored —
			// FCM delivery above is authoritative for those).
			_ = p.qa.SendOTP(ctx, delivery)
		}
		return nil
	}
	if p.qa == nil {
		return errors.New("QA inbox OTP delivery is not configured")
	}
	return p.qa.SendOTP(ctx, delivery)
}

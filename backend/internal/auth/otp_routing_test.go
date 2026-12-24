package auth

import (
	"context"
	"errors"
	"strings"
	"testing"

	"abashyaka/backend/pkg/config"
)

type recordingProvider struct {
	name  string
	calls int
	err   error
}

func (p *recordingProvider) SendOTP(ctx context.Context, d OTPDelivery) error {
	p.calls++
	return p.err
}

func TestRoutingProviderAppliesByInstallation(t *testing.T) {
	qa := &recordingProvider{name: "qa"}
	fcm := &recordingProvider{name: "fcm"}
	r := &routingOTPProvider{qa: qa, fcm: fcm}

	if err := r.SendOTP(context.Background(), OTPDelivery{InstallationID: "inst-1"}); err != nil {
		t.Fatal(err)
	}
	if fcm.calls != 1 || qa.calls != 1 {
		t.Fatalf("installation request must go to FCM + inbox copy (fcm=%d qa=%d)", fcm.calls, qa.calls)
	}
	if err := r.SendOTP(context.Background(), OTPDelivery{}); err != nil {
		t.Fatal(err)
	}
	if qa.calls != 2 || fcm.calls != 1 {
		t.Fatalf("no-installation request must route to QA inbox only (qa=%d fcm=%d)", qa.calls, fcm.calls)
	}
}

func TestRoutingProviderFailsClosedWithoutChannel(t *testing.T) {
	qaOnly := &routingOTPProvider{qa: &recordingProvider{}}
	if err := qaOnly.SendOTP(context.Background(), OTPDelivery{InstallationID: "inst-1"}); err == nil {
		t.Fatal("installation request without FCM provider must fail closed")
	}
	fcmOnly := &routingOTPProvider{fcm: &recordingProvider{}}
	if err := fcmOnly.SendOTP(context.Background(), OTPDelivery{}); err == nil {
		t.Fatal("no-installation request without QA provider must fail closed")
	}
}

func TestRoutingProviderPropagatesChannelErrors(t *testing.T) {
	qa := &recordingProvider{err: errors.New("allowlist refusal")}
	r := &routingOTPProvider{qa: qa, fcm: &recordingProvider{}}
	if err := r.SendOTP(context.Background(), OTPDelivery{PhoneE164: "+919990000199"}); err == nil || !strings.Contains(err.Error(), "allowlist") {
		t.Fatalf("QA channel error must propagate (no silent fallback), got %v", err)
	}
}

func TestNewRoutingOTPProviderRequiresQAConfig(t *testing.T) {
	cfg := &config.Config{Env: "production", OTPProvider: "qa_http", QAOTPDeliveryEnabled: true}
	if _, err := NewRoutingOTPProvider(cfg, &recordingProvider{}); err == nil {
		t.Fatal("production env must be refused")
	}
	cfg2 := &config.Config{Env: "qa", OTPProvider: "qa_http", QAOTPDeliveryEnabled: true, QAOTPDeliveryURL: "http://qa-otp-inbox:8090", QAOTPWriterToken: strings.Repeat("x", 32)}
	p, err := NewRoutingOTPProvider(cfg2, &recordingProvider{})
	if err != nil || p == nil {
		t.Fatalf("valid QA config must build routing provider: %v", err)
	}
}

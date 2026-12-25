package payments

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"odsaathi/backend/pkg/config"
)

func TestProductionProviderForConfigFailClosed(t *testing.T) {
	if got := ProductionProviderForConfig(nil); got.Name() != "unconfigured" {
		t.Fatalf("nil config returned %q, want unconfigured", got.Name())
	}
	cfg := &config.Config{Env: "production", PaymentProvider: "razorpay"}
	if got := ProductionProviderForConfig(cfg); got.Name() != "unconfigured" {
		t.Fatalf("missing razorpay credentials returned %q, want unconfigured", got.Name())
	}
	cfg.RazorpayKeyID = "rzp_live_123"
	cfg.RazorpayKeySecret = "secret_123"
	cfg.RazorpayWebhookSecret = "webhook_secret_at_least_16_chars"
	if got := ProductionProviderForConfig(cfg); got.Name() != "razorpay" {
		t.Fatalf("configured razorpay returned %q, want razorpay", got.Name())
	}

	cfCfg := &config.Config{
		Env:                   "production",
		PaymentProvider:       "cashfree",
		CashfreeClientID:      "cf_id",
		CashfreeClientSecret:  "cf_secret",
		CashfreeWebhookSecret: "webhook_secret_at_least_16_chars",
	}
	if got := ProductionProviderForConfig(cfCfg); got.Name() != "cashfree" {
		t.Fatalf("configured cashfree returned %q, want cashfree", got.Name())
	}
}

func TestRazorpayVerifyWebhook(t *testing.T) {
	secret := "razorpay_webhook_secret_123456"
	p, err := NewRazorpayProvider("rzp_id", "rzp_secret", secret)
	if err != nil {
		t.Fatal(err)
	}
	body := []byte(`{"event":"payment.captured","created_at":1700000000,"payload":{"payment":{"entity":{"id":"pay_123","order_id":"order_123","amount":18000,"currency":"INR","status":"captured"}}}}`)
	mac := hmac.New(sha256.New, []byte(secret))
	_, _ = mac.Write(body)
	sig := hex.EncodeToString(mac.Sum(nil))

	h := http.Header{}
	h.Set("X-Razorpay-Signature", sig)
	h.Set("X-Razorpay-Event-Id", "evt_1")

	evt, err := p.VerifyWebhook(context.Background(), h, body)
	if err != nil {
		t.Fatalf("expected valid webhook, got %v", err)
	}
	if evt.Provider != "razorpay" || evt.Status != "succeeded" || evt.AmountMinor != 18000 || evt.ProviderReference != "order_123" {
		t.Fatalf("unexpected verified event: %+v", evt)
	}

	h.Set("X-Razorpay-Signature", "deadbeef")
	if _, err := p.VerifyWebhook(context.Background(), h, body); err == nil {
		t.Fatal("expected invalid signature error")
	}
}

func TestCashfreeVerifyWebhook(t *testing.T) {
	secret := "cashfree_webhook_secret_123456"
	p, err := NewCashfreeProvider("cf_id", "cf_secret", secret, "")
	if err != nil {
		t.Fatal(err)
	}
	ts := fmt.Sprintf("%d", time.Now().Unix())
	body := []byte(`{"type":"PAYMENT_SUCCESS_WEBHOOK","event_time":"2026-12-14T12:00:00Z","data":{"order":{"order_id":"intent_1","order_amount":251.30,"order_currency":"INR"},"payment":{"cf_payment_id":999,"payment_status":"SUCCESS","payment_amount":251.30}}}`)
	mac := hmac.New(sha256.New, []byte(secret))
	_, _ = mac.Write(append([]byte(ts), body...))
	sig := base64.StdEncoding.EncodeToString(mac.Sum(nil))

	h := http.Header{}
	h.Set("x-webhook-timestamp", ts)
	h.Set("x-webhook-signature", sig)

	evt, err := p.VerifyWebhook(context.Background(), h, body)
	if err != nil {
		t.Fatalf("expected valid cashfree webhook, got %v", err)
	}
	if evt.Provider != "cashfree" || evt.Status != "succeeded" || evt.AmountMinor != 25130 || evt.ProviderReference != "intent_1" {
		t.Fatalf("unexpected cashfree event: %+v", evt)
	}

	h.Set("x-webhook-signature", "invalid==")
	if _, err := p.VerifyWebhook(context.Background(), h, body); err == nil {
		t.Fatal("expected invalid signature error")
	}
}

func TestReceiveWebhookRoutingForRazorpay(t *testing.T) {
	p, err := NewRazorpayProvider("rzp_test_123", "rzp_secret_123", "razorpay_webhook_secret_123456")
	if err != nil {
		t.Fatal(err)
	}
	svc := NewServiceWithProvider(nil, p)

	reqWrongProvider := httptest.NewRequest(http.MethodPost, "/api/v1/payments/webhooks/odsaathi_sandbox", bytes.NewReader([]byte(`{}`)))
	reqWrongProvider.SetPathValue("provider", "odsaathi_sandbox")
	recWrongProvider := httptest.NewRecorder()
	svc.ReceiveSandboxWebhook(recWrongProvider, reqWrongProvider)
	if recWrongProvider.Code != http.StatusNotFound {
		t.Fatalf("mismatched provider status = %d, want 404", recWrongProvider.Code)
	}

	reqBadSig := httptest.NewRequest(http.MethodPost, "/api/v1/payments/webhooks/razorpay", bytes.NewReader([]byte(`{"event":"payment.captured"}`)))
	reqBadSig.SetPathValue("provider", "razorpay")
	reqBadSig.Header.Set("X-Razorpay-Signature", "deadbeef")
	recBadSig := httptest.NewRecorder()
	svc.ReceiveSandboxWebhook(recBadSig, reqBadSig)
	if recBadSig.Code != http.StatusUnauthorized {
		t.Fatalf("invalid signature status = %d, want 401", recBadSig.Code)
	}
}

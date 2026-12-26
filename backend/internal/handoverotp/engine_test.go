package handoverotp

import (
	"bytes"
	"strings"
	"testing"

	"odsaathi/backend/pkg/config"
)

func testConfig() *config.Config {
	return &config.Config{
		Env:                    "test",
		JWTSecret:              "jwt-secret-must-be-at-least-32-chars-long",
		HandoverOTPEnabled:     true,
		HandoverOTPKeyVersion:  1,
		HandoverOTPHMACKey:     "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
		HandoverOTPAESKey:      "fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210",
		HandoverOTPPickupTTL:   30 * 60 * 1e9,
		HandoverOTPDeliveryTTL: 60 * 60 * 1e9,
		HandoverOTPServiceTTL:  240 * 60 * 1e9,
		HandoverOTPMaxAttempts: 5,
		HandoverOTPLockoutBase: 5 * 60 * 1e9,
		HandoverOTPCooldown:    30 * 1e9,
	}
}

func TestConfigFailClosedAndIndependence(t *testing.T) {
	cfg := testConfig()
	if err := cfg.ValidateHandoverOTP(); err != nil {
		t.Fatalf("expected valid config, got %v", err)
	}

	// Missing HMAC key must fail closed.
	missing := testConfig()
	missing.HandoverOTPHMACKey = ""
	if err := missing.ValidateHandoverOTP(); err == nil {
		t.Fatal("expected missing HMAC key to fail closed")
	}

	// Reusing JWT_SECRET must fail closed.
	jwtReuse := testConfig()
	jwtReuse.HandoverOTPHMACKey = jwtReuse.JWTSecret
	if err := jwtReuse.ValidateHandoverOTP(); err == nil {
		t.Fatal("expected JWT secret reuse to fail closed")
	}

	// Identical HMAC and AES keys must fail closed.
	sameKeys := testConfig()
	sameKeys.HandoverOTPAESKey = sameKeys.HandoverOTPHMACKey
	if err := sameKeys.ValidateHandoverOTP(); err == nil {
		t.Fatal("expected identical HMAC and AES keys to fail closed")
	}
}

func TestSixDigitGenerationAndBinding(t *testing.T) {
	kr, err := NewKeyRingFromConfig(testConfig())
	if err != nil {
		t.Fatalf("NewKeyRingFromConfig: %v", err)
	}

	for i := 0; i < 20; i++ {
		code, err := GenerateSixDigitCode()
		if err != nil {
			t.Fatalf("GenerateSixDigitCode: %v", err)
		}
		if len(code) != 6 {
			t.Fatalf("expected 6-digit code, got %q", code)
		}
	}

	digest, err := kr.ComputeHMAC(1, "ver-1", SubjectDeliveryJob, "job-1", PurposePickup, "assign-1", "482916")
	if err != nil {
		t.Fatalf("ComputeHMAC: %v", err)
	}
	if len(digest) != 32 {
		t.Fatalf("expected 32-byte HMAC digest, got %d", len(digest))
	}

	ok, err := kr.VerifyHMAC(digest, 1, "ver-1", SubjectDeliveryJob, "job-1", PurposePickup, "assign-1", "482916")
	if err != nil || !ok {
		t.Fatalf("expected valid HMAC verification, ok=%v err=%v", ok, err)
	}

	// Binding checks: changing assignment, subject, purpose, verificationID, or code must fail.
	cases := []struct {
		ver  int
		vid  string
		st   SubjectType
		sid  string
		purp Purpose
		aid  string
		code string
	}{
		{1, "ver-1", SubjectDeliveryJob, "job-1", PurposePickup, "assign-2", "482916"},
		{1, "ver-2", SubjectDeliveryJob, "job-1", PurposePickup, "assign-1", "482916"},
		{1, "ver-1", SubjectDeliveryJob, "job-2", PurposePickup, "assign-1", "482916"},
		{1, "ver-1", SubjectDeliveryJob, "job-1", PurposeDelivery, "assign-1", "482916"},
		{1, "ver-1", SubjectTransportBooking, "job-1", PurposePickup, "assign-1", "482916"},
		{1, "ver-1", SubjectDeliveryJob, "job-1", PurposePickup, "assign-1", "482917"},
	}
	for _, tc := range cases {
		match, err := kr.VerifyHMAC(digest, tc.ver, tc.vid, tc.st, tc.sid, tc.purp, tc.aid, tc.code)
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if match {
			t.Fatalf("expected binding mismatch to fail for %+v", tc)
		}
	}
}

func TestAESGCMRoundTripAndAADBinding(t *testing.T) {
	kr, err := NewKeyRingFromConfig(testConfig())
	if err != nil {
		t.Fatalf("NewKeyRingFromConfig: %v", err)
	}
	ct, err := kr.Encrypt(1, "ver-1", SubjectDeliveryJob, "job-1", PurposeDelivery, "735824")
	if err != nil {
		t.Fatalf("Encrypt: %v", err)
	}
	if bytes.Contains(ct, []byte("735824")) {
		t.Fatal("ciphertext must not contain plaintext OTP")
	}
	plain, err := kr.Decrypt(1, "ver-1", SubjectDeliveryJob, "job-1", PurposeDelivery, ct)
	if err != nil || plain != "735824" {
		t.Fatalf("Decrypt failed: plain=%q err=%v", plain, err)
	}
	// Transplanting ciphertext to another subject/purpose must fail AAD check.
	if _, err := kr.Decrypt(1, "ver-1", SubjectDeliveryJob, "job-2", PurposeDelivery, ct); err == nil {
		t.Fatal("expected AAD mismatch to reject ciphertext")
	}
	if _, err := kr.Decrypt(1, "ver-1", SubjectDeliveryJob, "job-1", PurposePickup, ct); err == nil {
		t.Fatal("expected purpose mismatch to reject ciphertext")
	}
	if strings.TrimSpace(plain) != "735824" {
		t.Fatalf("unexpected plaintext: %q", plain)
	}
}

func TestKeyRotationVerifiesAndDecryptsPreviousVersion(t *testing.T) {
	cfgV1 := testConfig()
	krV1, err := NewKeyRingFromConfig(cfgV1)
	if err != nil {
		t.Fatalf("krV1: %v", err)
	}
	digestV1, err := krV1.ComputeHMAC(1, "ver-rot", SubjectDeliveryJob, "job-rot", PurposePickup, "assign-rot", "654321")
	if err != nil {
		t.Fatalf("ComputeHMAC v1: %v", err)
	}
	ctV1, err := krV1.Encrypt(1, "ver-rot", SubjectDeliveryJob, "job-rot", PurposePickup, "654321")
	if err != nil {
		t.Fatalf("Encrypt v1: %v", err)
	}

	// Rotate active key to v2 while keeping v1 in HANDOVER_OTP_PREVIOUS_KEYS.
	cfgV2 := testConfig()
	cfgV2.HandoverOTPKeyVersion = 2
	cfgV2.HandoverOTPHMACKey = "1111111111111111111111111111111111111111111111111111111111111111"
	cfgV2.HandoverOTPAESKey = "2222222222222222222222222222222222222222222222222222222222222222"
	cfgV2.HandoverOTPPreviousKeys = "v1:" + cfgV1.HandoverOTPHMACKey + ":" + cfgV1.HandoverOTPAESKey

	krV2, err := NewKeyRingFromConfig(cfgV2)
	if err != nil {
		t.Fatalf("krV2: %v", err)
	}
	if krV2.ActiveVersion != 2 {
		t.Fatalf("expected active version 2, got %d", krV2.ActiveVersion)
	}

	// Active v1 code must still decrypt and verify under rotated v2 KeyRing.
	plain, err := krV2.Decrypt(1, "ver-rot", SubjectDeliveryJob, "job-rot", PurposePickup, ctV1)
	if err != nil || plain != "654321" {
		t.Fatalf("expected v1 decrypt under v2 keyring, got plain=%q err=%v", plain, err)
	}
	ok, err := krV2.VerifyHMAC(digestV1, 1, "ver-rot", SubjectDeliveryJob, "job-rot", PurposePickup, "assign-rot", "654321")
	if err != nil || !ok {
		t.Fatalf("expected v1 HMAC verify under v2 keyring, ok=%v err=%v", ok, err)
	}
}

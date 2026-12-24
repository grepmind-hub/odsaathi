package config

import (
	"strings"
	"testing"
	"time"
)

func TestValidateAuthRequiresExplicitProductionSecret(t *testing.T) {
	base := Config{Env: "production", JWTSecret: "replace-with-strong-secret-min-32-chars", JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour, OTPTTL: time.Minute, OTPMaxAttempts: 5, GoogleOAuthClientID: "test-client-id"}
	if err := base.ValidateAuth(); err == nil {
		t.Fatal("production must reject the development JWT secret")
	}
	base.JWTSecret = strings.Repeat("x", 32)
	if err := base.ValidateAuth(); err != nil {
		t.Fatalf("production rejected an explicitly configured strong-length secret: %v", err)
	}
	base.Env = "local"
	base.JWTSecret = "replace-with-strong-secret-min-32-chars"
	base.GoogleOAuthClientID = ""
	if err := base.ValidateAuth(); err != nil {
		t.Fatalf("local development should allow its documented placeholder secret: %v", err)
	}
}

func TestEnvironmentDefaultsToNonLocal(t *testing.T) {
	t.Setenv("APP_ENV", "")
	if cfg := Load(); cfg.IsLocal() {
		t.Fatal("an omitted APP_ENV must not enable local OTP disclosure")
	}
}

func TestSyntheticEarningsAreLimitedToExplicitQATestEnvironments(t *testing.T) {
	t.Setenv("RIDER_EARNINGS_POSTING_ENABLED", "true")
	t.Setenv("RIDER_EARNINGS_ALLOW_SYNTHETIC", "true")
	t.Setenv("RIDER_EARNINGS_POLICY_APPROVED", "false")
	t.Setenv("APP_ENV", "production")
	if cfg := Load(); cfg.RiderEarningsPostingEnabled || cfg.RiderEarningsAllowSynthetic {
		t.Fatal("production must reject synthetic earnings activation")
	}
	t.Setenv("APP_ENV", "local")
	if cfg := Load(); cfg.RiderEarningsPostingEnabled || cfg.RiderEarningsAllowSynthetic {
		t.Fatal("shared local mode must not enable synthetic earnings")
	}
	t.Setenv("APP_ENV", "qa")
	if cfg := Load(); !cfg.RiderEarningsPostingEnabled || !cfg.RiderEarningsAllowSynthetic {
		t.Fatal("explicit QA mode should permit synthetic earning validation")
	}
}

func TestSyntheticCODRequiresExplicitQATestEnvironment(t *testing.T) {
	t.Setenv("APP_ENV", "production")
	t.Setenv("SANDBOX_COD_ENABLED", "true")
	if Load().SandboxCODEnabled {
		t.Fatal("production must never enable synthetic COD")
	}
	t.Setenv("APP_ENV", "local")
	if Load().SandboxCODEnabled {
		t.Fatal("local shared development must not enable synthetic COD")
	}
	t.Setenv("APP_ENV", "qa")
	if !Load().SandboxCODEnabled {
		t.Fatal("explicit QA synthetic COD gate should be available")
	}
	t.Setenv("SANDBOX_COD_ENABLED", "false")
	if Load().SandboxCODEnabled {
		t.Fatal("synthetic COD must remain disabled unless explicitly requested")
	}
}

func TestQAOTPDeliveryRequiresExplicitQAConfiguration(t *testing.T) {
	t.Setenv("JWT_SECRET", strings.Repeat("x", 32))
	t.Setenv("OTP_PROVIDER", "qa_http")
	t.Setenv("QA_OTP_DELIVERY_ENABLED", "true")
	t.Setenv("QA_OTP_ALLOWLIST", "+919000000001,+919000000002")
	t.Setenv("QA_OTP_DELIVERY_URL", "http://qa-otp-inbox:8090")
	t.Setenv("QA_OTP_WRITER_TOKEN", strings.Repeat("w", 40))
	t.Setenv("QA_OTP_RUN_ID", "auth-otp-test-run")
	t.Setenv("APP_ENV", "production")
	if cfg := Load(); cfg.QAOTPDeliveryEnabled || len(cfg.QAOTPAllowlist) != 0 || cfg.ValidateAuth() == nil {
		t.Fatal("production must not enable QA OTP delivery")
	}
	t.Setenv("APP_ENV", "local")
	if cfg := Load(); cfg.QAOTPDeliveryEnabled || len(cfg.QAOTPAllowlist) != 0 {
		t.Fatal("shared development must not enable QA OTP delivery")
	}
	t.Setenv("APP_ENV", "qa")
	if cfg := Load(); !cfg.QAOTPDeliveryEnabled || len(cfg.QAOTPAllowlist) != 2 {
		t.Fatal("explicit QA config should enable delivery only for configured test identities")
	}
	t.Setenv("QA_OTP_DELIVERY_ENABLED", "false")
	if cfg := Load(); cfg.QAOTPDeliveryEnabled || len(cfg.QAOTPAllowlist) != 0 {
		t.Fatal("QA delivery must be disabled by default")
	}
}

func TestQAOTPDeliveryConfigurationMustBeCompleteAndValid(t *testing.T) {
	cfg := Config{Env: "qa", OTPProvider: "qa_http", QAOTPDeliveryEnabled: true, QAOTPDeliveryURL: "http://qa-otp-inbox:8090", QAOTPWriterToken: strings.Repeat("w", 40), QAOTPAllowlist: []string{"not-a-phone"}, JWTSecret: strings.Repeat("x", 32), JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour, OTPTTL: time.Minute, OTPMaxAttempts: 5}
	if err := cfg.ValidateAuth(); err == nil {
		t.Fatal("invalid QA OTP allowlist entry must be rejected")
	}
	cfg.QAOTPAllowlist = nil
	if err := cfg.ValidateAuth(); err == nil {
		t.Fatal("empty QA OTP allowlist must be rejected")
	}
	cfg.Env = "production"
	cfg.QAOTPAllowlist = []string{"+919000000001"}
	if err := cfg.ValidateAuth(); err == nil {
		t.Fatal("QA OTP delivery must not validate outside APP_ENV=qa")
	}
	cfg.Env = "qa"
	cfg.QAOTPAllowlist = []string{"+919000000001"}
	cfg.QAOTPRunID = ""
	if err := cfg.ValidateAuth(); err == nil {
		t.Fatal("QA OTP delivery must require a run identifier")
	}
	cfg.QAOTPRunID = "short"
	if err := cfg.ValidateAuth(); err == nil {
		t.Fatal("QA OTP delivery must reject predictable short run identifiers")
	}
	cfg.QAOTPRunID = "auth-otp-test-run"
	cfg.QAOTPWriterToken = "short"
	if err := cfg.ValidateAuth(); err == nil {
		t.Fatal("QA OTP delivery must require a high-entropy writer credential")
	}
}

func TestFast2SMSConfigurationUsesServerSecretsAndFailsClosed(t *testing.T) {
	t.Setenv("APP_ENV", "production")
	t.Setenv("JWT_SECRET", strings.Repeat("j", 40))
	t.Setenv("OTP_PROVIDER", "stub")
	t.Setenv("SMS_PROVIDER", "fast2sms")
	t.Setenv("FAST2SMS_API_KEY", "")
	t.Setenv("FAST2SMS_OTP_TEMPLATE_ID", "")
	t.Setenv("GOOGLE_OAUTH_CLIENT_ID", "test-client-id")
	if cfg := Load(); cfg.OTPProvider != "fast2sms" || cfg.ValidateAuth() == nil {
		t.Fatal("Fast2SMS must be selected explicitly and fail closed without credentials/template")
	}

	t.Setenv("FAST2SMS_API_KEY", "server-only-test-key")
	t.Setenv("FAST2SMS_OTP_TEMPLATE_ID", "approved-otp-template")
	t.Setenv("FAST2SMS_REQUEST_TIMEOUT", "5s")
	if cfg := Load(); cfg.ValidateAuth() != nil {
		t.Fatalf("complete production configuration rejected: %v", cfg.ValidateAuth())
	}

	t.Setenv("APP_ENV", "qa")
	if cfg := Load(); cfg.ValidateAuth() == nil {
		t.Fatal("Fast2SMS must not activate in isolated QA")
	}

	t.Setenv("APP_ENV", "production")
	t.Setenv("FAST2SMS_REQUEST_TIMEOUT", "21s")
	if cfg := Load(); cfg.ValidateAuth() == nil {
		t.Fatal("provider timeout above the bounded maximum must be rejected")
	}
}

func TestUnimplementedTestOTPProvidersFailClosed(t *testing.T) {
	for _, environment := range []string{"production", "staging", "qa", "local"} {
		for _, provider := range []string{"fcm_test", "mock", " FCM_TEST "} {
			cfg := Config{Env: environment, OTPProvider: provider, JWTSecret: strings.Repeat("x", 32), JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour, OTPTTL: time.Minute, OTPMaxAttempts: 5}
			if err := cfg.ValidateAuth(); err == nil {
				t.Errorf("%s must reject unimplemented test OTP provider %q", environment, provider)
			}
		}
	}
}

func TestOTPDeliveryProviderAliasAndExistingPrecedence(t *testing.T) {
	t.Setenv("APP_ENV", "production")
	t.Setenv("JWT_SECRET", strings.Repeat("x", 32))
	t.Setenv("GOOGLE_OAUTH_CLIENT_ID", "test-client-id")
	t.Setenv("SMS_PROVIDER", "")
	t.Setenv("OTP_PROVIDER", "")
	t.Setenv("OTP_DELIVERY_PROVIDER", "fcm_test")
	if cfg := Load(); cfg.OTPProvider != "fcm_test" || cfg.ValidateAuth() == nil {
		t.Fatal("proposed provider setting must be recognized and fail closed until implemented")
	}
	t.Setenv("OTP_PROVIDER", "qa_http")
	if cfg := Load(); cfg.OTPProvider != "qa_http" || cfg.ValidateAuth() == nil {
		t.Fatal("existing OTP_PROVIDER must retain precedence")
	}
	t.Setenv("SMS_PROVIDER", "stub")
	if cfg := Load(); cfg.OTPProvider != "stub" || cfg.ValidateAuth() == nil {
		t.Fatal("existing SMS_PROVIDER must retain highest precedence")
	}
	t.Setenv("OTP_DELIVERY_PROVIDER", "")
	if cfg := Load(); cfg.OTPProvider != "stub" || cfg.ValidateAuth() != nil {
		t.Fatal("existing stub configuration must remain valid when no test provider is requested")
	}
}

func TestRealEarningsRequireBothPolicyApprovalAndPostingGate(t *testing.T) {
	t.Setenv("APP_ENV", "production")
	t.Setenv("RIDER_EARNINGS_ALLOW_SYNTHETIC", "false")
	t.Setenv("RIDER_EARNINGS_POLICY_APPROVED", "true")
	t.Setenv("RIDER_EARNINGS_POSTING_ENABLED", "false")
	if cfg := Load(); cfg.RiderEarningsPostingEnabled || cfg.RiderEarningsAllowSynthetic {
		t.Fatal("policy approval alone must not activate posting")
	}
	t.Setenv("RIDER_EARNINGS_POSTING_ENABLED", "true")
	if cfg := Load(); !cfg.RiderEarningsPostingEnabled || cfg.RiderEarningsAllowSynthetic {
		t.Fatal("real posting requires explicit policy approval and posting gate")
	}
}

func TestValidateProductionGuardsFailClosed(t *testing.T) {
	clean := Config{Env: "production", OTPProvider: "fast2sms"}
	if err := clean.ValidateProductionGuards(); err != nil {
		t.Fatalf("clean production config must pass guards: %v", err)
	}
	cases := []struct {
		name string
		edit func(*Config)
	}{
		{"qa otp requested", func(c *Config) { c.QAOTPDeliveryRequested = true }},
		{"fcm test otp", func(c *Config) { c.FCMTestOTPEnabled = true }},
		{"sandbox cod requested", func(c *Config) { c.SandboxCODRequested = true }},
		{"synthetic earnings requested", func(c *Config) { c.SyntheticEarningsRequested = true }},
		{"payment sandbox requested", func(c *Config) { c.PaymentSandboxRequested = true }},
		{"stub otp provider", func(c *Config) { c.OTPProvider = "stub" }},
		{"empty otp provider", func(c *Config) { c.OTPProvider = "" }},
	}
	for _, tc := range cases {
		c := clean
		tc.edit(&c)
		if err := c.ValidateProductionGuards(); err == nil {
			t.Fatalf("production guards must reject: %s", tc.name)
		}
	}
	// Non-production environments are unaffected by the production guard.
	qa := Config{Env: "qa", OTPProvider: "qa_http", QAOTPDeliveryEnabled: true, FCMTestOTPEnabled: true, SandboxCODEnabled: true}
	if err := qa.ValidateProductionGuards(); err != nil {
		t.Fatalf("qa environment must not be rejected by production guards: %v", err)
	}
}

func TestLoadParsesCORSOriginsAllowlist(t *testing.T) {
	t.Setenv("CORS_ORIGINS", "https://customer.abashyaka.com, https://admin.abashyaka.com ,*,")
	cfg := Load()
	if len(cfg.CORSOrigins) != 2 {
		t.Fatalf("CORSOrigins = %v, want the 2 explicit origins (wildcard dropped)", cfg.CORSOrigins)
	}
	t.Setenv("PAYMENT_SANDBOX_ENABLED", "true")
	if !Load().PaymentSandboxRequested {
		t.Fatal("PAYMENT_SANDBOX_ENABLED=true must be retained as requested for the production guard")
	}
}

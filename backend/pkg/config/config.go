package config

import (
	"bytes"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"os"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	Env      string
	Port     string
	BaseURL  string
	LogLevel string

	DBHost     string
	DBPort     string
	DBUser     string
	DBPassword string
	DBName     string
	DBSSLMode  string
	DSN        string
	// Pool sizing (Phase 9B.6; defaults preserve the long-standing 25/25).
	DBMaxOpenConns int
	DBMaxIdleConns int

	JWTSecret     string
	JWTAccessTTL  time.Duration
	JWTRefreshTTL time.Duration

	OTPTTL                 time.Duration
	OTPResendCooldown      time.Duration
	OTPMaxAttempts         int
	OTPProvider            string
	OTPFrom                string
	Fast2SMSAPIKey         string
	Fast2SMSOTPTemplateID  string
	Fast2SMSOTPVariables   string
	Fast2SMSDLTSenderID    string
	Fast2SMSDLTMessageID   string
	Fast2SMSRequestTimeout time.Duration
	QAOTPDeliveryRequested bool
	QAOTPDeliveryEnabled   bool
	QAOTPDeliveryURL       string
	QAOTPWriterToken       string
	QAOTPAllowlist         []string
	QAOTPRunID             string

	UnsupportedOTPProviderRequested bool

	S3Endpoint      string
	S3Region        string
	S3Bucket        string
	S3PrivateBucket string
	S3AccessKey     string
	S3SecretKey     string
	S3UseSSL        bool

	FCMProjectID string

	FCMServiceAccountPath string
	FCMHTTPTimeout        time.Duration
	FCMMaxRetries         int
	FCMTestOTPEnabled     bool
	FCMTestOTPChannel     string

	GoogleOAuthClientID string

	RiderDispatchEnabled        bool
	RiderOfferTimeout           time.Duration
	RiderAvailabilityLease      time.Duration
	RiderEarningsPostingEnabled bool
	RiderEarningsAllowSynthetic bool
	RiderEarningsPolicyApproved bool
	SandboxCODEnabled           bool
	// Requested (raw) QA/sandbox mechanisms, retained so production startup
	// can fail closed instead of silently ignoring incompatible settings (9B.1/D4).
	SandboxCODRequested        bool
	SyntheticEarningsRequested bool
	PaymentSandboxRequested    bool

	// Live payment gateway and bank payout provider configuration (disabled unless
	// explicit provider selection and credentials are supplied).
	PaymentProvider              string
	RazorpayKeyID                string
	RazorpayKeySecret            string
	RazorpayWebhookSecret        string
	CashfreeClientID             string
	CashfreeClientSecret         string
	CashfreeWebhookSecret        string
	CashfreeBaseURL              string
	PayoutProvider               string
	RazorpayXAccountNumber       string
	RazorpayXPayoutWebhookSecret string
	CashfreePayoutClientID       string
	CashfreePayoutClientSecret   string
	CashfreePayoutWebhookSecret  string
	CashfreePayoutBaseURL        string

	CORSOrigins []string

	RateLimitAuth string
	RateLimitAPI  string

	AdminDefaultEmail    string
	AdminDefaultPassword string

	// Handover & Completion Verification Engine (HOV-01).
	// Keys are independent, versioned, and never derived from JWTSecret.
	HandoverOTPEnabled           bool
	HandoverOTPKeyVersion        int
	HandoverOTPHMACKey           string
	HandoverOTPAESKey            string
	HandoverOTPPreviousKeys      string
	HandoverOTPPickupTTL         time.Duration
	HandoverOTPDeliveryTTL       time.Duration
	HandoverOTPServiceTTL        time.Duration
	HandoverOTPMaxAttempts       int
	HandoverOTPLockoutBase       time.Duration
	HandoverOTPCooldown          time.Duration
	HandoverGPSValidationEnabled bool
	HandoverSMSFallbackEnabled   bool
}

func Load() *Config {
	appEnv := getenv("APP_ENV", "production")
	syntheticRequested := strings.EqualFold(getenv("RIDER_EARNINGS_ALLOW_SYNTHETIC", "false"), "true")
	syntheticAllowed := syntheticRequested && (strings.EqualFold(appEnv, "qa") || strings.EqualFold(appEnv, "test"))
	policyApproved := strings.EqualFold(getenv("RIDER_EARNINGS_POLICY_APPROVED", "false"), "true")
	postingRequested := strings.EqualFold(getenv("RIDER_EARNINGS_POSTING_ENABLED", "false"), "true")
	sandboxCODRequested := strings.EqualFold(getenv("SANDBOX_COD_ENABLED", "false"), "true")
	sandboxCODAllowed := sandboxCODRequested && (strings.EqualFold(appEnv, "qa") || strings.EqualFold(appEnv, "test"))
	qaOTPRequested := strings.EqualFold(getenv("QA_OTP_DELIVERY_ENABLED", "false"), "true")
	// SMS_PROVIDER is the documented name for new deployments; preserve the
	// older OTP_PROVIDER variable as a compatibility fallback.
	otpProvider := getenv("SMS_PROVIDER", getenv("OTP_PROVIDER", getenv("OTP_DELIVERY_PROVIDER", "stub")))
	unsupportedOTPProviderRequested := false
	for _, name := range []string{"SMS_PROVIDER", "OTP_PROVIDER", "OTP_DELIVERY_PROVIDER"} {
		value := strings.TrimSpace(os.Getenv(name))
		if strings.EqualFold(value, "fcm_test") || strings.EqualFold(value, "mock") {
			unsupportedOTPProviderRequested = true
		}
	}
	qaOTPAllowed := qaOTPRequested && strings.EqualFold(appEnv, "qa") && strings.EqualFold(otpProvider, "qa_http")
	paymentSandboxRequested := strings.EqualFold(getenv("PAYMENT_SANDBOX_ENABLED", "false"), "true")
	// CORS_ORIGINS is an explicit comma-separated allowlist (9B.1). Empty means
	// same-origin only (no CORS headers are emitted). Wildcards are dropped:
	// this API uses bearer auth today and must never reflect arbitrary origins.
	var corsOrigins []string
	for _, origin := range strings.Split(getenv("CORS_ORIGINS", ""), ",") {
		origin = strings.TrimSpace(origin)
		if origin == "" || origin == "*" {
			continue
		}
		corsOrigins = append(corsOrigins, origin)
	}
	var qaOTPAllowlist []string
	if qaOTPAllowed {
		for _, phone := range strings.Split(getenv("QA_OTP_ALLOWLIST", ""), ",") {
			phone = strings.TrimSpace(phone)
			if phone != "" {
				qaOTPAllowlist = append(qaOTPAllowlist, phone)
			}
		}
	}
	return &Config{
		// Fail closed when the environment is not explicitly marked local. The
		// local Docker Compose stack sets APP_ENV=local by default.
		Env:      appEnv,
		Port:     getenv("APP_PORT", "8080"),
		BaseURL:  getenv("APP_BASE_URL", "http://localhost:8080"),
		LogLevel: getenv("LOG_LEVEL", "info"),

		DBHost:         getenv("DB_HOST", "localhost"),
		DBPort:         getenv("DB_PORT", "5432"),
		DBUser:         getenv("DB_USER", "odsaathi_app"),
		DBPassword:     getenv("DB_PASSWORD", "odsaathi_dev"),
		DBName:         getenv("DB_NAME", "odsaathi"),
		DBSSLMode:      getenv("DB_SSLMODE", "disable"),
		DBMaxOpenConns: parseInt(getenv("DB_MAX_OPEN_CONNS", "25")),
		DBMaxIdleConns: parseInt(getenv("DB_MAX_IDLE_CONNS", "25")),

		JWTSecret:     getenv("JWT_SECRET", "replace-with-strong-secret-min-32-chars"),
		JWTAccessTTL:  parseDuration(getenv("JWT_ACCESS_TTL", "15m")),
		JWTRefreshTTL: parseDuration(getenv("JWT_REFRESH_TTL", "720h")),

		OTPTTL:                 parseDuration(getenv("OTP_TTL", "10m")),
		OTPResendCooldown:      parseDuration(getenv("OTP_RESEND_COOLDOWN", "60s")),
		OTPMaxAttempts:         parseInt(getenv("OTP_MAX_ATTEMPTS", "5")),
		OTPProvider:            otpProvider,
		OTPFrom:                getenv("OTP_FROM", "OdSaathi"),
		Fast2SMSAPIKey:         getenv("FAST2SMS_API_KEY", ""),
		Fast2SMSOTPTemplateID:  getenv("FAST2SMS_OTP_TEMPLATE_ID", ""),
		Fast2SMSOTPVariables:   getenv("FAST2SMS_OTP_VARIABLES", ""),
		Fast2SMSDLTSenderID:    strings.TrimSpace(os.Getenv("FAST2SMS_DLT_SENDER_ID")),
		Fast2SMSDLTMessageID:   strings.TrimSpace(os.Getenv("FAST2SMS_DLT_MESSAGE_ID")),
		Fast2SMSRequestTimeout: parseDuration(getenv("FAST2SMS_REQUEST_TIMEOUT", "5s")),
		QAOTPDeliveryRequested: qaOTPRequested,
		QAOTPDeliveryEnabled:   qaOTPAllowed,
		QAOTPDeliveryURL:       getenv("QA_OTP_DELIVERY_URL", ""),
		QAOTPWriterToken:       getenv("QA_OTP_WRITER_TOKEN", ""),
		QAOTPAllowlist:         qaOTPAllowlist,
		QAOTPRunID:             getenv("QA_OTP_RUN_ID", ""),

		UnsupportedOTPProviderRequested: unsupportedOTPProviderRequested,

		S3Endpoint:      getenv("S3_ENDPOINT", "http://localhost:9000"),
		S3Region:        getenv("S3_REGION", "us-east-1"),
		S3Bucket:        getenv("S3_BUCKET", "odsaathi-media"),
		S3PrivateBucket: getenv("S3_PRIVATE_BUCKET", "odsaathi-private-billing"),
		S3AccessKey:     getenv("S3_ACCESS_KEY", "minioadmin"),
		S3SecretKey:     getenv("S3_SECRET_KEY", "minioadmin"),
		S3UseSSL:        getenv("S3_USE_SSL", "false") == "true",

		// Firebase project identifier — must match the service-account
		// project (google-services.json project_id); not branding.
		FCMProjectID: getenv("FCM_PROJECT_ID", ""),

		FCMServiceAccountPath: getenv("FCM_SERVICE_ACCOUNT_PATH", ""),
		FCMHTTPTimeout:        parseDuration(getenv("FCM_HTTP_TIMEOUT", "10s")),
		FCMMaxRetries:         parseInt(getenv("FCM_MAX_RETRIES", "3")),
		FCMTestOTPEnabled:     strings.EqualFold(getenv("FCM_TEST_OTP_ENABLED", "false"), "true"),
		FCMTestOTPChannel:     getenv("FCM_TEST_OTP_CHANNEL", "verification"),

		GoogleOAuthClientID: getenv("GOOGLE_OAUTH_CLIENT_ID", ""),

		// Dispatch is an explicit feature gate. It remains disabled in shared
		// development/production unless an isolated QA operator opts in.
		RiderDispatchEnabled:   strings.EqualFold(getenv("RIDER_DISPATCH_ENABLED", "false"), "true"),
		RiderOfferTimeout:      parseDuration(getenv("RIDER_OFFER_TIMEOUT", "60s")),
		RiderAvailabilityLease: parseDuration(getenv("RIDER_AVAILABILITY_LEASE", "90s")),
		// Compensation is fail-closed until OdSaathi approves a commercial policy.
		// Synthetic policies are accepted only in explicitly isolated QA stacks.
		RiderEarningsPostingEnabled: postingRequested && (syntheticAllowed || policyApproved),
		RiderEarningsAllowSynthetic: syntheticAllowed,
		RiderEarningsPolicyApproved: policyApproved,
		// Synthetic COD is available only in explicitly isolated QA/test API processes.
		// APP_ENV=local and production always fail closed.
		SandboxCODEnabled: sandboxCODAllowed,

		SandboxCODRequested:        sandboxCODRequested,
		SyntheticEarningsRequested: syntheticRequested,
		PaymentSandboxRequested:    paymentSandboxRequested,

		PaymentProvider:              strings.ToLower(strings.TrimSpace(getenv("PAYMENT_PROVIDER", "disabled"))),
		RazorpayKeyID:                strings.TrimSpace(os.Getenv("RAZORPAY_KEY_ID")),
		RazorpayKeySecret:            strings.TrimSpace(os.Getenv("RAZORPAY_KEY_SECRET")),
		RazorpayWebhookSecret:        strings.TrimSpace(os.Getenv("RAZORPAY_WEBHOOK_SECRET")),
		CashfreeClientID:             strings.TrimSpace(os.Getenv("CASHFREE_CLIENT_ID")),
		CashfreeClientSecret:         strings.TrimSpace(os.Getenv("CASHFREE_CLIENT_SECRET")),
		CashfreeWebhookSecret:        strings.TrimSpace(os.Getenv("CASHFREE_WEBHOOK_SECRET")),
		CashfreeBaseURL:              strings.TrimRight(getenv("CASHFREE_BASE_URL", "https://api.cashfree.com/pg"), "/"),
		PayoutProvider:               strings.ToLower(strings.TrimSpace(getenv("PAYOUT_PROVIDER", "disabled"))),
		RazorpayXAccountNumber:       strings.TrimSpace(os.Getenv("RAZORPAYX_ACCOUNT_NUMBER")),
		RazorpayXPayoutWebhookSecret: strings.TrimSpace(os.Getenv("RAZORPAYX_WEBHOOK_SECRET")),
		CashfreePayoutClientID:       strings.TrimSpace(os.Getenv("CASHFREE_PAYOUT_CLIENT_ID")),
		CashfreePayoutClientSecret:   strings.TrimSpace(os.Getenv("CASHFREE_PAYOUT_CLIENT_SECRET")),
		CashfreePayoutWebhookSecret:  strings.TrimSpace(os.Getenv("CASHFREE_PAYOUT_WEBHOOK_SECRET")),
		CashfreePayoutBaseURL:        strings.TrimRight(getenv("CASHFREE_PAYOUT_BASE_URL", "https://payout-api.cashfree.com"), "/"),

		CORSOrigins: corsOrigins,

		RateLimitAuth: getenv("RATE_LIMIT_AUTH", "5/min"),
		RateLimitAPI:  getenv("RATE_LIMIT_API", "100/min"),

		AdminDefaultEmail:    getenv("ADMIN_DEFAULT_EMAIL", "admin@odsaathi.local"),
		AdminDefaultPassword: getenv("ADMIN_DEFAULT_PASSWORD", "replace-me"),

		HandoverOTPEnabled:           strings.EqualFold(getenv("HANDOVER_OTP_ENABLED", "true"), "true"),
		HandoverOTPKeyVersion:        parseInt(getenv("HANDOVER_OTP_KEY_VERSION", "1")),
		HandoverOTPHMACKey:           strings.TrimSpace(os.Getenv("HANDOVER_OTP_HMAC_KEY")),
		HandoverOTPAESKey:            strings.TrimSpace(os.Getenv("HANDOVER_OTP_AES_KEY")),
		HandoverOTPPreviousKeys:      strings.TrimSpace(os.Getenv("HANDOVER_OTP_PREVIOUS_KEYS")),
		HandoverOTPPickupTTL:         parseDuration(getenv("HANDOVER_OTP_PICKUP_TTL", "30m")),
		HandoverOTPDeliveryTTL:       parseDuration(getenv("HANDOVER_OTP_DELIVERY_TTL", "60m")),
		HandoverOTPServiceTTL:        parseDuration(getenv("HANDOVER_OTP_SERVICE_TTL", "240m")),
		HandoverOTPMaxAttempts:       parseInt(getenv("HANDOVER_OTP_MAX_ATTEMPTS", "5")),
		HandoverOTPLockoutBase:       parseDuration(getenv("HANDOVER_OTP_LOCKOUT_BASE", "5m")),
		HandoverOTPCooldown:          parseDuration(getenv("HANDOVER_OTP_COOLDOWN", "30s")),
		HandoverGPSValidationEnabled: strings.EqualFold(getenv("HANDOVER_GPS_VALIDATION_ENABLED", "false"), "true"),
		HandoverSMSFallbackEnabled:   strings.EqualFold(getenv("HANDOVER_SMS_FALLBACK_ENABLED", "false"), "true"),
	}
}

func (c *Config) DBDSN() string {
	return "host=" + c.DBHost +
		" port=" + c.DBPort +
		" user=" + c.DBUser +
		" password=" + c.DBPassword +
		" dbname=" + c.DBName +
		" sslmode=" + c.DBSSLMode
}

func getenv(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func parseDuration(s string) time.Duration {
	d, err := time.ParseDuration(s)
	if err != nil {
		return time.Second
	}
	return d
}

func parseInt(s string) int {
	n, err := strconv.Atoi(s)
	if err != nil {
		return 0
	}
	return n
}

func (c *Config) IsLocal() bool {
	return strings.EqualFold(c.Env, "local")
}

// ValidateAuth rejects unsafe production authentication configuration before
// the API starts listening. Development defaults remain available in local.
func (c *Config) ValidateAuth() error {
	if c == nil {
		return errors.New("configuration is required")
	}
	if c.JWTAccessTTL <= 0 || c.JWTRefreshTTL <= 0 || c.OTPTTL <= 0 || c.OTPMaxAttempts <= 0 {
		return errors.New("authentication expiries and attempt limits must be positive")
	}
	if !c.IsLocal() && (len(strings.TrimSpace(c.JWTSecret)) < 32 || c.JWTSecret == "replace-with-strong-secret-min-32-chars") {
		return errors.New("JWT_SECRET must be explicitly configured with at least 32 characters outside local mode")
	}
	// These proposed providers are not implemented yet. Never silently start
	// with a no-op provider, including in production or a misconfigured QA run.
	if c.UnsupportedOTPProviderRequested || strings.EqualFold(strings.TrimSpace(c.OTPProvider), "fcm_test") || strings.EqualFold(strings.TrimSpace(c.OTPProvider), "mock") {
		return errors.New("requested OTP delivery provider is not implemented and cannot be enabled")
	}
	if c.QAOTPDeliveryEnabled {
		if !strings.EqualFold(c.Env, "qa") || !strings.EqualFold(c.OTPProvider, "qa_http") {
			return errors.New("QA OTP delivery is only valid with APP_ENV=qa and OTP_PROVIDER=qa_http")
		}
		if strings.TrimSpace(c.QAOTPDeliveryURL) == "" || len(c.QAOTPWriterToken) < 32 || strings.TrimSpace(c.QAOTPRunID) == "" {
			return errors.New("QA OTP delivery requires a private inbox endpoint, writer credential, and run ID")
		}
		if len(c.QAOTPRunID) < 16 || len(c.QAOTPRunID) > 80 {
			return errors.New("QA OTP run ID is invalid")
		}
		for _, r := range c.QAOTPRunID {
			if !(r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r >= '0' && r <= '9' || r == '-' || r == '_') {
				return errors.New("QA OTP run ID is invalid")
			}
		}
	}
	if c.QAOTPDeliveryRequested && (!strings.EqualFold(c.Env, "qa") || !strings.EqualFold(c.OTPProvider, "qa_http")) {
		return errors.New("QA OTP delivery cannot be enabled outside an isolated QA environment")
	}
	if (strings.EqualFold(c.OTPProvider, "qa_file") || strings.EqualFold(c.OTPProvider, "qa_http")) && (!strings.EqualFold(c.Env, "qa") || !c.QAOTPDeliveryEnabled) {
		return errors.New("QA OTP provider requires explicit isolated QA delivery enablement")
	}
	if strings.EqualFold(c.OTPProvider, "fast2sms") {
		if !strings.EqualFold(c.Env, "production") {
			return errors.New("Fast2SMS delivery is restricted to production; use the isolated QA provider for tests")
		}
		if err := c.ValidateFast2SMSTemplate(); err != nil {
			return err
		}
		if c.Fast2SMSRequestTimeout <= 0 || c.Fast2SMSRequestTimeout > 20*time.Second {
			return errors.New("Fast2SMS request timeout must be greater than zero and at most 20 seconds")
		}
		if strings.ContainsAny(c.Fast2SMSOTPVariables, "\r\n") || len(c.Fast2SMSOTPVariables) > 512 {
			return errors.New("Fast2SMS OTP template variables are invalid")
		}
	}
	if c.FCMTestOTPEnabled {
		// FCM test OTP delivers login codes to a registered installation instead
		// of an SMS provider, so it must never run outside the isolated QA stack.
		if !strings.EqualFold(c.Env, "qa") {
			return errors.New("FCM test OTP is restricted to APP_ENV=qa")
		}
		if strings.TrimSpace(c.QAOTPRunID) == "" || len(c.QAOTPRunID) < 16 {
			return errors.New("FCM test OTP requires a QA run identifier")
		}
		if strings.TrimSpace(c.FCMServiceAccountPath) == "" || strings.TrimSpace(c.FCMProjectID) == "" {
			return errors.New("FCM test OTP requires an FCM service account and project")
		}
	}
	// Google Sign-In requires an explicit OAuth client ID; never use the default
	// web client from google-services.json.
	if strings.TrimSpace(c.GoogleOAuthClientID) == "" && strings.EqualFold(c.Env, "production") {
		return errors.New("GOOGLE_OAUTH_CLIENT_ID is required in production")
	}
	return nil
}

// ValidateFast2SMSTemplate checks the selected route without exposing provider credentials.
func (c *Config) ValidateFast2SMSTemplate() error {
	if strings.TrimSpace(c.Fast2SMSAPIKey) == "" {
		return errors.New("Fast2SMS requires a server-side API key")
	}
	if c.Fast2SMSDLTSenderID == "" && c.Fast2SMSDLTMessageID == "" {
		if strings.TrimSpace(c.Fast2SMSOTPTemplateID) == "" {
			return errors.New("Fast2SMS Smart OTP requires an approved OTP template ID")
		}
		return nil
	}
	if c.Fast2SMSOTPTemplateID != "" || len(c.Fast2SMSDLTSenderID) != 6 || strings.Trim(c.Fast2SMSDLTSenderID, "ABCDEFGHIJKLMNOPQRSTUVWXYZ") != "" ||
		c.Fast2SMSDLTMessageID == "" || strings.Trim(c.Fast2SMSDLTMessageID, "0123456789") != "" {
		return errors.New("Fast2SMS DLT requires an approved sender and numeric Message ID, with Smart OTP unset")
	}
	if strings.Count(c.Fast2SMSOTPVariables, "{otp}") != 1 {
		return errors.New("Fast2SMS DLT variables require one {otp} placeholder in approved order")
	}
	return nil
}

// ValidateProductionGuards implements founder decision D4 (Phase 9B.1):
// a production process must fail to start when QA/sandbox/test-only mechanisms
// are requested, instead of silently ignoring them. Non-production
// environments are unaffected (their gating already lives in Load/ValidateAuth).
func (c *Config) ValidateProductionGuards() error {
	if c == nil || !strings.EqualFold(c.Env, "production") {
		return nil
	}
	if c.QAOTPDeliveryEnabled || c.QAOTPDeliveryRequested {
		return errors.New("production must not enable QA OTP delivery (APP_ENV=production)")
	}
	if c.FCMTestOTPEnabled {
		return errors.New("production must not enable FCM test OTP (APP_ENV=production)")
	}
	if c.SandboxCODRequested || c.SandboxCODEnabled {
		return errors.New("production must not enable sandbox COD (APP_ENV=production)")
	}
	if c.SyntheticEarningsRequested || c.RiderEarningsAllowSynthetic {
		return errors.New("production must not enable synthetic rider earnings (APP_ENV=production)")
	}
	if c.PaymentSandboxRequested {
		return errors.New("production must not enable the payment sandbox provider (APP_ENV=production)")
	}
	if p := strings.TrimSpace(c.OTPProvider); p == "" || strings.EqualFold(p, "stub") {
		return errors.New("production requires a real OTP delivery provider (stub provider cannot deliver login codes)")
	}
	return nil
}

// DecodeHandoverKeyBytes decodes a hex, base64, or raw UTF-8 secret into key bytes.
func DecodeHandoverKeyBytes(raw string) ([]byte, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil, errors.New("handover OTP key is required")
	}
	if len(trimmed) == 64 {
		if b, err := hex.DecodeString(trimmed); err == nil && len(b) == 32 {
			return b, nil
		}
	}
	if b, err := base64.StdEncoding.DecodeString(trimmed); err == nil && len(b) >= 32 {
		return b, nil
	}
	if b, err := base64.RawStdEncoding.DecodeString(trimmed); err == nil && len(b) >= 32 {
		return b, nil
	}
	if len(trimmed) >= 32 {
		return []byte(trimmed), nil
	}
	return nil, errors.New("handover OTP key must be at least 32 bytes (raw, hex, or base64)")
}

// ValidateHandoverOTP enforces independent, versioned HMAC and AES-256-GCM keys
// and positive policy bounds. It fails closed whenever handover OTP is enabled
// without valid independent configuration.
func (c *Config) ValidateHandoverOTP() error {
	if c == nil {
		return errors.New("configuration is required")
	}
	if !c.HandoverOTPEnabled {
		return nil
	}
	if c.HandoverOTPKeyVersion < 1 {
		return errors.New("HANDOVER_OTP_KEY_VERSION must be >= 1")
	}
	hmacKey, err := DecodeHandoverKeyBytes(c.HandoverOTPHMACKey)
	if err != nil {
		return errors.New("HANDOVER_OTP_HMAC_KEY is missing or invalid: " + err.Error())
	}
	if len(hmacKey) < 32 {
		return errors.New("HANDOVER_OTP_HMAC_KEY must decode to at least 32 bytes")
	}
	aesKey, err := DecodeHandoverKeyBytes(c.HandoverOTPAESKey)
	if err != nil {
		return errors.New("HANDOVER_OTP_AES_KEY is missing or invalid: " + err.Error())
	}
	if len(aesKey) != 32 {
		return errors.New("HANDOVER_OTP_AES_KEY must decode to exactly 32 bytes for AES-256-GCM")
	}
	if c.JWTSecret != "" {
		jwtBytes := []byte(strings.TrimSpace(c.JWTSecret))
		if bytes.Equal(hmacKey, jwtBytes) || bytes.Equal(aesKey, jwtBytes) {
			return errors.New("handover OTP keys must be independent of JWT_SECRET")
		}
	}
	if bytes.Equal(hmacKey, aesKey) {
		return errors.New("HANDOVER_OTP_HMAC_KEY and HANDOVER_OTP_AES_KEY must be distinct keys")
	}
	if c.HandoverOTPPickupTTL <= 0 || c.HandoverOTPDeliveryTTL <= 0 || c.HandoverOTPServiceTTL <= 0 {
		return errors.New("handover OTP TTLs must be positive")
	}
	if c.HandoverOTPMaxAttempts < 1 || c.HandoverOTPMaxAttempts > 20 {
		return errors.New("HANDOVER_OTP_MAX_ATTEMPTS must be between 1 and 20")
	}
	if c.HandoverOTPLockoutBase <= 0 || c.HandoverOTPCooldown < 0 {
		return errors.New("handover OTP lockout and cooldown durations are invalid")
	}
	if c.HandoverSMSFallbackEnabled && strings.TrimSpace(c.Fast2SMSAPIKey) == "" {
		return errors.New("HANDOVER_SMS_FALLBACK_ENABLED requires Fast2SMS credentials")
	}
	return nil
}

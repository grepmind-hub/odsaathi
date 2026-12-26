package handoverotp

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"math/big"
	"strconv"
	"strings"

	"odsaathi/backend/pkg/config"
)

// KeyRing holds versioned, independent HMAC-SHA256 and AES-256-GCM keys.
// Keys are never derived from JWT_SECRET.
type KeyRing struct {
	ActiveVersion int
	hmacKeys      map[int][]byte
	aesKeys       map[int][]byte
}

// NewKeyRingFromConfig builds a fail-closed KeyRing from validated Config.
func NewKeyRingFromConfig(cfg *config.Config) (*KeyRing, error) {
	if err := cfg.ValidateHandoverOTP(); err != nil {
		return nil, err
	}
	if !cfg.HandoverOTPEnabled {
		return nil, errors.New("handover OTP engine is disabled")
	}
	hmacKey, err := config.DecodeHandoverKeyBytes(cfg.HandoverOTPHMACKey)
	if err != nil {
		return nil, err
	}
	aesKey, err := config.DecodeHandoverKeyBytes(cfg.HandoverOTPAESKey)
	if err != nil {
		return nil, err
	}
	kr := &KeyRing{
		ActiveVersion: cfg.HandoverOTPKeyVersion,
		hmacKeys:      map[int][]byte{cfg.HandoverOTPKeyVersion: hmacKey},
		aesKeys:       map[int][]byte{cfg.HandoverOTPKeyVersion: aesKey},
	}
	if err := kr.loadPreviousKeys(cfg.HandoverOTPPreviousKeys); err != nil {
		return nil, err
	}
	return kr, nil
}

// parse format: "v1:<hmac>:<aes>,v2:<hmac>:<aes>"
func (kr *KeyRing) loadPreviousKeys(raw string) error {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	for _, entry := range strings.Split(trimmed, ",") {
		entry = strings.TrimSpace(entry)
		if entry == "" {
			continue
		}
		parts := strings.Split(entry, ":")
		if len(parts) != 3 {
			return errors.New("HANDOVER_OTP_PREVIOUS_KEYS entry must be version:hmac:aes")
		}
		verStr := strings.TrimPrefix(strings.TrimSpace(parts[0]), "v")
		ver, err := strconv.Atoi(verStr)
		if err != nil || ver < 1 {
			return errors.New("invalid version in HANDOVER_OTP_PREVIOUS_KEYS")
		}
		if ver == kr.ActiveVersion {
			continue
		}
		hKey, err := config.DecodeHandoverKeyBytes(parts[1])
		if err != nil {
			return fmt.Errorf("previous hmac key v%d: %w", ver, err)
		}
		aKey, err := config.DecodeHandoverKeyBytes(parts[2])
		if err != nil || len(aKey) != 32 {
			return fmt.Errorf("previous aes key v%d must be 32 bytes", ver)
		}
		kr.hmacKeys[ver] = hKey
		kr.aesKeys[ver] = aKey
	}
	return nil
}

// GenerateSixDigitCode returns a cryptographically random 6-digit numeric code.
func GenerateSixDigitCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("%06d", n.Int64()), nil
}

// ComputeHMAC binds the 6-digit code to verificationID, subjectType, subjectID,
// purpose, assignmentID, and keyVersion using keyed HMAC-SHA256.
func (kr *KeyRing) ComputeHMAC(version int, verificationID string, subjectType SubjectType, subjectID string, purpose Purpose, assignmentID string, code string) ([]byte, error) {
	key, ok := kr.hmacKeys[version]
	if !ok {
		return nil, fmt.Errorf("unknown handover HMAC key version %d", version)
	}
	m := hmac.New(sha256.New, key)
	payload := fmt.Sprintf("v%d|%s|%s|%s|%s|%s|%s",
		version,
		strings.TrimSpace(verificationID),
		subjectType,
		strings.TrimSpace(subjectID),
		purpose,
		strings.TrimSpace(assignmentID),
		strings.TrimSpace(code),
	)
	_, _ = m.Write([]byte(payload))
	return m.Sum(nil), nil
}

// VerifyHMAC performs constant-time HMAC verification.
func (kr *KeyRing) VerifyHMAC(expectedDigest []byte, version int, verificationID string, subjectType SubjectType, subjectID string, purpose Purpose, assignmentID string, code string) (bool, error) {
	candidate, err := kr.ComputeHMAC(version, verificationID, subjectType, subjectID, purpose, assignmentID, code)
	if err != nil {
		return false, err
	}
	return hmac.Equal(expectedDigest, candidate), nil
}

func aadBytes(version int, verificationID string, subjectType SubjectType, subjectID string, purpose Purpose) []byte {
	return []byte(fmt.Sprintf("v%d|%s|%s|%s|%s", version, verificationID, subjectType, subjectID, purpose))
}

// Encrypt seals the 6-digit code with AES-256-GCM bound to verification metadata via AAD.
func (kr *KeyRing) Encrypt(version int, verificationID string, subjectType SubjectType, subjectID string, purpose Purpose, code string) ([]byte, error) {
	key, ok := kr.aesKeys[version]
	if !ok {
		return nil, fmt.Errorf("unknown handover AES key version %d", version)
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return nil, err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return nil, err
	}
	aad := aadBytes(version, verificationID, subjectType, subjectID, purpose)
	return gcm.Seal(nonce, nonce, []byte(code), aad), nil
}

// Decrypt unseals the stored AES-256-GCM ciphertext for authorized redisplay.
func (kr *KeyRing) Decrypt(version int, verificationID string, subjectType SubjectType, subjectID string, purpose Purpose, ciphertext []byte) (string, error) {
	key, ok := kr.aesKeys[version]
	if !ok {
		return "", fmt.Errorf("unknown handover AES key version %d", version)
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	nonceSize := gcm.NonceSize()
	if len(ciphertext) < nonceSize {
		return "", errors.New("invalid handover ciphertext")
	}
	nonce, sealed := ciphertext[:nonceSize], ciphertext[nonceSize:]
	aad := aadBytes(version, verificationID, subjectType, subjectID, purpose)
	plain, err := gcm.Open(nil, nonce, sealed, aad)
	if err != nil {
		return "", err
	}
	return string(plain), nil
}

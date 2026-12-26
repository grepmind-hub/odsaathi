package handoverotp

import (
	"context"
	"fmt"
	"net/http"
	"time"
)

type SubjectType string

const (
	SubjectDeliveryJob      SubjectType = "delivery_job"
	SubjectTransportBooking SubjectType = "transport_booking"
	SubjectServiceRequest   SubjectType = "service_request"
)

type Purpose string

const (
	PurposePickup            Purpose = "pickup"
	PurposeDelivery          Purpose = "delivery"
	PurposeTripStart         Purpose = "trip_start"
	PurposeGoodsHandover     Purpose = "goods_handover"
	PurposeServiceCompletion Purpose = "service_completion"
)

// Error represents a structured verification failure with HTTP status & machine code.
type Error struct {
	Status            int    `json:"-"`
	Code              string `json:"code"`
	Message           string `json:"message"`
	RetryAfterSeconds int    `json:"retry_after_seconds,omitempty"`
}

func (e *Error) Error() string { return fmt.Sprintf("%s: %s", e.Code, e.Message) }

func newError(status int, code, message string) *Error {
	return &Error{Status: status, Code: code, Message: message}
}

func lockoutError(retryAfter time.Duration) *Error {
	secs := int(retryAfter.Seconds())
	if secs < 1 {
		secs = 1
	}
	return &Error{
		Status:            http.StatusLocked,
		Code:              "OTP_LOCKED_OUT",
		Message:           "Too many failed verification attempts. Please wait before trying again.",
		RetryAfterSeconds: secs,
	}
}

// Policy holds configurable TTL, attempt, lockout, and cooldown bounds.
type Policy struct {
	PickupTTL       time.Duration
	DeliveryTTL     time.Duration
	ServiceTTL      time.Duration
	MaxAttempts     int
	LockoutBase     time.Duration
	Cooldown        time.Duration
	GPSRequired     bool
	SMSFallback     bool
}

func (p Policy) TTLForPurpose(purpose Purpose) time.Duration {
	switch purpose {
	case PurposePickup, PurposeTripStart:
		if p.PickupTTL > 0 {
			return p.PickupTTL
		}
		return 30 * time.Minute
	case PurposeServiceCompletion:
		if p.ServiceTTL > 0 {
			return p.ServiceTTL
		}
		return 240 * time.Minute
	default:
		if p.DeliveryTTL > 0 {
			return p.DeliveryTTL
		}
		return 60 * time.Minute
	}
}

// GPSInput carries optional client-submitted coordinates for proximity evidence.
type GPSInput struct {
	Latitude       *float64 `json:"latitude,omitempty"`
	Longitude      *float64 `json:"longitude,omitempty"`
	AccuracyMeters *float64 `json:"accuracy_meters,omitempty"`
	ExceptionNote  string   `json:"gps_exception_reason,omitempty"`
}

// ProximityResult is returned by the shared Location Tracking module when wired.
type ProximityResult struct {
	Checked        bool    `json:"checked"`
	WithinRadius   bool    `json:"within_radius"`
	DistanceMeters float64 `json:"distance_meters,omitempty"`
	ThresholdMeter float64 `json:"threshold_meters,omitempty"`
	Reason         string  `json:"reason,omitempty"`
}

// LocationProximityChecker is the integration interface for the planned shared
// Location Tracking module (Point 7). Until wired, GPS validation remains disabled.
type LocationProximityChecker interface {
	CheckProximity(ctx context.Context, subjectType SubjectType, subjectID string, purpose Purpose, assigneeUserID string, gps GPSInput) (ProximityResult, error)
}

type IssueParams struct {
	SubjectType     SubjectType
	SubjectID       string
	Purpose         Purpose
	AssignmentID    string
	AssigneeUserID  string
	RecipientUserID string
	IssuedBy        string
	ActorRole       string
	TTL             time.Duration
}

type ViewParams struct {
	SubjectType  SubjectType
	SubjectID    string
	Purpose      Purpose
	ViewerUserID string
	ViewerRole   string
}

type RenewParams struct {
	SubjectType SubjectType
	SubjectID   string
	Purpose     Purpose
	ActorUserID string
	ActorRole   string
	TTL         time.Duration
}

type RegenerateParams struct {
	SubjectType     SubjectType
	SubjectID       string
	Purpose         Purpose
	AssignmentID    string
	AssigneeUserID  string
	RecipientUserID string
	ActorUserID     string
	ActorRole       string
	TTL             time.Duration
}

type VerifyParams struct {
	SubjectType    SubjectType
	SubjectID      string
	Purpose        Purpose
	AssignmentID   string
	AssigneeUserID string
	ActorUserID    string
	ActorRole      string
	Code           string
	GPS            GPSInput
}

type VerificationView struct {
	VerificationID   string    `json:"verification_id"`
	SubjectType      string    `json:"subject_type"`
	SubjectID        string    `json:"subject_id"`
	Purpose          string    `json:"purpose"`
	Code             string    `json:"code"`
	IssuedAt         time.Time `json:"issued_at"`
	ExpiresAt        time.Time `json:"expires_at"`
	ExpiresInSeconds int       `json:"expires_in_seconds"`
	Attempts         int       `json:"attempts"`
	MaxAttempts      int       `json:"max_attempts"`
	LockedUntil      *time.Time `json:"locked_until,omitempty"`
}

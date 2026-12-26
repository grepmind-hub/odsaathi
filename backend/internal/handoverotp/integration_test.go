package handoverotp

import (
	"context"
	"errors"
	"os"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"
	"odsaathi/backend/pkg/database"
)

func openIntegrationDB(t *testing.T) *database.DB {
	t.Helper()
	dsn := os.Getenv("HANDOVER_TEST_DSN")
	if dsn == "" {
		t.Skip("HANDOVER_TEST_DSN not set; skipping DB integration test")
	}
	db, err := database.Open(dsn, 10, 5, time.Minute)
	if err != nil {
		t.Fatalf("open db: %v", err)
	}
	t.Cleanup(func() { _ = db.Close() })
	return db
}

func TestEngineDBLifecycleLockoutConcurrencyAndAppendOnly(t *testing.T) {
	db := openIntegrationDB(t)
	ctx := context.Background()
	kr, err := NewKeyRingFromConfig(testConfig())
	if err != nil {
		t.Fatalf("NewKeyRingFromConfig: %v", err)
	}
	eng := NewEngineWithKeys(db, kr, Policy{
		PickupTTL:   30 * time.Minute,
		DeliveryTTL: 60 * time.Minute,
		ServiceTTL:  240 * time.Minute,
		MaxAttempts: 5,
		LockoutBase: 5 * time.Minute,
		Cooldown:    0,
	})

	subjectID := uuid.NewString()
	assignID := uuid.NewString()

	// 1. Idempotent EnsureActive returns the same code & verification_id.
	v1, err := eng.EnsureActive(ctx, nil, IssueParams{
		SubjectType:  SubjectDeliveryJob,
		SubjectID:    subjectID,
		Purpose:      PurposePickup,
		AssignmentID: assignID,
	})
	if err != nil {
		t.Fatalf("EnsureActive 1: %v", err)
	}
	v2, err := eng.EnsureActive(ctx, nil, IssueParams{
		SubjectType:  SubjectDeliveryJob,
		SubjectID:    subjectID,
		Purpose:      PurposePickup,
		AssignmentID: assignID,
	})
	if err != nil {
		t.Fatalf("EnsureActive 2: %v", err)
	}
	if v1.VerificationID != v2.VerificationID || v1.Code != v2.Code {
		t.Fatalf("EnsureActive not idempotent: %+v vs %+v", v1, v2)
	}

	// 2. ViewActive returns same code without regenerating.
	viewed, err := eng.ViewActive(ctx, ViewParams{
		SubjectType: SubjectDeliveryJob,
		SubjectID:   subjectID,
		Purpose:     PurposePickup,
	})
	if err != nil || viewed.Code != v1.Code {
		t.Fatalf("ViewActive mismatch: %+v err=%v", viewed, err)
	}

	// 3. Failed attempts persist and survive Regenerate (cannot reset attempts).
	wrong := "000000"
	if wrong == v1.Code {
		wrong = "999999"
	}
	for i := 0; i < 2; i++ {
		if err := eng.Verify(ctx, nil, VerifyParams{
			SubjectType:  SubjectDeliveryJob,
			SubjectID:    subjectID,
			Purpose:      PurposePickup,
			AssignmentID: assignID,
			Code:         wrong,
		}); err == nil {
			t.Fatal("expected wrong code to fail")
		}
	}
	regen, err := eng.Regenerate(ctx, RegenerateParams{
		SubjectType:  SubjectDeliveryJob,
		SubjectID:    subjectID,
		Purpose:      PurposePickup,
		AssignmentID: assignID,
	})
	if err != nil {
		t.Fatalf("Regenerate: %v", err)
	}
	if regen.Attempts != 2 {
		t.Fatalf("expected Regenerate to preserve 2 failed attempts, got %d", regen.Attempts)
	}

	// 4. 3 more wrong attempts trigger persistent lockout (2 + 3 = 5).
	for i := 0; i < 3; i++ {
		err = eng.Verify(ctx, nil, VerifyParams{
			SubjectType:  SubjectDeliveryJob,
			SubjectID:    subjectID,
			Purpose:      PurposePickup,
			AssignmentID: assignID,
			Code:         wrong,
		})
	}
	var he *Error
	if !errors.As(err, &he) || he.Code != "OTP_LOCKED_OUT" {
		t.Fatalf("expected OTP_LOCKED_OUT on 5th failed attempt, got %v", err)
	}

	// 5. Concurrent single-use verification on a fresh subject: exactly 1 succeeds.
	concSubject := uuid.NewString()
	concAssign := uuid.NewString()
	vc, err := eng.EnsureActive(ctx, nil, IssueParams{
		SubjectType:  SubjectDeliveryJob,
		SubjectID:    concSubject,
		Purpose:      PurposeDelivery,
		AssignmentID: concAssign,
	})
	if err != nil {
		t.Fatalf("EnsureActive concurrent: %v", err)
	}

	var wg sync.WaitGroup
	var mu sync.Mutex
	successes := 0
	for i := 0; i < 5; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if vErr := eng.Verify(ctx, nil, VerifyParams{
				SubjectType:  SubjectDeliveryJob,
				SubjectID:    concSubject,
				Purpose:      PurposeDelivery,
				AssignmentID: concAssign,
				Code:         vc.Code,
			}); vErr == nil {
				mu.Lock()
				successes++
				mu.Unlock()
			}
		}()
	}
	wg.Wait()
	if successes != 1 {
		t.Fatalf("expected exactly 1 atomic consumption, got %d", successes)
	}

	// 6. Append-only audit log trigger must reject UPDATE/DELETE.
	if _, err := db.ExecContext(ctx, `DELETE FROM handover_verification_events WHERE subject_id = $1::uuid`, subjectID); err == nil {
		t.Fatal("expected append-only trigger to reject DELETE on handover_verification_events")
	}

	// Cleanup test rows (events are immutable; leave or clean only non-immutable if needed).
}

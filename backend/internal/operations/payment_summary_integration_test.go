package operations

import (
	"context"
	"os"
	"testing"
	"time"

	"abashyaka/backend/pkg/database"
)

// Runs after an isolated lifecycle fixture; it never inserts financial data.
func TestPaymentSummaryExistingSyntheticLifecyclePostGIS(t *testing.T) {
	dsn := os.Getenv("TEST_DATABASE_DSN")
	if dsn == "" {
		t.Skip("requires isolated synthetic lifecycle database")
	}
	db, err := database.Open(dsn, 4, 2, time.Minute)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	var row struct {
		ID     string `db:"id"`
		UserID string `db:"customer_user_id"`
		Method string `db:"method"`
	}
	err = db.Get(&row, `SELECT o.id::text id,o.customer_user_id::text customer_user_id,o.payment_method method
		FROM customer_orders o JOIN order_tax_snapshots s ON s.order_id=o.id
		WHERE s.is_synthetic_qa AND o.status='delivered' AND o.payment_method='upi' AND o.payment_status='paid'
		AND EXISTS (SELECT 1 FROM payment_intents pi
			JOIN payment_attempts pa ON pa.payment_intent_id=pi.id
			JOIN payment_provider_events pe ON pe.payment_attempt_id=pa.id
			JOIN financial_journals fj ON fj.id=pe.financial_journal_id
			WHERE pi.order_id=o.id AND pi.customer_user_id=o.customer_user_id
			AND pi.amount_minor=round(o.grand_total*100)::bigint AND pi.currency=o.currency AND pi.status='paid'
			AND pa.status='succeeded' AND pa.amount_minor=pi.amount_minor AND pa.currency=pi.currency
			AND pe.processing_state='processed' AND pe.amount_minor=pa.amount_minor AND pe.currency=pa.currency
			AND fj.status='posted' AND fj.source_type='sandbox_payment_capture'
			AND fj.source_id=pa.id::text AND fj.source_event='verified_capture')
		AND NOT EXISTS (SELECT 1 FROM payment_intents pi JOIN payment_attempts pa ON pa.payment_intent_id=pi.id
			WHERE pi.order_id=o.id AND (pi.status='reconciliation_required' OR pa.status='reconciliation_required'
			OR EXISTS (SELECT 1 FROM payment_provider_events pe WHERE pe.payment_attempt_id=pa.id AND pe.processing_state='reconciliation_required')))
		AND NOT EXISTS (SELECT 1 FROM payment_refunds pr WHERE pr.order_id=o.id AND pr.status NOT IN ('failed','rejected'))
		ORDER BY o.created_at LIMIT 1`)
	if err != nil {
		t.Fatalf("synthetic verified UPI order missing: %v", err)
	}
	orders := []orderResponse{{ID: row.ID, PaymentMethod: row.Method}}
	if err := NewService(db).populatePaymentSummaries(context.Background(), orders, row.UserID); err != nil {
		t.Fatal(err)
	}
	want := "paid"
	if row.Method == "cash_on_delivery" {
		want = "cash_collected"
	}
	if orders[0].PaymentSummary == nil || orders[0].PaymentSummary.CustomerStatus != want {
		t.Fatalf("got %#v want %s", orders[0].PaymentSummary, want)
	}
	orders[0].PaymentSummary = nil
	if err := NewService(db).populatePaymentSummaries(context.Background(), orders, "00000000-0000-4000-8000-000000000000"); err != nil {
		t.Fatal(err)
	}
	if orders[0].PaymentSummary != nil {
		t.Fatal("cross-customer summary leaked")
	}
	// A previously captured order can later require reconciliation. Do not
	// infer paid from its legacy status or posted journal alone.
	var disputed struct {
		ID     string `db:"id"`
		UserID string `db:"customer_user_id"`
	}
	err = db.Get(&disputed, `SELECT o.id::text id,o.customer_user_id::text customer_user_id
		FROM customer_orders o JOIN order_tax_snapshots s ON s.order_id=o.id
		JOIN payment_intents pi ON pi.order_id=o.id
		WHERE s.is_synthetic_qa AND o.payment_method='upi' AND o.payment_status='paid'
		AND pi.status='reconciliation_required' ORDER BY o.created_at LIMIT 1`)
	if err != nil {
		t.Fatalf("synthetic reconciliation-required order missing: %v", err)
	}
	disputedOrders := []orderResponse{{ID: disputed.ID, PaymentMethod: "upi"}}
	if err := NewService(db).populatePaymentSummaries(context.Background(), disputedOrders, disputed.UserID); err != nil {
		t.Fatal(err)
	}
	if disputedOrders[0].PaymentSummary == nil || disputedOrders[0].PaymentSummary.CustomerStatus != "under_review" {
		t.Fatalf("reconciliation-required order summary: %#v", disputedOrders[0].PaymentSummary)
	}
	// No extra access is granted: an underprivileged application role must
	// retain order reads and receive an explicitly pending summary.
	db.SetMaxOpenConns(1)
	if _, err := db.Exec("SET ROLE abashyaka_api"); err != nil {
		t.Fatal(err)
	}
	defer db.Exec("RESET ROLE")
	orders[0].PaymentAmountMinor = 20500
	orders[0].Currency = "INR"
	if err := NewService(db).populatePaymentSummaries(context.Background(), orders, row.UserID); err != nil {
		t.Fatal(err)
	}
	if orders[0].PaymentSummary == nil || (row.Method == "cash_on_delivery" && orders[0].PaymentSummary.CustomerStatus != "cash_collected") || (row.Method == "upi" && orders[0].PaymentSummary.CustomerStatus != "confirmation_pending" && orders[0].PaymentSummary.CustomerStatus != "paid") {
		t.Fatalf("restricted-role summary unexpected: %#v", orders[0].PaymentSummary)
	}
}

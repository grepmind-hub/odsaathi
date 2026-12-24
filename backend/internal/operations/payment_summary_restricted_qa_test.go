package operations

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"abashyaka/backend/pkg/database"
	"github.com/jackc/pgx/v5/pgconn"
)

// Uses a pre-existing synthetic lifecycle fixture. Both connections must
// point to isolated QA; the runtime connection must use the application login.
func TestPaymentSummaryRestrictedLoginPostGIS(t *testing.T) {
	adminDSN, runtimeDSN := os.Getenv("TEST_DATABASE_DSN"), os.Getenv("TEST_RESTRICTED_RUNTIME_DSN")
	if adminDSN == "" || runtimeDSN == "" {
		t.Skip("requires an isolated lifecycle fixture and restricted login")
	}
	admin, err := database.Open(adminDSN, 2, 1, time.Minute)
	if err != nil {
		t.Fatal(err)
	}
	defer admin.Close()
	app, err := database.Open(runtimeDSN, 4, 2, time.Minute)
	if err != nil {
		t.Fatal(err)
	}
	defer app.Close()
	var current, session string
	if err := app.QueryRow(`SELECT current_user,session_user`).Scan(&current, &session); err != nil || current != "abashyaka_api" || session != current {
		t.Fatalf("expected the application login, got %q/%q: %v", current, session, err)
	}
	var order struct {
		ID    string `db:"id"`
		Owner string `db:"owner"`
	}
	if err := admin.Get(&order, `SELECT o.id::text id,o.customer_user_id::text owner
		FROM customer_orders o JOIN customer_cod_payment_projection p ON p.order_id=o.id
		JOIN order_tax_snapshots s ON s.order_id=o.id AND s.is_synthetic_qa
		WHERE p.customer_status='cash_collected' AND o.status='delivered'
		AND o.payment_status='not_collected' ORDER BY o.created_at LIMIT 1`); err != nil {
		t.Fatalf("verified synthetic COD fixture missing: %v", err)
	}
	svc := NewService(app)
	if _, err := svc.loadOrder(context.Background(), order.ID, order.Owner, false); err != nil {
		t.Fatalf("restricted owner order load: %v", err)
	}
	get := func(owner string) *httptest.ResponseRecorder {
		req := httptest.NewRequest(http.MethodGet, "/", nil)
		req.SetPathValue("id", order.ID)
		rec := httptest.NewRecorder()
		svc.GetOrder(rec, req, owner)
		return rec
	}
	rec := get(order.Owner)
	if rec.Code != http.StatusOK {
		t.Fatalf("owner order response: HTTP %d %s", rec.Code, rec.Body.String())
	}
	var response struct {
		Data struct {
			PaymentStatus  string          `json:"payment_status"`
			PaymentSummary *paymentSummary `json:"payment_summary"`
		} `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &response); err != nil {
		t.Fatal(err)
	}
	if response.Data.PaymentStatus != "not_collected" || response.Data.PaymentSummary == nil || response.Data.PaymentSummary.CustomerStatus != "cash_collected" {
		t.Fatalf("unexpected customer payment contract: %#v", response.Data)
	}
	if strings.Contains(rec.Body.String(), "source_collection_id") {
		t.Fatal("customer response exposed the internal collection identifier")
	}
	var otherOwner string
	if err := admin.Get(&otherOwner, `SELECT id::text FROM users WHERE display_name LIKE 'QA Mixed %' AND id<>$1 LIMIT 1`, order.Owner); err != nil {
		t.Fatalf("synthetic stranger missing: %v", err)
	}
	if other := get(otherOwner); other.Code != http.StatusNotFound {
		t.Fatalf("cross-customer order response: HTTP %d", other.Code)
	}
	var uncollectedID string
	if err := admin.Get(&uncollectedID, `SELECT o.id::text FROM customer_orders o
		JOIN order_tax_snapshots s ON s.order_id=o.id AND s.is_synthetic_qa
		WHERE o.customer_user_id=$1 AND o.payment_method='cash_on_delivery'
		AND o.payment_status='not_collected' AND o.status='cancelled' LIMIT 1`, order.Owner); err != nil {
		t.Fatalf("synthetic uncollected order missing: %v", err)
	}
	uncollected, err := svc.loadOrder(context.Background(), uncollectedID, order.Owner, false)
	if err != nil || uncollected.PaymentSummary == nil || uncollected.PaymentSummary.CustomerStatus == "cash_collected" || uncollected.PaymentSummary.CustomerStatus == "paid" {
		t.Fatalf("uncollected order was not kept conservative: %#v, %v", uncollected, err)
	}
	list := httptest.NewRecorder()
	svc.ListOrders(list, httptest.NewRequest(http.MethodGet, "/", nil), order.Owner)
	if list.Code != http.StatusOK || !strings.Contains(list.Body.String(), order.ID) || !strings.Contains(list.Body.String(), "cash_collected") {
		t.Fatalf("owner order list response: HTTP %d %s", list.Code, list.Body.String())
	}
	for _, query := range []string{
		`SELECT id FROM public.cod_collections LIMIT 1`,
		`SELECT source_collection_id FROM public.customer_cod_payment_projection LIMIT 1`,
	} {
		if _, err := app.Exec(query); err == nil {
			t.Fatalf("restricted login unexpectedly read protected evidence: %s", query)
		} else {
			var denied *pgconn.PgError
			if !errors.As(err, &denied) || denied.Code != "42501" {
				t.Fatalf("expected permission denial, got: %v", err)
			}
		}
	}
}

// Run against an isolated database after the synthetic UPI settlement fixture.
func TestPaymentSummaryFreshVerifiedUPIPostGIS(t *testing.T) {
	dsn := os.Getenv("TEST_DATABASE_DSN")
	if dsn == "" {
		t.Skip("requires an isolated synthetic UPI lifecycle fixture")
	}
	db, err := database.Open(dsn, 2, 1, time.Minute)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	var order struct {
		ID    string `db:"id"`
		Owner string `db:"owner"`
		Due   int64  `db:"due"`
	}
	if err := db.Get(&order, `SELECT o.id::text id,o.customer_user_id::text owner,round(o.grand_total*100)::bigint due
		FROM customer_orders o JOIN order_tax_snapshots s ON s.order_id=o.id AND s.is_synthetic_qa
		WHERE o.payment_method='upi' AND o.payment_status='paid'
		AND EXISTS (SELECT 1 FROM payment_intents i JOIN payment_attempts a ON a.payment_intent_id=i.id
			JOIN payment_provider_events e ON e.payment_attempt_id=a.id
			JOIN financial_journals j ON j.id=e.financial_journal_id
			WHERE i.order_id=o.id AND i.status='paid' AND a.status='succeeded'
			AND e.processing_state='processed' AND j.status='posted')
		ORDER BY o.created_at DESC LIMIT 1`); err != nil {
		t.Fatalf("fresh verified synthetic UPI order missing: %v", err)
	}
	orders := []orderResponse{{ID: order.ID, PaymentMethod: "upi"}}
	if err := NewService(db).populatePaymentSummaries(context.Background(), orders, order.Owner); err != nil {
		t.Fatal(err)
	}
	summary := orders[0].PaymentSummary
	if summary == nil || summary.CustomerStatus != "paid" || summary.AmountCollectedMinor == nil || *summary.AmountCollectedMinor != order.Due || summary.OutstandingMinor == nil || *summary.OutstandingMinor != 0 {
		t.Fatalf("verified UPI payment summary: %#v", summary)
	}
}

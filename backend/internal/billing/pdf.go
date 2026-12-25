package billing

import (
	"bytes"
	"context"
	"crypto/sha256"
	_ "embed"
	"encoding/hex"
	"fmt"
	"image/jpeg"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/minio/minio-go/v7"
	"github.com/minio/minio-go/v7/pkg/credentials"
)

//go:embed assets/odsaathi_wordmark.jpg
var odsaathiWordmarkJPEG []byte

func escapePDFText(s string) string {
	s = strings.ReplaceAll(s, `\`, `\\`)
	s = strings.ReplaceAll(s, `(`, `\(`)
	s = strings.ReplaceAll(s, `)`, `\)`)
	return s
}

func formatAmountWords(minor int64) string {
	rupees := minor / 100
	paise := minor % 100
	if paise == 0 {
		return fmt.Sprintf("Rupees %d only", rupees)
	}
	return fmt.Sprintf("Rupees %d and %d paise only", rupees, paise)
}

// BuildInvoicePDF renders a valid, polished single-page A4 PDF 1.4 invoice with zero external dependencies.
func BuildInvoicePDF(doc BillingDocument, lines []BillingDocumentLine) ([]byte, string) {
	var c bytes.Buffer
	drawText := func(font string, size float64, x, y float64, r, g, b float64, txt string) {
		c.WriteString(fmt.Sprintf("BT /%s %.1f Tf %.3f %.3f %.3f rg 1 0 0 1 %.1f %.1f Tm (%s) Tj ET\n",
			font, size, r, g, b, x, y, escapePDFText(txt)))
	}
	drawRect := func(x, y, w, h, r, g, b float64) {
		c.WriteString(fmt.Sprintf("%.3f %.3f %.3f rg %.1f %.1f %.1f %.1f re f\n", r, g, b, x, y, w, h))
	}
	drawLine := func(x1, y1, x2, y2, r, g, b float64) {
		c.WriteString(fmt.Sprintf("%.3f %.3f %.3f RG 0.6 w %.1f %.1f m %.1f %.1f l S\n", r, g, b, x1, y1, x2, y2))
	}
	trunc := func(s string, max int) string {
		if len(s) <= max {
			return s
		}
		return s[:max-3] + "..."
	}

	y := 804.0
	if doc.IsSyntheticQA {
		drawRect(40, y-16, 515, 18, 0.99, 0.94, 0.78)
		drawText("F2", 8.5, 48, y-10, 0.57, 0.25, 0.05, "TEST / NOT A TAX INVOICE (SYNTHETIC QA DOCUMENT)")
		y -= 24
	}

	// Centered OdSaathi Wordmark Image (no 'A' icon)
	imgW, imgH := 130.0, 68.0
	imgX := (595.0 - imgW) / 2.0
	imgY := y - 56.0
	c.WriteString(fmt.Sprintf("q %.1f 0 0 %.1f %.1f %.1f cm /Im1 Do Q\n", imgW, imgH, imgX, imgY))
	y -= 52
	drawText("F1", 8.5, 238, y, 0.35, 0.40, 0.47, "Everything You Need, Locally.")
	y -= 11
	drawText("F1", 8.5, 248, y, 0.35, 0.40, 0.47, "E-Commerce & Services")
	y -= 8
	drawLine(40, y, 555, y, 0.000, 0.302, 0.322)
	y -= 14

	drawText("F2", 10, 236, y, 0.09, 0.13, 0.20, "ORDER BILL SUMMARY")
	y -= 13
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, trunc(doc.SupplierAddress, 85))
	y -= 11
	platGSTIN := doc.PlatformGSTIN
	if platGSTIN == "" {
		platGSTIN = doc.SupplierGSTIN
	}
	if platGSTIN == "" {
		platGSTIN = "21CUPPK8387K1ZW"
	}
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, fmt.Sprintf("GSTIN: %s", platGSTIN))
	y -= 11
	platFSSAI := doc.PlatformFSSAI
	if platFSSAI == "" {
		platFSSAI = "[Approved licence number]"
	}
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, fmt.Sprintf("Central FSSAI No.: %s", platFSSAI))
	y -= 11
	drawLine(40, y, 555, y, 0.85, 0.88, 0.88)
	y -= 13

	// Merchant details (left) & Customer details (right)
	sectionY := y
	drawText("F2", 9, 40, sectionY, 0.09, 0.13, 0.20, "Merchant details")
	drawText("F2", 9, 310, sectionY, 0.09, 0.13, 0.20, "Customer details")
	leftY := sectionY - 12
	rightY := sectionY - 12

	merchantName := doc.MerchantName
	if merchantName == "" {
		merchantName = doc.SupplierLegalName
	}
	drawText("F1", 8.5, 40, leftY, 0.20, 0.25, 0.33, trunc(merchantName, 44))
	leftY -= 11
	if doc.MerchantGSTIN != "" {
		drawText("F1", 8.5, 40, leftY, 0.28, 0.33, 0.40, fmt.Sprintf("Merchant GSTIN: %s", doc.MerchantGSTIN))
		leftY -= 11
	}
	if doc.MerchantFSSAI != "" {
		drawText("F1", 8.5, 40, leftY, 0.28, 0.33, 0.40, fmt.Sprintf("Merchant FSSAI No.: %s", doc.MerchantFSSAI))
		leftY -= 11
	}

	custName := strings.TrimSpace(doc.RecipientName)
	if custName == "" {
		custName = "Customer"
	}
	drawText("F1", 8.5, 310, rightY, 0.20, 0.25, 0.33, trunc("Name: "+custName, 44))
	rightY -= 11
	if strings.TrimSpace(doc.RecipientPhone) != "" {
		drawText("F1", 8.5, 310, rightY, 0.28, 0.33, 0.40, trunc("Contact: "+doc.RecipientPhone, 44))
		rightY -= 11
	}
	custAddr := strings.TrimSpace(doc.RecipientAddress)
	if custAddr != "" {
		for _, line := range wrapText("Address: "+custAddr, 48) {
			drawText("F1", 8.5, 310, rightY, 0.28, 0.33, 0.40, line)
			rightY -= 11
		}
	}

	if rightY < leftY {
		y = rightY
	} else {
		y = leftY
	}
	drawLine(40, y, 555, y, 0.85, 0.88, 0.88)
	y -= 13

	// Order No / Order date / Place of supply
	orderRef := doc.OrderReferenceCode
	if orderRef == "" {
		orderRef = doc.DocumentNumber
	}
	orderDate := strings.TrimSpace(doc.OrderDate)
	if orderDate == "" {
		orderDate = trunc(doc.IssuedAt, 10)
	}
	drawText("F1", 8.5, 40, y, 0.35, 0.40, 0.47, "Order No.")
	drawText("F1", 8.5, 455, y, 0.09, 0.13, 0.20, trunc(orderRef, 22))
	y -= 12
	drawText("F1", 8.5, 40, y, 0.35, 0.40, 0.47, "Order date")
	drawText("F1", 8.5, 455, y, 0.09, 0.13, 0.20, trunc(orderDate, 22))
	y -= 12
	drawText("F1", 8.5, 40, y, 0.35, 0.40, 0.47, "Place of supply")
	drawText("F1", 8.5, 455, y, 0.09, 0.13, 0.20, fmt.Sprintf("State (%s)", doc.PlaceOfSupplyState))
	y -= 10
	drawLine(40, y, 555, y, 0.85, 0.88, 0.88)
	y -= 14

	// Item | HSN/SAC | Qty | Rate | Amount Table Header
	drawText("F2", 8.5, 40, y, 0.09, 0.13, 0.20, "Item")
	drawText("F2", 8.5, 245, y, 0.09, 0.13, 0.20, "HSN/SAC")
	drawText("F2", 8.5, 330, y, 0.09, 0.13, 0.20, "Qty")
	drawText("F2", 8.5, 405, y, 0.09, 0.13, 0.20, "Rate")
	drawText("F2", 8.5, 495, y, 0.09, 0.13, 0.20, "Amount")
	y -= 6
	drawLine(40, y, 555, y, 0.85, 0.88, 0.88)
	y -= 12

	for _, l := range lines {
		if y < 290 {
			break
		}
		drawText("F1", 8.5, 40, y, 0.09, 0.13, 0.20, trunc(l.Description, 34))
		drawText("F1", 8.5, 245, y, 0.28, 0.33, 0.40, l.HSNSACCode)
		drawText("F1", 8.5, 333, y, 0.09, 0.13, 0.20, fmt.Sprintf("%d", l.Quantity))
		drawText("F1", 8.5, 405, y, 0.09, 0.13, 0.20, fmt.Sprintf("%.2f", float64(l.UnitPriceMinor)/100.0))
		drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("%.2f", float64(l.LineTotalMinor)/100.0))
		y -= 13
	}

	// Order charges section
	itemSubtotal := doc.ItemGrossMinor
	if itemSubtotal == 0 {
		itemSubtotal = doc.GrandTotalMinor
	}
	feeTax := doc.DeliveryTaxMinor + doc.PlatformFeeTaxMinor
	totalTaxable := doc.SnapTaxableTotalMinor
	if totalTaxable == 0 {
		totalTaxable = doc.TaxableTotalMinor
	}
	totalTaxableWithFees := totalTaxable + doc.DeliveryFeeMinor + doc.PlatformFeeMinor
	cgstTotal := doc.SnapCGSTMinor
	sgstTotal := doc.SnapSGSTMinor
	gstTotal := doc.SnapTotalTaxMinor
	grandTotal := doc.SnapGrandTotalMinor
	if grandTotal == 0 {
		cgstTotal = doc.CGSTMinor
		sgstTotal = doc.SGSTMinor
		gstTotal = doc.TotalTaxMinor
		grandTotal = doc.GrandTotalMinor
	}
	if doc.SnapIGSTMinor == 0 && doc.IGSTMinor == 0 && (cgstTotal+sgstTotal) > 0 {
		combined := cgstTotal + sgstTotal
		cgstTotal = combined / 2
		sgstTotal = combined - cgstTotal
	}
	itemTax := gstTotal - feeTax
	if itemTax < 0 {
		itemTax = 0
	}

	y -= 4
	drawText("F2", 9, 40, y, 0.09, 0.13, 0.20, "Order charges")
	y -= 13
	subLabel := "Item subtotal (GST inclusive)"
	if doc.PricingMethod == "exclusive" {
		subLabel = "Item subtotal (GST exclusive)"
	}
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, subLabel)
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(itemSubtotal)/100.0))
	y -= 12
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, "Discount")
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(doc.MerchantDiscountMinor)/100.0))
	y -= 12
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, "Delivery charges")
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(doc.DeliveryFeeMinor)/100.0))
	y -= 12
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, "Platform charges")
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(doc.PlatformFeeMinor)/100.0))
	y -= 12
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, "GST on additional charges")
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(feeTax)/100.0))
	y -= 8
	drawLine(40, y, 555, y, 0.85, 0.88, 0.88)
	y -= 14

	// GST summary section
	drawText("F2", 9, 40, y, 0.09, 0.13, 0.20, "GST summary")
	y -= 13
	drawText("F2", 8.5, 40, y, 0.28, 0.33, 0.40, "Description")
	drawText("F2", 8.5, 290, y, 0.28, 0.33, 0.40, "Rate")
	drawText("F2", 8.5, 395, y, 0.28, 0.33, 0.40, "Taxable")
	drawText("F2", 8.5, 495, y, 0.28, 0.33, 0.40, "GST")
	y -= 6
	drawLine(40, y, 555, y, 0.85, 0.88, 0.88)
	y -= 12
	drawText("F1", 8.5, 40, y, 0.09, 0.13, 0.20, "Items / Food")
	drawText("F1", 8.5, 290, y, 0.09, 0.13, 0.20, "5%")
	drawText("F1", 8.5, 395, y, 0.09, 0.13, 0.20, fmt.Sprintf("%.2f", float64(totalTaxable)/100.0))
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("%.2f", float64(itemTax)/100.0))
	y -= 12
	if doc.DeliveryFeeMinor > 0 {
		drawText("F1", 8.5, 40, y, 0.09, 0.13, 0.20, "Delivery")
		drawText("F1", 8.5, 290, y, 0.09, 0.13, 0.20, "18%")
		drawText("F1", 8.5, 395, y, 0.09, 0.13, 0.20, fmt.Sprintf("%.2f", float64(doc.DeliveryFeeMinor)/100.0))
		drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("%.2f", float64(doc.DeliveryTaxMinor)/100.0))
		y -= 12
	}
	if doc.PlatformFeeMinor > 0 {
		drawText("F1", 8.5, 40, y, 0.09, 0.13, 0.20, "Platform")
		drawText("F1", 8.5, 290, y, 0.09, 0.13, 0.20, "18%")
		drawText("F1", 8.5, 395, y, 0.09, 0.13, 0.20, fmt.Sprintf("%.2f", float64(doc.PlatformFeeMinor)/100.0))
		drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("%.2f", float64(doc.PlatformFeeTaxMinor)/100.0))
		y -= 12
	}
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, "Total taxable value")
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(totalTaxableWithFees)/100.0))
	y -= 12
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, "Total CGST")
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(cgstTotal)/100.0))
	y -= 12
	drawText("F1", 8.5, 40, y, 0.28, 0.33, 0.40, "Total SGST")
	drawText("F1", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(sgstTotal)/100.0))
	y -= 12
	drawText("F2", 8.5, 40, y, 0.09, 0.13, 0.20, "Total GST")
	drawText("F2", 8.5, 495, y, 0.09, 0.13, 0.20, fmt.Sprintf("Rs. %.2f", float64(gstTotal)/100.0))
	y -= 12

	// Grand total bar
	drawRect(40, y-24, 515, 26, 0.000, 0.302, 0.322)
	drawText("F2", 11, 52, y-15, 1, 1, 1, "Grand total")
	drawText("F2", 13, 475, y-15, 1, 1, 1, fmt.Sprintf("Rs. %.2f", float64(grandTotal)/100.0))
	y -= 36

	drawText("F1", 8, 40, y, 0.35, 0.40, 0.47, fmt.Sprintf("Amount in words: %s", formatAmountWords(grandTotal)))
	y -= 12
	pm := strings.ToUpper(strings.ReplaceAll(doc.PaymentMethod, "_", " "))
	if pm == "" {
		pm = "UPI / COD"
	}
	drawText("F1", 8, 40, y, 0.35, 0.40, 0.47, "Payment method")
	drawText("F1", 8, 475, y, 0.09, 0.13, 0.20, trunc(pm, 20))

	drawLine(40, 56, 555, 56, 0.85, 0.88, 0.88)
	drawText("F2", 8.5, 225, 42, 0.000, 0.302, 0.322, "Thank you for shopping locally!")
	drawText("F1", 7.5, 252, 30, 0.45, 0.50, 0.55, "odsaathi.com")

	pxW, pxH := 480, 250
	if cfg, err := jpeg.DecodeConfig(bytes.NewReader(odsaathiWordmarkJPEG)); err == nil {
		pxW, pxH = cfg.Width, cfg.Height
	}
	var imgObj bytes.Buffer
	imgObj.WriteString(fmt.Sprintf(
		"7 0 obj\n<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length %d >>\nstream\n",
		pxW, pxH, len(odsaathiWordmarkJPEG),
	))
	imgObj.Write(odsaathiWordmarkJPEG)
	imgObj.WriteString("\nendstream\nendobj\n")

	stream := c.String()
	objects := []string{
		"1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n",
		"2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n",
		"3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R /F2 6 0 R >> /XObject << /Im1 7 0 R >> >> >>\nendobj\n",
		fmt.Sprintf("4 0 obj\n<< /Length %d >>\nstream\n%sendstream\nendobj\n", len(stream), stream),
		"5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n",
		"6 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n",
		imgObj.String(),
	}

	var out bytes.Buffer
	out.WriteString("%PDF-1.4\n")
	offsets := make([]int, len(objects)+1)
	for i, obj := range objects {
		offsets[i+1] = out.Len()
		out.WriteString(obj)
	}
	xrefOffset := out.Len()
	out.WriteString(fmt.Sprintf("xref\n0 %d\n0000000000 65535 f \n", len(objects)+1))
	for i := 1; i <= len(objects); i++ {
		out.WriteString(fmt.Sprintf("%010d 00000 n \n", offsets[i]))
	}
	out.WriteString(fmt.Sprintf("trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n", len(objects)+1, xrefOffset))

	raw := out.Bytes()
	sum := sha256.Sum256(raw)
	return raw, hex.EncodeToString(sum[:])
}

func billingMinIOClient() (*minio.Client, string, bool, error) {
	endpoint := strings.TrimSpace(os.Getenv("MINIO_ENDPOINT"))
	if endpoint == "" {
		endpoint = strings.TrimSpace(os.Getenv("S3_ENDPOINT"))
		endpoint = strings.TrimPrefix(endpoint, "https://")
		endpoint = strings.TrimPrefix(endpoint, "http://")
	}
	accessKey := strings.TrimSpace(os.Getenv("MINIO_ACCESS_KEY"))
	if accessKey == "" {
		accessKey = strings.TrimSpace(os.Getenv("S3_ACCESS_KEY"))
	}
	secretKey := strings.TrimSpace(os.Getenv("MINIO_SECRET_KEY"))
	if secretKey == "" {
		secretKey = strings.TrimSpace(os.Getenv("S3_SECRET_KEY"))
	}
	if endpoint == "" || accessKey == "" || secretKey == "" {
		return nil, "", false, nil
	}
	useSSL := strings.EqualFold(strings.TrimSpace(os.Getenv("MINIO_USE_SSL")), "true")
	bucket := strings.TrimSpace(os.Getenv("MINIO_BILLING_BUCKET"))
	if bucket == "" {
		bucket = strings.TrimSpace(os.Getenv("S3_PRIVATE_BUCKET"))
	}
	if bucket == "" {
		bucket = "odsaathi-private-billing"
	}
	client, err := minio.New(endpoint, &minio.Options{
		Creds:  credentials.NewStaticV4(accessKey, secretKey, ""),
		Secure: useSSL,
	})
	return client, bucket, true, err
}

// storePrivatePDF persists generated PDF bytes in private MinIO storage (or isolated local test dir) and returns its object key.
func storePrivatePDF(docID string, pdfBytes []byte) (string, error) {
	objectKey := fmt.Sprintf("private/billing/%s.pdf", docID)
	if client, bucket, configured, err := billingMinIOClient(); configured {
		if err != nil {
			return "", err
		}
		ctx := context.Background()
		exists, err := client.BucketExists(ctx, bucket)
		if err != nil {
			return "", err
		}
		if !exists {
			if err := client.MakeBucket(ctx, bucket, minio.MakeBucketOptions{}); err != nil {
				return "", err
			}
		}
		_, err = client.PutObject(ctx, bucket, objectKey, bytes.NewReader(pdfBytes), int64(len(pdfBytes)), minio.PutObjectOptions{
			ContentType: "application/pdf",
		})
		if err != nil {
			return "", err
		}
		return objectKey, nil
	}
	env := strings.ToLower(strings.TrimSpace(os.Getenv("APP_ENV")))
	if env == "" {
		env = strings.ToLower(strings.TrimSpace(os.Getenv("ENV")))
	}
	if env == "production" || env == "staging" {
		return "", fmt.Errorf("MINIO_REQUIRED: private MinIO configuration is mandatory in %s (local fallback prohibited)", env)
	}
	if !testing.Testing() && env != "test" && env != "development" && os.Getenv("BILLING_ALLOW_LOCAL_STORAGE_FOR_TEST") != "1" {
		return "", fmt.Errorf("MINIO_REQUIRED: private MinIO configuration is mandatory outside isolated dev/test")
	}
	baseDir := os.Getenv("BILLING_PRIVATE_STORAGE_DIR")
	if baseDir == "" {
		baseDir = filepath.Join(os.TempDir(), "odsaathi-private-billing")
	}
	if err := os.MkdirAll(baseDir, 0o700); err != nil {
		return "", err
	}
	fullPath := filepath.Join(baseDir, docID+".pdf")
	if err := os.WriteFile(fullPath, pdfBytes, 0o600); err != nil {
		return "", err
	}
	return objectKey, nil
}

func readPrivatePDF(docID string) ([]byte, error) {
	objectKey := fmt.Sprintf("private/billing/%s.pdf", docID)
	if client, bucket, configured, err := billingMinIOClient(); configured {
		if err != nil {
			return nil, err
		}
		obj, err := client.GetObject(context.Background(), bucket, objectKey, minio.GetObjectOptions{})
		if err != nil {
			return nil, err
		}
		defer obj.Close()
		return io.ReadAll(obj)
	}
	env := strings.ToLower(strings.TrimSpace(os.Getenv("APP_ENV")))
	if env == "" {
		env = strings.ToLower(strings.TrimSpace(os.Getenv("ENV")))
	}
	if env == "production" || env == "staging" {
		return nil, fmt.Errorf("MINIO_REQUIRED: private MinIO configuration is mandatory in %s (local fallback prohibited)", env)
	}
	if !testing.Testing() && env != "test" && env != "development" && os.Getenv("BILLING_ALLOW_LOCAL_STORAGE_FOR_TEST") != "1" {
		return nil, fmt.Errorf("MINIO_REQUIRED: private MinIO configuration is mandatory outside isolated dev/test")
	}
	baseDir := os.Getenv("BILLING_PRIVATE_STORAGE_DIR")
	if baseDir == "" {
		baseDir = filepath.Join(os.TempDir(), "odsaathi-private-billing")
	}
	return os.ReadFile(filepath.Join(baseDir, docID+".pdf"))
}

func wrapText(s string, maxLen int) []string {
	words := strings.Fields(s)
	if len(words) == 0 {
		return nil
	}
	var lines []string
	cur := words[0]
	for _, w := range words[1:] {
		if len(cur)+1+len(w) <= maxLen {
			cur += " " + w
		} else {
			lines = append(lines, cur)
			cur = w
		}
	}
	lines = append(lines, cur)
	return lines
}

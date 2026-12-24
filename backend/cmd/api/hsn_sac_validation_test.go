package main

import "testing"

func TestNormalizeTaxCodeShapes(t *testing.T) {
	// HSN: 4-8 digits.
	if v, ok := normalizeTaxCode(ptr("1514"), 4, 8); !ok || v == nil || *v != "1514" {
		t.Fatalf("valid HSN rejected: %v %v", v, ok)
	}
	if _, ok := normalizeTaxCode(ptr("151411"), 4, 8); !ok {
		t.Fatal("6-digit HSN must pass")
	}
	if _, ok := normalizeTaxCode(ptr("123"), 4, 8); ok {
		t.Fatal("3-digit HSN must fail")
	}
	if _, ok := normalizeTaxCode(ptr("123456789"), 4, 8); ok {
		t.Fatal("9-digit HSN must fail")
	}
	if _, ok := normalizeTaxCode(ptr("12AB"), 4, 8); ok {
		t.Fatal("alpha HSN must fail")
	}
	// SAC: exactly 6 digits.
	if _, ok := normalizeTaxCode(ptr("996331"), 6, 6); !ok {
		t.Fatal("valid SAC rejected")
	}
	if _, ok := normalizeTaxCode(ptr("99633"), 6, 6); ok {
		t.Fatal("5-digit SAC must fail")
	}
	// Empty/whitespace clears to nil (valid); nil input passes through.
	if v, ok := normalizeTaxCode(ptr("  "), 4, 8); !ok || v != nil {
		t.Fatalf("blank must normalize to nil, got %v %v", v, ok)
	}
	if v, ok := normalizeTaxCode(nil, 4, 8); !ok || v != nil {
		t.Fatalf("nil must pass through, got %v %v", v, ok)
	}
	// Surrounding whitespace trimmed.
	if v, ok := normalizeTaxCode(ptr(" 1514 "), 4, 8); !ok || *v != "1514" {
		t.Fatalf("trim failed: %v %v", v, ok)
	}
}

func ptr(s string) *string { return &s }

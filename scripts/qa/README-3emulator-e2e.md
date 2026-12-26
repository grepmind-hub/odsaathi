# OdSaathi 3-Emulator End-to-End UI Automation Guide

This guide explains how to run the automated 3-emulator end-to-end order flow pipeline ([e2e_3emulator_pipeline.py](e2e_3emulator_pipeline.py)) across **Customer**, **Merchant**, and **Rider** Android emulators and generate an HTML, Markdown, and JSON pass/fail report.

## 1. Prerequisites

- **Python 3.10+** installed and on `PATH` (`python --version`)
- **ADB** (`adb devices`) with 3 connected Android emulators running `com.odsaathi.app.dev`:
  - `emulator-5554` — signed in as **Merchant**
  - `emulator-5556` — signed in as **Customer** (with a serviceable delivery address such as PIN `754023`)
  - `emulator-5558` — signed in as **Rider** (verified/approved rider, Online)
- Backend stack (`odsaathi-api`, `odsaathi-postgres`, `odsaathi-minio`) running and healthy.

Verify connected emulators:

```powershell
adb devices
```

## 2. Features Validated (`F1` – `F8`)

| Step | Feature | Role |
|---|---|---|
| `F1` | Storefront browsing, Veg/Non-Veg dietary symbols & Add to Cart | Customer |
| `F2` | Cart review, statutory tax quote & COD order placement | Customer |
| `F3` | Accept order, `Start preparation` & `Mark ready for pickup` | Merchant |
| `F4` | Accept delivery offer, `Arrived at pickup` & `I am at the partner` | Rider |
| `F5` | Issue 8-digit pickup code (Merchant) & `Verify partner handover` (Rider) | Merchant + Rider |
| `F6` | `Show delivery verification code` (Customer), 8-digit verify & `Confirm QA collection` (Rider) | Customer + Rider |
| `F7` | Open `Orders -> History -> View Bill -> View` & verify official statutory PDF invoice loads | Customer |
| `F8` | Light & Dark mode UI rendering check | Customer |

## 3. How to Run

### Full End-to-End Run (`F1` through `F8`)

From `D:\odsaathi-code`:

```powershell
python -u scripts\qa\e2e_3emulator_pipeline.py --report-dir artifacts\e2e-report
```

### Resume From a Specific Step (`--from-step`)

To resume from a later step (for example `F5` or `F6`) without placing a new order:

```powershell
python -u scripts\qa\e2e_3emulator_pipeline.py --from-step F5 --report-dir artifacts\e2e-report
```

### Custom Emulator Serials

If your emulators use different ADB serial IDs:

```powershell
python -u scripts\qa\e2e_3emulator_pipeline.py `
  --merchant emulator-5554 `
  --customer emulator-5556 `
  --rider emulator-5558 `
  --report-dir artifacts\e2e-report
```

## 4. Output Reports

After the run finishes, open the generated reports in the `--report-dir` folder:

- `report.html` — Visual pass/fail dashboard with timings and clickable per-step screenshots
- `report.md` — Markdown summary table
- `report.json` — Machine-readable results for CI/CD pipelines
- `screenshots/` — PNG captures at every pass/fail checkpoint

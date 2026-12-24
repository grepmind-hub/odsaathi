# Phase 04 — Mobile and Web Design Migration

## Brand assets and placements

| Asset | Usage |
| --- | --- |
| [Supplied heritage wordmark](../../apps/mobile/assets/odsaathi/heritage_wordmark.png) | Flutter splash and Customer Web header and sign-in. The white field and the artwork from the upload are retained. |
| [Supplied compact wordmark](../../apps/merchant-web/public/odsaathi_wordmark.png) | Merchant Web and Admin Web headers and sign-in. |
| [Generated temple and wheel emblem](../../apps/mobile/assets/odsaathi/brand_mark.png) | Shared Flutter brand badges, Android splash and launcher resources, web favicons, and Customer Web installed-app icons. |
| [Generated Odisha neighborhood illustration](../../apps/mobile/assets/illustrations/odsaathi_neighborhood.jpg) | Mobile onboarding, with the existing local fallback retained. |

The portal surfaces use the existing OdSaathi teal and pearl palette, with a white backing for the supplied marks. The emblem was sized for Android's adaptive icon and the Customer Web manifest declares matching 192 and 512 pixel files. Authentication, availability, checkout, authorization, finance and fulfillment flows continue through their existing entry points. ABASHYAKA remains the registered legal business name.

## Image generation

The built-in ImageGen tool was used for the emblem and illustration. The emblem prompt was:

> Create a square OdSaathi launcher icon derived from the orange emblem at the far left of the first two uploaded logos. Use only the saffron circle, white Odisha temple silhouette with small flag, and simplified saffron Konark wheel in the lower half. Flat, crisp, faithful logo artwork without letters, leaf, wave, extra panel, gradients or shadow. Center in the square with a narrow even transparent margin. The white temple is fully opaque so it reads on teal and dark UI. Deliver a true transparent PNG.

The onboarding prompt was:

> Landscape 4:3 editorial illustration for the onboarding screen of OdSaathi, a local marketplace in Odisha. Depict a welcoming Odisha neighborhood market with a small kirana shop, fruit and vegetable vendor, and a bicycle delivery rider, with greenery and distant low houses. Warm, contemporary dimensional illustration, rounded forms, realistic local details, clear silhouettes at mobile size. Use warm orange #FF8000, deep teal #00545B and leafy accents with a clean pearl background #F3F7F8. Place all important subjects near the center with white space around the edges. No lettering, logos, labels, watermark, or UI.

## Verification

- All three web portals passed TypeScript checks and production builds. Local headless Chromium loaded the sign-in wordmark and favicon on each portal at a 390 pixel viewport without horizontal overflow. Both Customer Web manifest sizes matched the served PNG dimensions.
- Flutter analysis completed with zero errors and 89 warnings or informational findings. All 252 Flutter tests passed.
- The Android development debug APK reported `com.odsaathi.app.dev` with the label `OdSaathi`. Archive inspection found the supplied wordmark, generated emblem and onboarding illustration. Its SHA-256 was `77a581065cac4f0b45aabe3373c55aa9471499d13543d08bc48a50c5d32d7374`.
- The APK was built in isolation. Device installation, signed-in runtime acceptance and deployment were outside this phase's verification.

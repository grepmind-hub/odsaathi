# Phase 08 — UI/UX & Light/Dark Theme Implementation Tracking

Status: **In Progress** (`dev-01-feature`)
Last Updated: 2026-12-25

## 1. Completed UI/UX & Light/Dark Mode Fixes

### Mobile App (`apps/mobile`)
- **Rider Route Map Pill Contrast (`rider_workspace_screen.dart`)**:
  - Updated `PICKUP PARTNER` card `Route Map` pill text/icon color from `AppTheme.emeraldDark` to `context.odsaathi.accentSoft`, matching `CUSTOMER HANDOVER` for crisp contrast in both Light and Dark mode.
- **Secondary Mobile Screens Light & Dark Theme Audit**:
  - `rider_locality_hubs_screen.dart`: Replaced hardcoded light badges/surfaces (`0xFFE6F4F0`, `0xFFF1F5F9`, `0xFFFEF3C7`, `0xFF94A3B8`, `0xFF64748B`, `AppTheme.emeraldDark`, `AppTheme.riderAmberDark`) with `context.odsaathi` semantic tokens (`successSurface`, `success`, `warningSurface`, `warning`, `cardElevated`, `textMuted`, `textSecondary`).
  - `order_shopping_hub_screen.dart`: Updated `_HeroCategoryCard` and `_ActiveOrderHubBanner` gradients/borders to use `context.odsaathi` tokens.
  - `rider_map_screen.dart`: Updated status badge, store icon tile, and `_RouteMapPainter` canvas/grid/road palette to adapt to platform brightness (`isDark`).
  - `service_pro_screen.dart`: Replaced hardcoded light surfaces, dividers, and badges (`Colors.white`, `0xFFF1F5F9`, `0xFFF8FAFC`, `0xFFE2E8F0`, `0xFFE4E7EC`, `AppTheme.brandMint`, `AppTheme.primary`) with `context.odsaathi` tokens.
  - `local_transport_screen.dart` & `transport_driver_workspace_screen.dart`: Audited; `Colors.white` is only used on dark-teal `_kTransportTeal` headers/banners.

### Merchant Web (`apps/merchant-web`) & Admin Web (`apps/admin-web`)
- **Pre-Hydration Theme Script & Toggle**:
  - Added `odsaathi_theme` (`light` | `dark` | `system`) pre-hydration script and `suppressHydrationWarning` in `apps/merchant-web/app/layout.tsx` and `apps/admin-web/app/layout.tsx`.
  - Created `ThemeToggle` component (`components/ThemeToggle.tsx`) in both portals and mounted it in `apps/merchant-web/components/Header.tsx` and `apps/admin-web/components/AdminHeader.tsx`.
- **OdSaathi Dark Palette (`app/globals.css`)**:
  - Added unified `html.dark` token overrides (`#051114` canvas, `#0A1D20` cards, `#0F272B` inputs/elevated surfaces, `#1F4A50` borders, `#EEF7F8` primary text, `#9AC3C7` secondary text).

- **Odia (`ଓଡ଼ିଆ`) & Customer UI/UX Improvements (`dev-01-feature`)**:
  - **Dietary Filters on Food & Search**: Added reusable `DietaryFilterChips` (`Veg`, `Non-Veg`, `Contains Egg`, `Vegan` with `DietaryBadge` icons) in `apps/mobile/lib/core/widgets/dietary_badge.dart`, and wired them into `BusinessDetailScreen`, `HomeCategoryResults` (`food`), `SearchResultsScreen`, and `UniversalSearchScreen`.
  - **Shimmer Skeleton Loaders**: Updated `SkeletonLoader` in `apps/mobile/lib/core/widgets/skeleton_loader.dart` to be Light & Dark mode aware, added `SkeletonCardList` and `SkeletonProductGrid`, and replaced `CircularProgressIndicator` spinners on Food (`home_category_results.dart`), Search (`search_results_screen.dart`), and Orders (`order_history_screen.dart`, `order_tracking_screen.dart`).
  - **Odia (`ଓଡ଼ିଆ`) Coverage**: Added unified `AppStrings` & `resolveAppLocale` (`apps/mobile/lib/core/l10n/app_strings.dart`), localized `DietaryBadge` / `DietaryFilterChips` / `Dietary type`, `Show delivery verification code`, bottom navigation tabs (`main.dart`), `HomeScreen` section headings, `HomeCategoryResults`, `SearchResultsScreen`, `OrderHistoryScreen`, `OrderTrackingScreen`, `MerchantCatalogScreen`, and synced `ProfileScreen` language updates across locale providers.

- **Merchant & Rider UX Improvements (`dev-01-feature`)**:
  - **Audio/Vibration Alerts (`AlertChime`)**: Added `apps/mobile/lib/core/notifications/alert_chime.dart` (`playNewOrderAlert()`, `playNewOfferAlert()`) using `SystemSound.play(SystemSoundType.alert)` + multi-pulse `HapticFeedback`, wired into `MerchantPlatformOrdersScreen` for newly arriving `placed` orders and `RiderDashboardScreen` for newly arriving delivery offers.
  - **Swipe Slider Auto-Reset (`OdSaathiSwipeConfirm`)**: Updated `apps/mobile/lib/core/widgets/swipe_to_confirm.dart` (`FutureOr<void> Function()? onConfirmed` + `finally` reset when `!widget.busy`) so canceling an OTP dialog or encountering a pre-request failure automatically resets the thumb to the left.
  - **Accessibility & E2E Test Identifiers (`Semantics(identifier: ...)`)**: Added deterministic `Semantics(identifier: ...)` keys to bottom-nav tabs (`main.dart`), all 5 `OdSaathiSwipeConfirm` bars (`swipe_arrived_at_pickup`, `swipe_at_pickup`, `swipe_verify_pickup`, `swipe_start_delivery`, `swipe_confirm_delivery`), Merchant order CTAs (`btn_merchant_accept_order`, `btn_merchant_reject_order`, `btn_merchant_start_prep`, `btn_merchant_ready_pickup`, `btn_merchant_issue_pickup_code`, `btn_merchant_confirm_issue_code`), Rider offer CTAs (`btn_rider_accept_offer`, `btn_rider_decline_offer`), and Customer delivery code CTA (`btn_customer_show_delivery_code`).

## 2. Remaining / Planned UI/UX Roadmap
- **External Provider Integrations (Deferred until credentials arrive)**:
  - Razorpay payment gateway credentials & webhook secrets.
  - Fast2SMS DLT sender ID, message ID, and variable mapping.
- **Future UX Polish Backlog**:
  - Live Rider GPS tracking & WebSocket/SSE map pin updates.
  - Dedicated Razorpay checkout modal in Customer Web & Mobile once keys are provisioned.
  - Full Tailwind `dark:` class migration on individual Merchant/Admin sub-components for finer-grained badge/status styling.

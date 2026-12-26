import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/healthcare_strings.dart';
import 'package:odsaathi_mobile/core/providers/app_provider.dart';

/// Optional global locale override for guests or instant UI testing.
final appLocaleOverrideProvider = StateProvider<String?>((ref) => null);

/// Resolves the active app locale (`'en'` or `'or'`).
///
/// Priority:
/// 1. Explicit [appLocaleOverrideProvider] if set
/// 2. Signed-in user's [preferredLanguage] from `/me`
/// 3. [healthcareLocaleProvider] fallback
String resolveAppLocale(WidgetRef ref) {
  final override = ref.watch(appLocaleOverrideProvider);
  if (override != null && override.isNotEmpty) return override;
  final userLang = ref.watch(currentUserProvider)?.preferredLanguage;
  if (userLang != null && userLang.isNotEmpty) {
    return userLang;
  }
  return ref.watch(healthcareLocaleProvider);
}

/// Sets the active app locale (`'en'` or `'or'`) immediately across all
/// localization providers.
void setAppLocale(WidgetRef ref, String locale) {
  final normalized = locale == 'or' ? 'or' : 'en';
  ref.read(appLocaleOverrideProvider.notifier).state = normalized;
  ref.read(healthcareLocaleProvider.notifier).state = normalized;
}

/// Lightweight bilingual helper supporting English (`en`) and Odia (`or`).
class AppStrings {
  const AppStrings._();

  static String tr(String locale, String en, String or) {
    return locale == 'or' ? or : en;
  }
}

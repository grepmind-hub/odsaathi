import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/providers/app_provider.dart';
import 'package:odsaathi_mobile/core/screens/admin_approvals_tab.dart';
import 'package:odsaathi_mobile/core/screens/admin_claims_tab.dart';
import 'package:odsaathi_mobile/core/screens/admin_moderation_tab.dart';
import 'package:odsaathi_mobile/core/screens/admin_ops_audit_tab.dart';
import 'package:odsaathi_mobile/core/screens/admin_overview_tab.dart';
import 'package:odsaathi_mobile/core/screens/onboarding_screen.dart';
import 'package:odsaathi_mobile/core/screens/profile_screen.dart';
import 'package:odsaathi_mobile/core/screens/role_selection_screen.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';
import 'package:odsaathi_mobile/core/widgets/fluid_wave_painter.dart';
import 'package:odsaathi_mobile/core/widgets/odsaathi_wave_header.dart';

/// Platform Administrator Portal screen featuring Overview, Business Approvals,
/// Ownership Claims, Offer/Report Moderation, and Delivery Ops & Audit Logs.
class AdminPortalScreen extends ConsumerStatefulWidget {
  const AdminPortalScreen({super.key});

  @override
  ConsumerState<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends ConsumerState<AdminPortalScreen> {
  int _index = 0;

  void _confirmLogout(BuildContext context, String locale) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.tr(locale, 'Log out', 'ଲଗ୍ ଆଉଟ୍')),
        content: Text(
          AppStrings.tr(
            locale,
            'Are you sure you want to log out?',
            'ଆପଣ ନିଶ୍ଚିତ ଭାବେ ଲଗ୍ ଆଉଟ୍ କରିବାକୁ ଚାହୁଁଛନ୍ତି କି?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppStrings.tr(locale, 'Cancel', 'ବାତିଲ୍')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.odsaathi.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final nav = Navigator.of(context, rootNavigator: true);
              Navigator.pop(ctx);
              await ref.read(authProvider.notifier).logout();
              nav.pushAndRemoveUntil(
                MaterialPageRoute<void>(
                  builder: (_) => const OnboardingScreen(),
                ),
                (route) => false,
              );
            },
            child: Text(AppStrings.tr(locale, 'Log out', 'ଲଗ୍ ଆଉଟ୍')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = resolveAppLocale(ref);
    final palette = context.odsaathi;

    return Scaffold(
      backgroundColor: palette.canvas,
      body: Column(
        children: [
          OdSaathiWaveHeader(
            title: AppStrings.tr(
              locale,
              'Admin Control Center',
              'ଆଡମିନ୍ ନିୟନ୍ତ୍ରଣ କେନ୍ଦ୍ର',
            ),
            subtitle: AppStrings.tr(
              locale,
              'ADMIN · Moderation & Operations',
              'ଆଡମିନ୍ · ସମୀକ୍ଷା ଏବଂ ପରିଚାଳନା',
            ),
            variant: FluidWaveVariant.profile,
            actions: [
              OdSaathiWaveActionButton(
                icon: Icons.translate_rounded,
                tooltip: AppStrings.tr(
                  locale,
                  'Switch to Odia',
                  'ଇଂରାଜୀକୁ ବଦଳାନ୍ତୁ',
                ),
                onPressed: () =>
                    setAppLocale(ref, locale == 'or' ? 'en' : 'or'),
              ),
              OdSaathiWaveActionButton(
                icon: Icons.swap_horiz_rounded,
                tooltip: AppStrings.tr(
                  locale,
                  'Switch Portal / Role',
                  'ପୋର୍ଟାଲ୍ / ଭୂମିକା ବଦଳାନ୍ତୁ',
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const RoleSelectionScreen(isSwitching: true),
                    ),
                  );
                },
              ),
              OdSaathiWaveActionButton(
                icon: Icons.person_outline_rounded,
                tooltip: AppStrings.tr(
                  locale,
                  'Admin Profile',
                  'ଆଡମିନ୍ ପ୍ରୋଫାଇଲ୍',
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(
                          title: Text(
                            AppStrings.tr(
                              locale,
                              'Admin Profile',
                              'ଆଡମିନ୍ ପ୍ରୋଫାଇଲ୍',
                            ),
                          ),
                        ),
                        body: const ProfileScreen(),
                      ),
                    ),
                  );
                },
              ),
              OdSaathiWaveActionButton(
                icon: Icons.logout_rounded,
                tooltip: AppStrings.tr(locale, 'Log out', 'ଲଗ୍ ଆଉଟ୍'),
                onPressed: () => _confirmLogout(context, locale),
              ),
            ],
          ),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                AdminOverviewTab(
                  onNavigateTab: (tab) => setState(() => _index = tab),
                ),
                const AdminApprovalsTab(),
                const AdminClaimsTab(),
                const AdminModerationTab(),
                const AdminOpsAuditTab(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        backgroundColor: palette.navBackground,
        indicatorColor: palette.accentSurface,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded, color: palette.accent),
            label: AppStrings.tr(locale, 'Overview', 'ସାରାଂଶ'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront_rounded, color: palette.accent),
            label: AppStrings.tr(locale, 'Approvals', 'ଅନୁମୋଦନ'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.assignment_ind_outlined),
            selectedIcon:
                Icon(Icons.assignment_ind_rounded, color: palette.accent),
            label: AppStrings.tr(locale, 'Claims', 'ଦାବି'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield_rounded, color: palette.accent),
            label: AppStrings.tr(locale, 'Moderate', 'ସମୀକ୍ଷା'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.fact_check_outlined),
            selectedIcon: Icon(Icons.fact_check_rounded, color: palette.accent),
            label: AppStrings.tr(locale, 'Ops & Audit', 'ଅପ୍ସ ଓ ଅଡିଟ୍'),
          ),
        ],
      ),
    );
  }
}

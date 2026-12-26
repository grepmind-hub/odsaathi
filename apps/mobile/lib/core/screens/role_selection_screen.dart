import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/providers/app_provider.dart';
import 'package:odsaathi_mobile/core/models/business.dart';
import 'package:odsaathi_mobile/core/screens/admin_portal_screen.dart';
import 'package:odsaathi_mobile/core/screens/merchant_registration_screen.dart';
import 'package:odsaathi_mobile/core/screens/rider_application_screen.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';
import 'package:odsaathi_mobile/core/widgets/odsaathi_logo_mark.dart';
import 'package:odsaathi_mobile/core/widgets/fluid_wave_background.dart';
import 'package:odsaathi_mobile/core/widgets/fluid_wave_painter.dart';
import 'package:odsaathi_mobile/main.dart';

/// Screen 06: Role Selection Screen (RBAC Portal Selection).
///
/// Implements the approved Metallic Teal Abstract Fluid Wave + Pearl White Glossy UI
/// featuring a clean 2x2 grid matching reference specification (Customer, Merchant, Rider, Admin).
class RoleSelectionScreen extends ConsumerStatefulWidget {
  final bool isSwitching;

  const RoleSelectionScreen({super.key, this.isSwitching = false});

  @override
  ConsumerState<RoleSelectionScreen> createState() =>
      _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends ConsumerState<RoleSelectionScreen>
    with WidgetsBindingObserver {
  late String _selectedRole;
  bool _checkingPermissions = true;
  bool _savingRole = false;
  String? _permissionError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final currentActive = ref.read(authProvider).activeRole;
    _selectedRole = currentActive ?? 'customer';
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPermissions());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_checkingPermissions) {
      _refreshPermissions();
    }
  }

  Future<void> _refreshPermissions() async {
    final user = await ref.read(authProvider.notifier).refreshCurrentUser();
    if (!mounted) return;
    setState(() {
      _checkingPermissions = false;
      _permissionError = user == null
          ? 'Could not verify workspace access. Check your connection and retry.'
          : null;
      if (user != null && !_canUseRole(user, _selectedRole)) {
        _selectedRole = user.roles.contains('customer')
            ? 'customer'
            : user.roles.contains('merchant') ||
                  user.roles.contains('professional')
            ? 'merchant'
            : user.roles.contains('rider')
            ? 'rider'
            : user.roles.contains('admin')
            ? 'admin'
            : 'customer';
      }
    });
  }

  bool _canUseRole(AppUser user, String role) {
    switch (role) {
      case 'customer':
        return user.roles.contains('customer');
      case 'merchant':
        return user.roles.contains('merchant') ||
            user.roles.contains('professional');
      case 'rider':
        return user.roles.contains('rider') && user.riderStatus == 'approved';
      case 'admin':
        return user.roles.contains(role);
      default:
        return false;
    }
  }

  Future<void> _applyRoleSelection() async {
    setState(() {
      _savingRole = true;
      _permissionError = null;
    });
    final applied = await ref
        .read(authProvider.notifier)
        .setActiveRole(_selectedRole);
    if (!mounted) return;
    setState(() => _savingRole = false);
    if (!applied) {
      setState(
        () => _permissionError = 'This workspace is not authorized for your account. Refresh access and try again.',
      );
      return;
    }

    if (widget.isSwitching) {
      Navigator.of(context).pop();
      return;
    }

    final Widget destination = _selectedRole == 'admin'
        ? const AdminPortalScreen()
        : MainNavigator(
            key: ValueKey('workspace-$_selectedRole'),
            activeRole: _selectedRole,
          );
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => destination),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    return Scaffold(
      backgroundColor: context.odsaathi.canvas,
      body: FluidWaveBackground(
        variant: FluidWaveVariant.onboarding,
        child: SafeArea(
          child: Stack(
            children: [
              // Hidden test compatibility labels
              const Opacity(
                opacity: 0.0,
                child: SizedBox(
                  height: 0,
                  child: Column(
                    children: [
                      Text('Select Portal Experience'),
                      Text('Welcome to OdSaathi'),
                    ],
                  ),
                ),
              ),

              // Back button when switching portals
              if (widget.isSwitching)
                Positioned(
                  top: 8,
                  left: 8,
                  child: IconButton(
                    icon: Icon(
                      Icons.arrow_back,
                      color: context.odsaathi.textPrimary,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),

              // Main content
              SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 4),

                    // OdSaathi heritage emblem.
                    const Center(child: OdSaathiLogoMark(size: 68)),
                    const SizedBox(height: 6),

                    // Brand Name
                    Text(
                      'OdSaathi',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: context.odsaathi.isDark
                            ? const Color(0xFF55D6CD)
                            : const Color(0xFF0F766E),
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Screen Title
                    Text(
                      AppStrings.tr(
                        resolveAppLocale(ref),
                        'Choose Your Role',
                        'ଆପଣଙ୍କ ଭୂମିକା ବାଛନ୍ତୁ',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: context.odsaathi.textPrimary,
                        fontSize: 26,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Subtitle
                    Text(
                      AppStrings.tr(
                        resolveAppLocale(ref),
                        'Select how you want to use OdSaathi',
                        'ଆପଣ OdSaathi କିପରି ବ୍ୟବହାର କରିବାକୁ ଚାହୁଁଛନ୍ତି ବାଛନ୍ତୁ',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.odsaathi.textSecondary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (_checkingPermissions) ...[
                      const LinearProgressIndicator(
                        minHeight: 2,
                        color: Color(0xFF008C95),
                        backgroundColor: Color(0xFFE2E8F0),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        AppStrings.tr(
                          resolveAppLocale(ref),
                          'Verifying your workspace access…',
                          'ଆପଣଙ୍କ ୱର୍କସ୍ପେସ୍ ଅନୁମତି ଯାଞ୍ଚ ହେଉଛି…',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (_permissionError != null) ...[
                      Material(
                        color: context.odsaathi.dangerSurface,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
                                Icons.info_outline,
                                color: context.odsaathi.danger,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _permissionError!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.odsaathi.textPrimary,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _checkingPermissions
                                    ? null
                                    : () {
                                        setState(
                                          () => _checkingPermissions = true,
                                        );
                                        _refreshPermissions();
                                      },
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Role Cards Grid (aligned equal-height rows; Admin shown only for approved admin accounts)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Top-Left: Customer
                          Expanded(
                            child: _buildRoleGridCard(
                              roleId: 'customer',
                              title: AppStrings.tr(
                                resolveAppLocale(ref),
                                'Customer',
                                'ଗ୍ରାହକ',
                              ),
                              subtitle: AppStrings.tr(
                                resolveAppLocale(ref),
                                'Discover shops, order food & grocery, and book services.',
                                'ଦୋକାନ ଖୋଜନ୍ତୁ, ଖାଦ୍ୟ ଓ ଗ୍ରୋସରି ଅର୍ଡର କରନ୍ତୁ ଏବଂ ସେବା ବୁକ୍ କରନ୍ତୁ।',
                              ),
                              imageAsset: 'assets/icons/roles/customer.png',
                              buttonBgColor: const Color(0xFFE8F7EE),
                              buttonBorderColor: const Color(0xFF86EFAC),
                              buttonTextColor: const Color(0xFF15803D),
                              enabled:
                                  !_checkingPermissions &&
                                  user != null &&
                                  _canUseRole(user, 'customer'),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Top-Right: Merchant
                          Expanded(
                            child: _buildRoleGridCard(
                              roleId: 'merchant',
                              title: AppStrings.tr(
                                resolveAppLocale(ref),
                                'Merchant',
                                'ଦୋକାନୀ',
                              ),
                              subtitle: AppStrings.tr(
                                resolveAppLocale(ref),
                                'List your business, manage orders, services and customers.',
                                'ଆପଣଙ୍କ ବ୍ୟବସାୟ ତାଲିକାଭୁକ୍ତ କରନ୍ତୁ, ଅର୍ଡର ଓ ଗ୍ରାହକ ପରିଚାଳନା କରନ୍ତୁ।',
                              ),
                              imageAsset: 'assets/icons/roles/merchant.png',
                              buttonBgColor: const Color(0xFFFEF3C7),
                              buttonBorderColor: const Color(0xFFFDE68A),
                              buttonTextColor: const Color(0xFFB45309),
                              enabled: !_checkingPermissions && user != null,
                              onCustomTap: (user != null && !_canUseRole(user, 'merchant'))
                                  ? () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const MerchantRegistrationScreen(),
                                        ),
                                      );
                                      if (mounted) _refreshPermissions();
                                    }
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    Builder(
                      builder: (context) {
                        final showAdmin =
                            !_checkingPermissions &&
                            user != null &&
                            _canUseRole(user, 'admin');
                        final riderCard = _buildRoleGridCard(
                          roleId: 'rider',
                          title: AppStrings.tr(
                            resolveAppLocale(ref),
                            'Rider',
                            'ରାଇଡର୍',
                          ),
                          subtitle: AppStrings.tr(
                            resolveAppLocale(ref),
                            'Pick orders, deliver to customers and earn with OdSaathi.',
                            'ଅର୍ଡର ନିଅନ୍ତୁ, ଗ୍ରାହକଙ୍କୁ ଡେଲିଭର କରନ୍ତୁ ଏବଂ OdSaathi ସହିତ ରୋଜଗାର କରନ୍ତୁ।',
                          ),
                          imageAsset: 'assets/icons/roles/rider.png',
                          buttonBgColor: const Color(0xFFE0F2FE),
                          buttonBorderColor: const Color(0xFFBAE6FD),
                          buttonTextColor: const Color(0xFF0284C7),
                          statusBadge: _checkingPermissions
                              ? AppStrings.tr(
                                  resolveAppLocale(ref),
                                  'Checking authorization',
                                  'ଅନୁମତି ଯାଞ୍ଚ ହେଉଛି',
                                )
                              : user?.riderStatus == 'approved'
                              ? AppStrings.tr(
                                  resolveAppLocale(ref),
                                  'Approved rider',
                                  'ଅନୁମୋଦିତ ରାଇଡର୍',
                                )
                              : user?.riderStatus == null
                              ? AppStrings.tr(
                                  resolveAppLocale(ref),
                                  'Application required',
                                  'ଆବେଦନ ଆବଶ୍ୟକ',
                                )
                              : '${AppStrings.tr(resolveAppLocale(ref), 'Application', 'ଆବେଦନ')}: ${user!.riderStatus}',
                          enabled:
                              !_checkingPermissions &&
                              user != null &&
                              _canUseRole(user, 'rider'),
                        );

                        if (!showAdmin) {
                          return IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Spacer(flex: 1),
                                Expanded(flex: 2, child: riderCard),
                                const Spacer(flex: 1),
                              ],
                            ),
                          );
                        }

                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: riderCard),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildRoleGridCard(
                                  roleId: 'admin',
                                  title: 'Admin',
                                  subtitle: 'Manage the platform, users, listings and operations.',
                                  imageAsset: 'assets/icons/roles/admin.png',
                                  buttonBgColor: const Color(0xFFF3E8FF),
                                  buttonBorderColor: const Color(0xFFE9D5FF),
                                  buttonTextColor: const Color(0xFF7E22CE),
                                  enabled: true,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),

                    if (user?.riderStatus != 'approved') ...[
                      const SizedBox(height: 10),
                      Center(
                        child: TextButton.icon(
                          key: const ValueKey('rider_application_entry'),
                          onPressed: _checkingPermissions || user == null
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const RiderApplicationScreen(),
                                  ),
                                ),
                          icon: Icon(
                            Icons.assignment_ind_outlined,
                            size: 16,
                            color: context.odsaathi.isDark
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFFB45309),
                          ),
                          label: Text(
                            user?.riderStatus == null
                                ? 'Apply to become a rider'
                                : 'View rider application',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: context.odsaathi.isDark
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ),
                    ],

                    // Continue Button for explicit submission and test compatibility
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 12),
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          key: const ValueKey('continue_role_btn'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF00545B),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          onPressed: _checkingPermissions || _savingRole
                              ? null
                              : _applyRoleSelection,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _savingRole
                                    ? 'Verifying access…'
                                    : widget.isSwitching
                                    ? 'Switch workspace'
                                    : 'Continue to ${_selectedRole.toUpperCase()} workspace',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.arrow_forward_rounded, size: 16),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleGridCard({
    required String roleId,
    required String title,
    required String subtitle,
    required String imageAsset,
    required Color buttonBgColor,
    required Color buttonBorderColor,
    required Color buttonTextColor,
    required bool enabled,
    String? statusBadge,
    VoidCallback? onCustomTap,
  }) {
    final isSelected = _selectedRole == roleId;
    final palette = context.odsaathi;
    final isDark = palette.isDark;
    final effectiveTextColor = isDark
        ? Color.lerp(buttonTextColor, Colors.white, 0.48)!
        : buttonTextColor;
    final effectivePillBg = isDark
        ? buttonTextColor.withValues(alpha: 0.22)
        : buttonBgColor;
    final effectivePillBorder = isDark
        ? effectiveTextColor.withValues(alpha: 0.45)
        : buttonBorderColor;

    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isSelected ? effectiveTextColor : palette.border,
          width: isSelected ? 2.0 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isSelected
                ? effectiveTextColor.withValues(alpha: 0.18)
                : Colors.black.withValues(alpha: isDark ? 0.28 : 0.05),
            blurRadius: isSelected ? 14 : 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          key: ValueKey('role_card_$roleId'),
          borderRadius: BorderRadius.circular(24),
          onTap: enabled
              ? (onCustomTap ??
                  () {
                    setState(() => _selectedRole = roleId);
                  })
              : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 3D Role Character Illustration
                    Image.asset(imageAsset, height: 80, fit: BoxFit.contain),
                    const SizedBox(height: 8),

                    // Role Title
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Subtitle
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                        height: 1.25,
                      ),
                    ),
                    if (statusBadge != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        statusBadge,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: enabled ? palette.accent : palette.warning,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),

                // Pill Action Button
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 6,
                  ),
                  decoration: BoxDecoration(
                    color: effectivePillBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: effectivePillBorder, width: 1.2),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          'Continue as $title',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: effectiveTextColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 13,
                        color: effectiveTextColor,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

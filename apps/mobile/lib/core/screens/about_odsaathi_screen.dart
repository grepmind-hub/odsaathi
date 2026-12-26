import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../theme/odsaathi_palette.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/business_profile_provider.dart';
import '../theme/odsaathi_tokens.dart';
import '../widgets/odsaathi_premium_header.dart';
import '../widgets/fluid_wave_painter.dart';
import '../widgets/premium_card.dart';

class AboutOdSaathiLink extends StatelessWidget {
  const AboutOdSaathiLink({super.key});

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: ListTile(
      leading: const Icon(Icons.info_outline),
      textColor: context.odsaathi.textPrimary,
      title: const Text('About OdSaathi'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AboutOdSaathiScreen()),
      ),
    ),
  );
}

class AboutOdSaathiScreen extends ConsumerStatefulWidget {
  const AboutOdSaathiScreen({super.key});

  @override
  ConsumerState<AboutOdSaathiScreen> createState() =>
      _AboutOdSaathiScreenState();
}

class _AboutOdSaathiScreenState extends ConsumerState<AboutOdSaathiScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(businessProfileProvider);
    }
  }

  Future<void> _refresh() async {
    try {
      ref.invalidate(businessProfileProvider);
      await ref.read(businessProfileProvider.future);
    } catch (_) {
      // The provider exposes the failure to the retry view.
    }
  }

  Future<void> _open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // A device may have no handler for this action.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this contact or link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = resolveAppLocale(ref);
    final profile = ref.watch(businessProfileProvider);
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            OdSaathiPremiumHeader(
              variant: FluidWaveVariant.profile,
              title: AppStrings.tr(locale, 'About OdSaathi', 'OdSaathi ବିଷୟରେ'),
              showBack: true,
              onBackTap: () => Navigator.of(context).maybePop(),
            ),
            Padding(
              padding: const EdgeInsets.all(OdSaathiSpacing.screenHorizontal),
              child: profile.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => _notice(
                  locale,
                  AppStrings.tr(
                    locale,
                    'Could not load the business profile.',
                    'ବ୍ୟବସାୟ ପ୍ରୋଫାଇଲ୍ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।',
                  ),
                ),
                data: (value) => value == null
                    ? _notice(
                        locale,
                        AppStrings.tr(
                          locale,
                          'An approved business profile is unavailable.',
                          'ଅନୁମୋଦିତ ବ୍ୟବସାୟ ପ୍ରୋଫାଇଲ୍ ଉପଲବ୍ଧ ନାହିଁ।',
                        ),
                      )
                    : _profileDetails(locale, value),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notice(String locale, String message) => PremiumCard(
    child: Column(
      children: [
        Text(message),
        TextButton(
          onPressed: _refresh,
          child: Text(AppStrings.tr(locale, 'Retry', 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ')),
        ),
      ],
    ),
  );

  Widget _profileDetails(String locale, PublicBusinessProfile profile) {
    final details = profile.details;
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (profile.synthetic)
            Text(
              AppStrings.tr(
                locale,
                'TEST DATA · Synthetic business profile and registrations',
                'ପରୀକ୍ଷଣ ତଥ୍ୟ · ସିନ୍ଥେଟିକ୍ ବ୍ୟବସାୟ ପ୍ରୋଫାଇଲ୍ ଏବଂ ପଞ୍ଜୀକରଣ',
              ),
            ),
          if (details['brand_name'] case final String brand)
            Text(brand, style: Theme.of(context).textTheme.headlineSmall),
          _value(
            AppStrings.tr(locale, 'Trading name', 'ବ୍ୟବସାୟିକ ନାମ'),
            profile.tradeName,
          ),
          _value(
            AppStrings.tr(locale, 'Legal entity', 'ଆଇନଗତ ସଂସ୍ଥା'),
            profile.legalName,
          ),
          _value(
            AppStrings.tr(locale, 'Registered office', 'ପଞ୍ଜୀକୃତ କାର୍ଯ୍ୟାଳୟ'),
            profile.registeredAddress,
          ),
          if (details['corporate_address'] case final String address)
            _value(
              AppStrings.tr(locale, 'Corporate office', 'କର୍ପୋରେଟ୍ କାର୍ଯ୍ୟାଳୟ'),
              address,
            ),
          for (final item in profile.registrations)
            _value(
              PublicBusinessProfile.registrationLabels[item.type]!,
              item.number,
            ),
          for (final entry in {
            'website': AppStrings.tr(locale, 'Website', 'ୱେବସାଇଟ୍'),
            'support_phone': AppStrings.tr(
              locale,
              'Customer support phone',
              'ଗ୍ରାହକ ସହାୟତା ଫୋନ୍',
            ),
            'support_email': AppStrings.tr(
              locale,
              'Customer support email',
              'ଗ୍ରାହକ ସହାୟତା ଇମେଲ୍',
            ),
            'grievance_phone': AppStrings.tr(
              locale,
              'Grievance phone',
              'ଅଭିଯୋଗ ଫୋନ୍',
            ),
            'grievance_email': AppStrings.tr(
              locale,
              'Grievance email',
              'ଅଭିଯୋଗ ଇମେଲ୍',
            ),
            'terms_url': AppStrings.tr(
              locale,
              'Terms and Conditions',
              'ସର୍ତ୍ତାବଳୀ ଏବଂ ନିୟମ',
            ),
            'privacy_url': AppStrings.tr(
              locale,
              'Privacy Policy',
              'ଗୋପନୀୟତା ନୀତି',
            ),
            'refund_policy_url': AppStrings.tr(
              locale,
              'Refund and Cancellation Policy',
              'ରିଫଣ୍ଡ ଏବଂ ବାତିଲ୍ ନୀତି',
            ),
          }.entries)
            if (details[entry.key] case final String text)
              _link(entry.key, entry.value, text, profile.synthetic),
          _value(
            AppStrings.tr(locale, 'Approved version', 'ଅନୁମୋଦିତ ସଂସ୍କରଣ'),
            profile.version,
          ),
        ],
      ),
    );
  }

  Widget _value(String label, String value) => Material(
    type: MaterialType.transparency,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: SelectableText(value),
    ),
  );

  Widget _link(String key, String label, String value, bool synthetic) {
    final Uri? uri;
    if (key.endsWith('_phone')) {
      uri = RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(value)
          ? Uri(scheme: 'tel', path: value)
          : null;
    } else if (key.endsWith('_email')) {
      uri = RegExp(r'^[^@\s?#]+@[^@\s?#]+$').hasMatch(value)
          ? Uri(scheme: 'mailto', path: value)
          : null;
    } else {
      final candidate = Uri.tryParse(value);
      uri =
          candidate != null &&
              candidate.scheme == 'https' &&
              candidate.host.isNotEmpty &&
              candidate.userInfo.isEmpty
          ? candidate
          : null;
    }
    final target = uri;
    if (target == null || synthetic) return _value(label, value);
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text(value),
        trailing: const Icon(Icons.open_in_new),
        onTap: () => _open(target),
      ),
    );
  }
}

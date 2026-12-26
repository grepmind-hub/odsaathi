import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:odsaathi_mobile/core/data/category_listings_data.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/models/business.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/providers/app_provider.dart';
import 'package:odsaathi_mobile/core/screens/business_detail_screen.dart';
import 'package:odsaathi_mobile/core/screens/local_transport_screen.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';

const _kHubTeal = Color(0xFF0F766E);

class VerticalCategoryHubScreen extends ConsumerStatefulWidget {
  const VerticalCategoryHubScreen({
    super.key,
    required this.categorySlug,
    this.title,
  });

  final String categorySlug;
  final String? title;

  @override
  ConsumerState<VerticalCategoryHubScreen> createState() =>
      _VerticalCategoryHubScreenState();
}

class _VerticalCategoryHubScreenState
    extends ConsumerState<VerticalCategoryHubScreen> {
  bool _loading = true;
  String? _error;
  List<Business> _businesses = const [];
  bool _verifiedOnly = false;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _localizedTitle(String locale) {
    if ((widget.title ?? '').isNotEmpty && locale != 'or') return widget.title!;
    return switch (widget.categorySlug) {
      'hotels_stays' => AppStrings.tr(locale, 'Hotels & Stays', 'ହୋଟେଲ ଏବଂ ରହଣି'),
      'beauty_salon' => AppStrings.tr(locale, 'Beauty & Salon', 'ବିଉଟି ଏବଂ ସାଲୁନ୍'),
      'fitness_wellness' => AppStrings.tr(locale, 'Fitness & Wellness', 'ଫିଟନେସ୍ ଏବଂ ସୁସ୍ଥତା'),
      'education' => AppStrings.tr(locale, 'Education & Coaching', 'ଶିକ୍ଷା ଏବଂ କୋଚିଂ'),
      'automobile' => AppStrings.tr(locale, 'Automobile & Garage', 'ଅଟୋମୋବାଇଲ୍ ଏବଂ ଗ୍ୟାରେଜ୍'),
      'events_catering' => AppStrings.tr(locale, 'Events & Catering', 'ଇଭେଣ୍ଟ୍ ଏବଂ କ୍ୟାଟରିଂ'),
      'agriculture' => AppStrings.tr(locale, 'Agriculture & Farm', 'କୃଷି ଏବଂ ଫାର୍ମ୍'),
      'construction' => AppStrings.tr(locale, 'Construction & Hardware', 'ନିର୍ମାଣ ଏବଂ ହାର୍ଡୱେର୍'),
      _ => AppStrings.tr(locale, 'Local Businesses', 'ସ୍ଥାନୀୟ ବ୍ୟବସାୟ'),
    };
  }

  String get _displayTitle => _localizedTitle('en');

  String get _subtitle => switch (widget.categorySlug) {
        'hotels_stays' => 'Verified rooms, lodges & family stays near you',
        'beauty_salon' => 'Salons, grooming parlours & bridal services',
        'fitness_wellness' => 'Gyms, yoga studios & wellness centres',
        'education' => 'Coaching centres, computer & skill institutes',
        'automobile' => 'Garages, servicing, tyre & roadside assistance',
        'events_catering' => 'Mandap decor, catering, sound & photography',
        'agriculture' => 'Seeds, fertilizers, equipment & farm transport',
        'construction' => 'Hardware, cement, steel & building materials',
        _ => 'Explore verified local businesses',
      };

  String get _ctaLabel => switch (widget.categorySlug) {
        'hotels_stays' => 'Book Stay',
        'beauty_salon' || 'fitness_wellness' => 'Book Slot',
        'education' => 'Enquire Now',
        'automobile' || 'events_catering' => 'Book Service',
        _ => 'View Details',
      };

  bool get _showGoodsTransportLink =>
      widget.categorySlug == 'agriculture' || widget.categorySlug == 'construction';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final loc = ref.read(appLocationProvider);
    try {
      final res = await apiClient.get(
        '/businesses',
        queryParameters: {
          'city': loc.cityName,
          if (loc.localityName.isNotEmpty) 'locality': loc.localityName,
          'category_slug': widget.categorySlug,
          'limit': 50,
        },
      );
      final body = res.data as Map<String, dynamic>;
      final rows = (body['data'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Business.fromJson)
          .where(
            (b) =>
                CategoryListingsData.canonicalSlug(b.categorySlug) ==
                widget.categorySlug,
          )
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _businesses = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load listings. Check connection and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.odsaathi;
    final loc = ref.watch(appLocationProvider);
    final filtered = _businesses.where((b) {
      if (_verifiedOnly && !b.isVerified) return false;
      if (_search.trim().isNotEmpty) {
        final q = _search.trim().toLowerCase();
        return b.name.toLowerCase().contains(q) ||
            (b.locality ?? '').toLowerCase().contains(q);
      }
      return true;
    }).toList(growable: false);

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: _kHubTeal,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
        title: Text(_localizedTitle(resolveAppLocale(ref))),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _kHubTeal,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _subtitle,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${loc.localityName.isNotEmpty ? loc.localityName : loc.cityName} · ${filtered.length} listings',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),

          if (_showGoodsTransportLink)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const TransportDiscoveryScreen(segment: 'goods'),
                  ),
                ),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kHubTeal.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.local_shipping_rounded, color: _kHubTeal),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.categorySlug == 'agriculture'
                              ? 'Need a Tractor & Trolley or Pickup for farm produce?'
                              : 'Need a Mini Truck or Light Truck for materials?',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      const Text(
                        'Book Vehicle →',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _kHubTeal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: InputDecoration(
                      hintText: AppStrings.tr(
                        resolveAppLocale(ref),
                        'Search $_displayTitle...',
                        '$_displayTitle ଖୋଜନ୍ତୁ...',
                      ),
                      prefixIcon: const Icon(Icons.search, size: 18),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(
                    AppStrings.tr(
                      resolveAppLocale(ref),
                      'Verified',
                      'ଯାଞ୍ଚିତ',
                    ),
                  ),
                  selected: _verifiedOnly,
                  onSelected: (v) => setState(() => _verifiedOnly = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(child: Text(_error!))
                : filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No $_displayTitle listings found in this locality yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final b = filtered[i];
                        return Card(
                          color: palette.card,
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: palette.border),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        b.name,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (b.isVerified)
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 16,
                                        color: _kHubTeal,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${(b.locality ?? '').isNotEmpty ? b.locality : (b.city ?? '')} · ★ ${(b.rating ?? 0).toStringAsFixed(1)} (${b.reviewCount})',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    if ((b.phoneE164 ?? '').isNotEmpty) ...[
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: palette.textPrimary,
                                            side: BorderSide(color: palette.border),
                                            minimumSize: const Size(0, 48),
                                          ),
                                          onPressed: () async {
                                            final uri = Uri.parse('tel:${b.phoneE164}');
                                            if (await canLaunchUrl(uri)) {
                                              await launchUrl(uri);
                                            }
                                          },
                                          icon: const Icon(Icons.call_outlined, size: 16),
                                          label: Text(
                                            AppStrings.tr(
                                              resolveAppLocale(ref),
                                              'Call',
                                              'କଲ୍',
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                    ],
                                    Expanded(
                                      child: FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: _kHubTeal,
                                          foregroundColor: Colors.white,
                                          minimumSize: const Size(0, 48),
                                        ),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                BusinessDetailScreen(businessId: b.id),
                                          ),
                                        ),
                                        child: Text(
                                          _ctaLabel,
                                          style: const TextStyle(fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

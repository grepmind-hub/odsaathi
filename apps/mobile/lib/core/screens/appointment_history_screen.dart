import 'package:flutter/material.dart';
import '../theme/odsaathi_palette.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/l10n/healthcare_strings.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/theme/odsaathi_colors.dart';

class AppointmentHistoryScreen extends ConsumerStatefulWidget {
  const AppointmentHistoryScreen({super.key});

  @override
  ConsumerState<AppointmentHistoryScreen> createState() =>
      _AppointmentHistoryScreenState();
}

class _AppointmentHistoryScreenState
    extends ConsumerState<AppointmentHistoryScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await apiClient.get('/customer/appointments');
      final body = res.data;
      final rawList = (body is Map ? body['data'] : null) as List<dynamic>? ??
          const [];
      final rows = rawList
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
      debugPrint('AppointmentHistoryScreen loaded ${rows.length} appointments');
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (e) {
      debugPrint('AppointmentHistoryScreen load error: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load appointments.';
        _loading = false;
      });
    }
  }

  Future<void> _cancel(String id) async {
    try {
      await apiClient.post('/customer/appointments/$id/cancel');
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not cancel appointment.')),
      );
    }
  }

  Future<void> _confirmReschedule(String id) async {
    try {
      await apiClient.post('/customer/appointments/$id/confirm-reschedule');
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not confirm rescheduled time.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = resolveAppLocale(ref);
    debugPrint(
      'AppointmentHistoryScreen build: loading=$_loading error=$_error items=${_items.length}',
    );
    return Scaffold(
      backgroundColor: context.odsaathi.canvas,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    OdSaathiColors.darkOceanTeal,
                    OdSaathiColors.signatureTeal,
                  ],
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 8,
                left: 8,
                right: 16,
                bottom: 14,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.arrow_back,
                      color: OdSaathiColors.pureWhite,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      HealthcareStrings.t(locale, 'my_appointments'),
                      style: const TextStyle(
                        color: OdSaathiColors.pureWhite,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _load,
                    icon: const Icon(
                      Icons.refresh,
                      color: OdSaathiColors.pureWhite,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(
                  color: OdSaathiColors.signatureTeal,
                ),
              ),
            )
          else if (_error != null)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppStrings.tr(
                        locale,
                        'Unable to load appointments.',
                        'ଆପଏଣ୍ଟମେଣ୍ଟ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।',
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _load,
                      child: Text(
                        AppStrings.tr(locale, 'Retry', 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (_items.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Text(
                  AppStrings.tr(
                    locale,
                    'No doctor appointments yet.',
                    'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ଡାକ୍ତର ଆପଏଣ୍ଟମେଣ୍ଟ ନାହିଁ।',
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, idx) => _buildAppointmentCard(_items[idx], locale),
                  childCount: _items.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAppointmentCard(Map<String, dynamic> ap, String locale) {
    final id = (ap['id'] ?? '').toString();
    final status = (ap['status'] ?? '').toString();
    final feeMinor = (ap['consultation_fee_minor'] as num?)?.toInt() ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.odsaathi.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.odsaathi.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  (ap['doctor_name'] ?? '').toString(),
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: context.odsaathi.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF7F7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status.replaceAll('_', ' '),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: OdSaathiColors.signatureTeal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${ap['specialization_name_en'] ?? ''} · ${ap['business_name'] ?? ''}',
            style: TextStyle(
              fontSize: 13,
              color: context.odsaathi.textSecondary,
            ),
          ),
          if (ap['local_date_label'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                ap['local_date_label'].toString(),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: OdSaathiColors.metallicTeal,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            '₹${(feeMinor / 100).round()} · ${HealthcareStrings.t(locale, 'pay_at_location')}',
            style: TextStyle(
              fontSize: 12.5,
              color: context.odsaathi.textSecondary,
            ),
          ),
          if (status == 'requested' ||
              status == 'accepted' ||
              status == 'rescheduled')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  if (status == 'rescheduled')
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ElevatedButton(
                          onPressed: () => _confirmReschedule(id),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            backgroundColor: OdSaathiColors.signatureTeal,
                            foregroundColor: OdSaathiColors.pureWhite,
                          ),
                          child: Text(
                            HealthcareStrings.t(locale, 'confirm_reschedule'),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _cancel(id),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      child: Text(HealthcareStrings.t(locale, 'cancel')),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

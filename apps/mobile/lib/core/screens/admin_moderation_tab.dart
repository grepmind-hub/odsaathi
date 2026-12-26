import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';
import 'package:odsaathi_mobile/core/widgets/premium_card.dart';

class AdminModerationTab extends ConsumerStatefulWidget {
  const AdminModerationTab({super.key});

  @override
  ConsumerState<AdminModerationTab> createState() => _AdminModerationTabState();
}

class _AdminModerationTabState extends ConsumerState<AdminModerationTab> {
  bool _showReports = false;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _offers = const [];
  List<Map<String, dynamic>> _reports = const [];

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
      final results = await Future.wait([
        apiClient.get('/admin/offers'),
        apiClient.get('/admin/reports'),
      ]);
      if (!mounted) return;
      final offersRaw = (results[0].data as Map?)?['data'] as List? ?? const [];
      final reportsRaw = (results[1].data as Map?)?['data'] as List? ?? const [];
      setState(() {
        _offers = offersRaw
            .whereType<Map<String, dynamic>>()
            .toList(growable: false);
        _reports = reportsRaw
            .whereType<Map<String, dynamic>>()
            .toList(growable: false);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _offerAction(String id, String action) async {
    try {
      await apiClient.post('/admin/offers/$id/$action');
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Offer action failed: $e')),
      );
    }
  }

  Future<void> _resolveReport(String id) async {
    final locale = resolveAppLocale(ref);
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          AppStrings.tr(locale, 'Resolve Report', 'ଅଭିଯୋଗ ସମାଧାନ କରନ୍ତୁ'),
        ),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: AppStrings.tr(
              locale,
              'Resolution note',
              'ସମାଧାନ ନୋଟ୍',
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppStrings.tr(locale, 'Cancel', 'ବାତିଲ୍')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppStrings.tr(locale, 'Resolve', 'ସମାଧାନ')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await apiClient.post(
        '/admin/reports/$id/resolve',
        data: {
          'resolution': 'resolved',
          'reason': reasonCtrl.text.trim().isEmpty
              ? 'Reviewed by admin'
              : reasonCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Resolve failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = resolveAppLocale(ref);
    final palette = context.odsaathi;
    final items = _showReports ? _reports : _offers;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text(
                  AppStrings.tr(
                    locale,
                    'Offers (${_offers.length})',
                    'ଅଫର୍ (${_offers.length})',
                  ),
                ),
                icon: const Icon(Icons.local_offer_outlined),
              ),
              ButtonSegment(
                value: true,
                label: Text(
                  AppStrings.tr(
                    locale,
                    'Reports (${_reports.length})',
                    'ଅଭିଯୋଗ (${_reports.length})',
                  ),
                ),
                icon: const Icon(Icons.flag_outlined),
              ),
            ],
            selected: {_showReports},
            onSelectionChanged: (s) => setState(() => _showReports = s.single),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: FilledButton(
                        onPressed: _load,
                        child: Text(
                          AppStrings.tr(locale, 'Retry', 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ'),
                        ),
                      ),
                    )
                  : items.isEmpty
                      ? Center(
                          child: Text(
                            _showReports
                                ? AppStrings.tr(
                                    locale,
                                    'No reports to review.',
                                    'ସମୀକ୍ଷା ପାଇଁ କୌଣସି ଅଭିଯୋଗ ନାହିଁ।',
                                  )
                                : AppStrings.tr(
                                    locale,
                                    'No offers to moderate.',
                                    'ସମୀକ୍ଷା ପାଇଁ କୌଣସି ଅଫର୍ ନାହିଁ।',
                                  ),
                            style: TextStyle(color: palette.textSecondary),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final item = items[index];
                              final id = (item['id'] ?? '').toString();
                              final status = (item['status'] ?? '').toString();
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: PremiumCard(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        (_showReports
                                                ? item['reason'] ??
                                                    item['category'] ??
                                                    'User Report'
                                                : item['title'] ?? 'Offer')
                                            .toString(),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15.5,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${item['business_name'] ?? ''} · ${status.toUpperCase()}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      if (_showReports && status != 'resolved')
                                        FilledButton(
                                          onPressed: () => _resolveReport(id),
                                          child: Text(
                                            AppStrings.tr(
                                              locale,
                                              'Resolve',
                                              'ସମାଧାନ',
                                            ),
                                          ),
                                        ),
                                      if (!_showReports && status == 'pending')
                                        Row(
                                          children: [
                                            FilledButton(
                                              style: FilledButton.styleFrom(
                                                backgroundColor: palette.success,
                                                foregroundColor: Colors.white,
                                              ),
                                              onPressed: () =>
                                                  _offerAction(id, 'approve'),
                                              child: Text(
                                                AppStrings.tr(
                                                  locale,
                                                  'Approve',
                                                  'ଅନୁମୋଦନ',
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            OutlinedButton(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: palette.danger,
                                              ),
                                              onPressed: () =>
                                                  _offerAction(id, 'reject'),
                                              child: Text(
                                                AppStrings.tr(
                                                  locale,
                                                  'Reject',
                                                  'ପ୍ରତ୍ୟାଖ୍ୟାନ',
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
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';
import 'package:odsaathi_mobile/core/widgets/premium_card.dart';

class AdminApprovalsTab extends ConsumerStatefulWidget {
  const AdminApprovalsTab({super.key});

  @override
  ConsumerState<AdminApprovalsTab> createState() => _AdminApprovalsTabState();
}

class _AdminApprovalsTabState extends ConsumerState<AdminApprovalsTab> {
  String _filter = 'pending';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _businesses = const [];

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
      final res = _filter == 'pending'
          ? await apiClient.get('/admin/businesses/pending')
          : await apiClient.get(
              '/admin/businesses',
              queryParameters: _filter == 'all' ? null : {'status': _filter},
            );
      final raw = (res.data as Map?)?['data'] as List? ?? const [];
      if (!mounted) return;
      setState(() {
        _businesses = raw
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

  Future<String?> _promptReason(String title, String hint) async {
    final ctrl = TextEditingController();
    final locale = resolveAppLocale(ref);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: hint,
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
            child: Text(AppStrings.tr(locale, 'Confirm', 'ନିଶ୍ଚିତ କରନ୍ତୁ')),
          ),
        ],
      ),
    );
    if (ok != true) return null;
    return ctrl.text.trim();
  }

  Future<void> _runAction(
    String id,
    String action, {
    String? reason,
    String? verificationStatus,
  }) async {
    try {
      if (action == 'verify') {
        await apiClient.post(
          '/admin/businesses/$id/verify',
          data: {
            'verification_status': verificationStatus ?? 'verified',
            if (reason != null && reason.isNotEmpty) 'reason': reason,
          },
        );
      } else {
        await apiClient.post(
          '/admin/businesses/$id/$action',
          data: {if (reason != null && reason.isNotEmpty) 'reason': reason},
        );
      }
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Action failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = resolveAppLocale(ref);
    final palette = context.odsaathi;

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              for (final entry in {
                'pending': AppStrings.tr(locale, 'Pending', 'ଅପେକ୍ଷାରତ'),
                'approved': AppStrings.tr(locale, 'Approved', 'ଅନୁମୋଦିତ'),
                'suspended': AppStrings.tr(locale, 'Suspended', 'ସ୍ଥଗିତ'),
                'all': AppStrings.tr(locale, 'All', 'ସବୁ'),
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: _filter == entry.key,
                    onSelected: (_) {
                      setState(() => _filter = entry.key);
                      _load();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppStrings.tr(
                              locale,
                              'Unable to load businesses.',
                              'ବ୍ୟବସାୟ ତାଲିକା ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।',
                            ),
                            style: TextStyle(color: palette.textSecondary),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _load,
                            child: Text(
                              AppStrings.tr(locale, 'Retry', 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ'),
                            ),
                          ),
                        ],
                      ),
                    )
                  : _businesses.isEmpty
                      ? RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            children: [
                              SizedBox(
                                height: MediaQuery.of(context).size.height * 0.45,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.verified_outlined,
                                      size: 56,
                                      color: palette.success,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      AppStrings.tr(
                                        locale,
                                        'No businesses in this queue',
                                        'ଏହି ତାଲିକାରେ କୌଣସି ବ୍ୟବସାୟ ନାହିଁ',
                                      ),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                            itemCount: _businesses.length,
                            itemBuilder: (context, index) {
                              final biz = _businesses[index];
                              final id = (biz['id'] ?? '').toString();
                              final name = (biz['name'] ?? 'Business').toString();
                              final status = (biz['status'] ?? 'pending').toString();
                              final category = (biz['category_name'] ??
                                      biz['category_slug'] ??
                                      '')
                                  .toString();
                              final city = (biz['city'] ?? '').toString();
                              final verified =
                                  (biz['verification_status'] ?? '') == 'verified';

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: PremiumCard(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              name,
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                                color: palette.textPrimary,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: palette.accentSurface,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              status.toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: palette.accent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (category.isNotEmpty || city.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          [category, city]
                                              .where((s) => s.isNotEmpty)
                                              .join(' · '),
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: palette.textSecondary,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 12),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          if (status == 'pending') ...[
                                            FilledButton.icon(
                                              style: FilledButton.styleFrom(
                                                backgroundColor: palette.success,
                                                foregroundColor: Colors.white,
                                              ),
                                              onPressed: () =>
                                                  _runAction(id, 'approve'),
                                              icon: const Icon(Icons.check, size: 18),
                                              label: Text(
                                                AppStrings.tr(
                                                  locale,
                                                  'Approve',
                                                  'ଅନୁମୋଦନ',
                                                ),
                                              ),
                                            ),
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: palette.danger,
                                                side: BorderSide(
                                                  color: palette.danger,
                                                ),
                                              ),
                                              onPressed: () async {
                                                final reason = await _promptReason(
                                                  AppStrings.tr(
                                                    locale,
                                                    'Reject Business',
                                                    'ବ୍ୟବସାୟ ପ୍ରତ୍ୟାଖ୍ୟାନ',
                                                  ),
                                                  AppStrings.tr(
                                                    locale,
                                                    'Enter rejection reason',
                                                    'ପ୍ରତ୍ୟାଖ୍ୟାନ କାରଣ ଲେଖନ୍ତୁ',
                                                  ),
                                                );
                                                if (reason != null) {
                                                  await _runAction(
                                                    id,
                                                    'reject',
                                                    reason: reason,
                                                  );
                                                }
                                              },
                                              icon: const Icon(Icons.close, size: 18),
                                              label: Text(
                                                AppStrings.tr(
                                                  locale,
                                                  'Reject',
                                                  'ପ୍ରତ୍ୟାଖ୍ୟାନ',
                                                ),
                                              ),
                                            ),
                                          ],
                                          if (status == 'approved' && !verified)
                                            OutlinedButton.icon(
                                              onPressed: () => _runAction(
                                                id,
                                                'verify',
                                                verificationStatus: 'verified',
                                              ),
                                              icon: const Icon(
                                                Icons.verified_outlined,
                                                size: 18,
                                              ),
                                              label: Text(
                                                AppStrings.tr(
                                                  locale,
                                                  'Mark Verified',
                                                  'ଯାଞ୍ଚିତ କରନ୍ତୁ',
                                                ),
                                              ),
                                            ),
                                          if (status == 'approved')
                                            OutlinedButton(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: palette.warning,
                                              ),
                                              onPressed: () async {
                                                final reason = await _promptReason(
                                                  AppStrings.tr(
                                                    locale,
                                                    'Suspend Business',
                                                    'ବ୍ୟବସାୟ ସ୍ଥଗିତ କରନ୍ତୁ',
                                                  ),
                                                  AppStrings.tr(
                                                    locale,
                                                    'Enter suspension reason',
                                                    'ସ୍ଥଗିତ କାରଣ ଲେଖନ୍ତୁ',
                                                  ),
                                                );
                                                if (reason != null) {
                                                  await _runAction(
                                                    id,
                                                    'suspend',
                                                    reason: reason,
                                                  );
                                                }
                                              },
                                              child: Text(
                                                AppStrings.tr(
                                                  locale,
                                                  'Suspend',
                                                  'ସ୍ଥଗିତ',
                                                ),
                                              ),
                                            ),
                                          if (status == 'suspended')
                                            FilledButton(
                                              onPressed: () =>
                                                  _runAction(id, 'reactivate'),
                                              child: Text(
                                                AppStrings.tr(
                                                  locale,
                                                  'Reactivate',
                                                  'ପୁନଃସକ୍ରିୟ କରନ୍ତୁ',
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

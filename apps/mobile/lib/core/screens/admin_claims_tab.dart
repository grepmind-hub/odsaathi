import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';
import 'package:odsaathi_mobile/core/widgets/premium_card.dart';

class AdminClaimsTab extends ConsumerStatefulWidget {
  const AdminClaimsTab({super.key});

  @override
  ConsumerState<AdminClaimsTab> createState() => _AdminClaimsTabState();
}

class _AdminClaimsTabState extends ConsumerState<AdminClaimsTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _claims = const [];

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
      final res = await apiClient.get('/admin/business-claims');
      final raw = (res.data as Map?)?['data'] as List? ?? const [];
      if (!mounted) return;
      setState(() {
        _claims = raw.whereType<Map<String, dynamic>>().toList(growable: false);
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

  Future<void> _decide(String id, String decision) async {
    final locale = resolveAppLocale(ref);
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          decision == 'approve'
              ? AppStrings.tr(locale, 'Approve Claim', 'ଦାବି ଅନୁମୋଦନ କରନ୍ତୁ')
              : AppStrings.tr(locale, 'Reject Claim', 'ଦାବି ପ୍ରତ୍ୟାଖ୍ୟାନ କରନ୍ତୁ'),
        ),
        content: TextField(
          controller: noteCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: AppStrings.tr(
              locale,
              'Optional review note',
              'ଇଚ୍ଛାଧୀନ ସମୀକ୍ଷା ନୋଟ୍',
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
            child: Text(AppStrings.tr(locale, 'Confirm', 'ନିଶ୍ଚିତ କରନ୍ତୁ')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await apiClient.post(
        '/admin/business-claims/$id/decision',
        data: {
          'decision': decision,
          if (noteCtrl.text.trim().isNotEmpty) 'note': noteCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Claim update failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = resolveAppLocale(ref);
    final palette = context.odsaathi;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppStrings.tr(
                locale,
                'Unable to load business claims.',
                'ବ୍ୟବସାୟ ଦାବି ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।',
              ),
              style: TextStyle(color: palette.textSecondary),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _load,
              child: Text(AppStrings.tr(locale, 'Retry', 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ')),
            ),
          ],
        ),
      );
    }
    if (_claims.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.5,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.assignment_turned_in_outlined,
                    size: 56,
                    color: palette.accent,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    AppStrings.tr(
                      locale,
                      'No pending ownership claims',
                      'କୌଣସି ଅପେକ୍ଷାରତ ମାଲିକାନା ଦାବି ନାହିଁ',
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
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        itemCount: _claims.length,
        itemBuilder: (context, index) {
          final claim = _claims[index];
          final id = (claim['id'] ?? '').toString();
          final status = (claim['status'] ?? 'pending').toString();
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
                          (claim['business_name'] ??
                                  claim['business'] ??
                                  'Business Claim')
                              .toString(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      Chip(label: Text(status.toUpperCase())),
                    ],
                  ),
                  if ((claim['claimant_phone'] ?? claim['claimant_name'] ?? '')
                      .toString()
                      .isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${claim['claimant_name'] ?? ''} ${claim['claimant_phone'] ?? ''}'
                          .trim(),
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  ],
                  if (status == 'pending') ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: palette.accent,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _decide(id, 'approve'),
                            icon: const Icon(Icons.check, size: 18),
                            label: Text(
                              AppStrings.tr(locale, 'Approve', 'ଅନୁମୋଦନ'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.danger,
                              side: BorderSide(color: palette.danger),
                            ),
                            onPressed: () => _decide(id, 'reject'),
                            icon: const Icon(Icons.close, size: 18),
                            label: Text(
                              AppStrings.tr(locale, 'Reject', 'ପ୍ରତ୍ୟାଖ୍ୟାନ'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

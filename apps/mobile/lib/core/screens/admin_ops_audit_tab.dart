import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';
import 'package:odsaathi_mobile/core/widgets/premium_card.dart';

class AdminOpsAuditTab extends ConsumerStatefulWidget {
  const AdminOpsAuditTab({super.key});

  @override
  ConsumerState<AdminOpsAuditTab> createState() => _AdminOpsAuditTabState();
}

class _AdminOpsAuditTabState extends ConsumerState<AdminOpsAuditTab> {
  String _section = 'audit';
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
      final path = switch (_section) {
        'jobs' => '/admin/delivery-jobs',
        'riders' => '/admin/rider-applications',
        'access' => '/admin/user-access',
        _ => '/admin/audit-logs',
      };
      final res = await apiClient.get(path);
      final raw = (res.data as Map?)?['data'] as List? ?? const [];
      if (!mounted) return;
      setState(() {
        _items = raw.whereType<Map<String, dynamic>>().toList(growable: false);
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
                'audit': AppStrings.tr(locale, 'Audit Logs', 'ଅଡିଟ୍ ଲଗ୍'),
                'jobs': AppStrings.tr(locale, 'Delivery Jobs', 'ଡେଲିଭରି କାମ'),
                'riders': AppStrings.tr(locale, 'Riders', 'ରାଇଡର୍'),
                'access': AppStrings.tr(locale, 'User Access', 'ବ୍ୟବହାରକାରୀ ଅନୁମତି'),
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: _section == entry.key,
                    onSelected: (_) {
                      setState(() => _section = entry.key);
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
                      child: FilledButton(
                        onPressed: _load,
                        child: Text(
                          AppStrings.tr(locale, 'Retry', 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ'),
                        ),
                      ),
                    )
                  : _items.isEmpty
                      ? Center(
                          child: Text(
                            AppStrings.tr(
                              locale,
                              'No records found.',
                              'କୌଣସି ତଥ୍ୟ ମିଳିଲା ନାହିଁ।',
                            ),
                            style: TextStyle(color: palette.textSecondary),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                            itemCount: _items.length,
                            itemBuilder: (context, index) {
                              final item = _items[index];
                              final title = switch (_section) {
                                'jobs' =>
                                  '${item['order_number'] ?? item['id'] ?? 'Job'} · ${item['status'] ?? ''}',
                                'riders' =>
                                  '${item['full_name'] ?? item['phone_e164'] ?? 'Rider'} · ${item['status'] ?? ''}',
                                'access' =>
                                  '${item['display_name'] ?? item['phone_e164'] ?? 'User'}',
                                _ =>
                                  '${item['action'] ?? 'Event'} (${item['entity_type'] ?? ''})',
                              };
                              final subtitle = switch (_section) {
                                'jobs' =>
                                  '${item['pickup_address'] ?? ''} → ${item['dropoff_address'] ?? ''}',
                                'riders' =>
                                  '${item['city'] ?? ''} · ${item['vehicle_type'] ?? ''}',
                                'access' =>
                                  '${item['phone_e164'] ?? ''} · ${(item['roles'] as List?)?.join(', ') ?? ''}',
                                _ =>
                                  '${item['reason'] ?? item['actor_id'] ?? ''} · ${item['created_at'] ?? ''}',
                              };
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: PremiumCard(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        _section == 'jobs'
                                            ? Icons.local_shipping_outlined
                                            : _section == 'riders'
                                                ? Icons.two_wheeler_outlined
                                                : _section == 'access'
                                                    ? Icons.manage_accounts_outlined
                                                    : Icons.history_rounded,
                                        color: palette.accent,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              title,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: palette.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              subtitle,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: palette.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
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

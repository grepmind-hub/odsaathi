import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';
import 'package:odsaathi_mobile/core/widgets/premium_card.dart';

class AdminOverviewTab extends ConsumerStatefulWidget {
  final ValueChanged<int> onNavigateTab;

  const AdminOverviewTab({super.key, required this.onNavigateTab});

  @override
  ConsumerState<AdminOverviewTab> createState() => _AdminOverviewTabState();
}

class _AdminOverviewTabState extends ConsumerState<AdminOverviewTab> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _stats = const {};
  Map<String, dynamic> _servicesOverview = const {};
  List<Map<String, dynamic>> _alerts = const [];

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
        apiClient.get('/admin/stats').then<dynamic>((r) => r),
        apiClient
            .get('/admin/delivery-operations/alerts')
            .then<dynamic>((r) => r)
            .catchError((_) => null),
        apiClient
            .get('/admin/local-services/overview')
            .then<dynamic>((r) => r)
            .catchError((_) => null),
      ]);
      if (!mounted) return;
      final statsData = (results[0]?.data as Map?)?['data'];
      final alertsData = (results[1]?.data as Map?)?['data'];
      final svcData = (results[2]?.data as Map?)?['data'];
      setState(() {
        _stats = statsData is Map<String, dynamic> ? statsData : const {};
        _alerts = alertsData is List
            ? alertsData.whereType<Map<String, dynamic>>().toList(growable: false)
            : const [];
        _servicesOverview = svcData is Map<String, dynamic> ? svcData : const {};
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

  int _intStat(String key) => (_stats[key] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final locale = resolveAppLocale(ref);
    final palette = context.odsaathi;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _stats.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 48, color: palette.danger),
              const SizedBox(height: 12),
              Text(
                AppStrings.tr(
                  locale,
                  'Could not load admin overview.',
                  'ଆଡମିନ୍ ସାରାଂଶ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।',
                ),
                style: TextStyle(color: palette.textSecondary),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(AppStrings.tr(locale, 'Retry', 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ')),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Text(
            AppStrings.tr(locale, 'Platform Overview', 'ପ୍ଲାଟଫର୍ମ ସାରାଂଶ'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.45,
            children: [
              _StatCard(
                label: AppStrings.tr(
                  locale,
                  'Pending Approvals',
                  'ଅପେକ୍ଷାରତ ଅନୁମୋଦନ',
                ),
                value: '${_intStat('pending_businesses')}',
                icon: Icons.storefront_outlined,
                color: palette.warning,
                onTap: () => widget.onNavigateTab(1),
              ),
              _StatCard(
                label: AppStrings.tr(
                  locale,
                  'Total Businesses',
                  'ମୋଟ ବ୍ୟବସାୟ',
                ),
                value: '${_intStat('total_businesses')}',
                icon: Icons.verified_outlined,
                color: palette.accent,
                onTap: () => widget.onNavigateTab(1),
              ),
              _StatCard(
                label: AppStrings.tr(
                  locale,
                  'Pending Claims',
                  'ଅପେକ୍ଷାରତ ଦାବି',
                ),
                value: '${_intStat('pending_claims')}',
                icon: Icons.assignment_ind_outlined,
                color: const Color(0xFF7C3AED),
                onTap: () => widget.onNavigateTab(2),
              ),
              _StatCard(
                label: AppStrings.tr(
                  locale,
                  'Open Reports',
                  'ଖୋଲା ଅଭିଯୋଗ',
                ),
                value: '${_intStat('open_reports')}',
                icon: Icons.flag_outlined,
                color: palette.danger,
                onTap: () => widget.onNavigateTab(3),
              ),
            ],
          ),
          if (_servicesOverview.isNotEmpty) ...[
            const SizedBox(height: 16),
            PremiumCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.tr(
                      locale,
                      'Local Services Snapshot',
                      'ସ୍ଥାନୀୟ ସେବା ସାରାଂଶ',
                    ),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _MiniMetric(
                        label: AppStrings.tr(locale, 'Requests', 'ଅନୁରୋଧ'),
                        value: '${_servicesOverview['total_requests'] ?? 0}',
                      ),
                      _MiniMetric(
                        label: AppStrings.tr(locale, 'Active Jobs', 'ସକ୍ରିୟ କାମ'),
                        value: '${_servicesOverview['active_requests'] ?? 0}',
                      ),
                      _MiniMetric(
                        label: AppStrings.tr(locale, 'Professionals', 'ବିଶେଷଜ୍ଞ'),
                        value: '${_servicesOverview['professionals'] ?? 0}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppStrings.tr(
                  locale,
                  'Operations Alerts (${_alerts.length})',
                  'ଅପରେସନ୍ ସତର୍କତା (${_alerts.length})',
                ),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              TextButton(
                onPressed: () => widget.onNavigateTab(4),
                child: Text(
                  AppStrings.tr(locale, 'View Ops Board', 'ଅପ୍ସ ବୋର୍ଡ ଦେଖନ୍ତୁ'),
                ),
              ),
            ],
          ),
          if (_alerts.isEmpty)
            PremiumCard(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded, color: palette.success),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      AppStrings.tr(
                        locale,
                        'No active delivery operation alerts.',
                        'କୌଣସି ସକ୍ରିୟ ଡେଲିଭରି ସତର୍କତା ନାହିଁ।',
                      ),
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final alert in _alerts.take(6))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PremiumCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, color: palette.warning),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (alert['title'] ?? alert['type'] ?? 'Alert')
                                  .toString(),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            ),
                            if ((alert['message'] ?? alert['detail'] ?? '')
                                .toString()
                                .isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                (alert['message'] ?? alert['detail']).toString(),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.odsaathi;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;

  const _MiniMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final palette = context.odsaathi;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: palette.accent,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: palette.textSecondary),
        ),
      ],
    );
  }
}

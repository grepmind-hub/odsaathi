import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

/// Phase 9B.8A: merchant tax-profile + licence management (mobile).
/// Submissions enter the same maker-checker flow as the merchant web portal;
/// nothing here is auto-approved.
class MerchantTaxScreen extends ConsumerStatefulWidget {
  const MerchantTaxScreen({super.key});

  @override
  ConsumerState<MerchantTaxScreen> createState() => _MerchantTaxScreenState();
}

class _MerchantTaxScreenState extends ConsumerState<MerchantTaxScreen> {
  String? _businessId;
  bool _loading = true;
  String? _error;
  String? _notice;
  List<Map<String, dynamic>> _profiles = const [];
  List<Map<String, dynamic>> _licences = const [];

  final _legalCtrl = TextEditingController();
  final _tradeCtrl = TextEditingController();
  final _panCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _stateCtrl = TextEditingController(text: '21');
  String _entityType = 'proprietorship';
  String _gstClass = 'unregistered_eligible';
  bool _isRestaurant = false;

  final _licNumberCtrl = TextEditingController();
  final _licAuthorityCtrl = TextEditingController(text: 'FSSAI');
  final _licIssuedCtrl = TextEditingController();
  final _licExpiryCtrl = TextEditingController();
  final _licScopeCtrl = TextEditingController();
  String _licType = 'fssai_registration';

  static const _entityTypes = [
    'proprietorship',
    'partnership',
    'llp',
    'private_limited',
    'huf',
    'other',
  ];
  static const _gstClasses = [
    'regular_gst',
    'composition',
    'unregistered_eligible',
    'exempt',
    'other_service',
  ];
  static const _licenceTypes = [
    'fssai_registration',
    'fssai_state',
    'fssai_central',
    'trade_licence',
    'drug_licence',
    'trademark',
    'other',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  @override
  void dispose() {
    for (final c in [
      _legalCtrl,
      _tradeCtrl,
      _panCtrl,
      _gstinCtrl,
      _stateCtrl,
      _licNumberCtrl,
      _licAuthorityCtrl,
      _licIssuedCtrl,
      _licExpiryCtrl,
      _licScopeCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _initialize() async {
    var profile = ref.read(merchantProfileProvider('')).profile;
    var id = profile?['id']?.toString();
    if (id == null || id.isEmpty) {
      await ref.read(merchantProfileProvider('').notifier).load();
      profile = ref.read(merchantProfileProvider('')).profile;
      id = profile?['id']?.toString();
    }
    if (!mounted) return;
    if (id == null || id.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Choose an approved merchant business to manage tax details.';
      });
      return;
    }
    _businessId = id;
    await _load();
  }

  String _apiError(Object e, String fallback) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map<String, dynamic>) {
        final err = data['error'];
        if (err is Map<String, dynamic> && err['message'] is String) {
          return err['message'] as String;
        }
      }
    }
    return fallback;
  }

  Future<void> _load() async {
    final bizId = _businessId;
    if (bizId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        apiClient.dio.get('/merchant/businesses/$bizId/compliance/tax-profiles'),
        apiClient.dio.get('/merchant/businesses/$bizId/compliance/licences'),
      ]);
      List<Map<String, dynamic>> rows(Response<dynamic> res) =>
          ((res.data as Map<String, dynamic>)['data'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _profiles = rows(results[0]);
        _licences = rows(results[1]);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _apiError(e, 'Could not load tax and licence records.');
        _loading = false;
      });
    }
  }

  Future<void> _submitTaxProfile() async {
    final bizId = _businessId;
    if (bizId == null) return;
    final legal = _legalCtrl.text.trim();
    if (legal.length < 2) {
      setState(() => _error = 'Enter the legal business name.');
      return;
    }
    setState(() {
      _error = null;
      _notice = null;
    });
    try {
      await apiClient.dio.post(
        '/merchant/businesses/$bizId/compliance/tax-profiles',
        data: {
          'legal_business_name': legal,
          'trade_name': _tradeCtrl.text.trim().isEmpty
              ? legal
              : _tradeCtrl.text.trim(),
          'entity_type': _entityType,
          'gst_classification': _gstClass,
          'is_restaurant': _isRestaurant,
          'pan': _panCtrl.text.trim().isEmpty ? null : _panCtrl.text.trim().toUpperCase(),
          'gstin': _gstinCtrl.text.trim().isEmpty
              ? null
              : _gstinCtrl.text.trim().toUpperCase(),
          'state_code': _stateCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        _notice = 'Tax profile submitted for Abashyaka Admin verification.';
        _legalCtrl.clear();
        _tradeCtrl.clear();
        _panCtrl.clear();
        _gstinCtrl.clear();
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _apiError(e, 'Failed to submit tax profile.'));
    }
  }

  Future<void> _submitLicence() async {
    final bizId = _businessId;
    if (bizId == null) return;
    if (_licNumberCtrl.text.trim().length < 3) {
      setState(() => _error = 'Enter the licence number.');
      return;
    }
    setState(() {
      _error = null;
      _notice = null;
    });
    try {
      await apiClient.dio.post(
        '/merchant/businesses/$bizId/compliance/licences',
        data: {
          'licence_type': _licType,
          'licence_number': _licNumberCtrl.text.trim(),
          'issuing_authority': _licAuthorityCtrl.text.trim(),
          'category_scope': _licScopeCtrl.text.trim().isEmpty
              ? null
              : _licScopeCtrl.text.trim(),
          'issued_at': _licIssuedCtrl.text.trim().isEmpty
              ? null
              : _licIssuedCtrl.text.trim(),
          'expires_at': _licExpiryCtrl.text.trim().isEmpty
              ? null
              : _licExpiryCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        _notice = 'Licence submitted for Abashyaka Admin verification.';
        _licNumberCtrl.clear();
        _licIssuedCtrl.clear();
        _licExpiryCtrl.clear();
        _licScopeCtrl.clear();
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _apiError(e, 'Failed to submit licence.'));
    }
  }

  InputDecoration _dec(String label, {String? hint}) => InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: context.abashyaka.cardElevated,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
  );

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
  );

  Widget _statusChip(String status) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: context.abashyaka.accentSoft,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      status.replaceAll('_', ' '),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: context.abashyaka.accent,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tax & Licences')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppTheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (_notice != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _notice!,
                      style: TextStyle(
                        color: context.abashyaka.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                _sectionTitle('Tax profiles'),
                for (final p in _profiles)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        (p['legal_business_name'] as String?)?.isNotEmpty == true
                            ? p['legal_business_name'] as String
                            : 'Tax profile',
                      ),
                      subtitle: Text(
                        [
                          if (p['gst_classification'] != null)
                            p['gst_classification'].toString().replaceAll('_', ' '),
                          if (p['gstin'] != null && p['gstin'].toString().isNotEmpty)
                            'GSTIN ${p['gstin']}',
                        ].join(' · '),
                      ),
                      trailing: _statusChip(p['status']?.toString() ?? 'draft'),
                    ),
                  ),
                if (_profiles.isEmpty)
                  const Text('No tax profile submitted yet.'),
                const SizedBox(height: 8),
                TextField(
                  controller: _legalCtrl,
                  decoration: _dec('Legal business name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _tradeCtrl,
                  decoration: _dec('Trade name (optional)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _entityType,
                  decoration: _dec('Entity type'),
                  items: [
                    for (final e in _entityTypes)
                      DropdownMenuItem(value: e, child: Text(e.replaceAll('_', ' '))),
                  ],
                  onChanged: (v) => setState(() => _entityType = v ?? _entityType),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _panCtrl,
                  decoration: _dec('PAN', hint: 'ABCDE1234F'),
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _gstinCtrl,
                  decoration: _dec('GSTIN', hint: '21ABCDE1234F1Z5'),
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _gstClass,
                  decoration: _dec('GST classification'),
                  items: [
                    for (final c in _gstClasses)
                      DropdownMenuItem(value: c, child: Text(c.replaceAll('_', ' '))),
                  ],
                  onChanged: (v) => setState(() => _gstClass = v ?? _gstClass),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _stateCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 2,
                  decoration: _dec('State code', hint: '21 = Odisha'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Restaurant / food service'),
                  value: _isRestaurant,
                  onChanged: (v) => setState(() => _isRestaurant = v),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: _submitTaxProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.coral,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Submit tax profile'),
                ),
                _sectionTitle('Licences (FSSAI, trade, drug…)'),
                for (final l in _licences)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(l['licence_number']?.toString() ?? 'Licence'),
                      subtitle: Text(
                        [
                          l['licence_type']?.toString().replaceAll('_', ' ') ?? '',
                          if (l['issuing_authority'] != null) l['issuing_authority'].toString(),
                          if (l['expires_at'] != null) 'Expires ${l['expires_at']}',
                        ].join(' · '),
                      ),
                      trailing: _statusChip(l['status']?.toString() ?? 'draft'),
                    ),
                  ),
                if (_licences.isEmpty) const Text('No licences submitted yet.'),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _licType,
                  decoration: _dec('Licence type'),
                  items: [
                    for (final t in _licenceTypes)
                      DropdownMenuItem(value: t, child: Text(t.replaceAll('_', ' '))),
                  ],
                  onChanged: (v) => setState(() => _licType = v ?? _licType),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _licNumberCtrl,
                  decoration: _dec('Licence number'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _licAuthorityCtrl,
                  decoration: _dec('Issuing authority'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _licIssuedCtrl,
                  decoration: _dec('Issued on (YYYY-MM-DD, optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _licExpiryCtrl,
                  decoration: _dec('Expires on (YYYY-MM-DD, optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _licScopeCtrl,
                  decoration: _dec('Category scope (optional)'),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _submitLicence,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.coral,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Submit licence'),
                ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}

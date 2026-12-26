import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:odsaathi_mobile/core/l10n/app_strings.dart';
import 'package:odsaathi_mobile/core/l10n/healthcare_strings.dart';
import 'package:odsaathi_mobile/core/models/healthcare_models.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/screens/appointment_history_screen.dart';
import 'package:odsaathi_mobile/core/theme/odsaathi_colors.dart';
import 'package:odsaathi_mobile/core/theme/odsaathi_palette.dart';

class DoctorBookingScreen extends ConsumerStatefulWidget {
  final String doctorId;
  final String doctorName;
  final String specialization;
  final ConsultationLocation location;

  const DoctorBookingScreen({
    super.key,
    required this.doctorId,
    required this.doctorName,
    required this.specialization,
    required this.location,
  });

  @override
  ConsumerState<DoctorBookingScreen> createState() =>
      _DoctorBookingScreenState();
}

class _DoctorBookingScreenState extends ConsumerState<DoctorBookingScreen> {
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<DoctorSlot> _slots = const [];
  String? _selectedDate;
  String? _selectedSlotId;
  final TextEditingController _patientNameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSlots();
  }

  @override
  void dispose() {
    _patientNameController.dispose();
    super.dispose();
  }

  Future<void> _loadSlots() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await apiClient.get(
        '/healthcare/doctors/${widget.doctorId}/locations/${widget.location.locationId}/slots',
      );
      final data =
          (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final list = (data['slots'] as List<dynamic>? ?? const [])
          .map((e) => DoctorSlot.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() {
        _slots = list;
        if (list.isNotEmpty) {
          _selectedDate = list.first.localDate;
          final firstAvail = list.where(
            (s) => s.localDate == _selectedDate && s.isAvailable,
          );
          _selectedSlotId = firstAvail.isNotEmpty ? firstAvail.first.id : null;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load consultation slots.';
        _loading = false;
      });
    }
  }

  Future<void> _submitAppointment() async {
    if (_selectedSlotId == null || _submitting) return;
    setState(() => _submitting = true);
    try {
      await apiClient.post(
        '/healthcare/appointments',
        data: {
          'doctor_id': widget.doctorId,
          'location_id': widget.location.locationId,
          'slot_id': _selectedSlotId,
          'patient_name': _patientNameController.text.trim(),
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment requested. Pay at consultation location.'),
        ),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => const AppointmentHistoryScreen(),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not request appointment. Please try another slot.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = resolveAppLocale(ref);
    final palette = context.odsaathi;
    final dateMap = <String, String>{};
    for (final s in _slots) {
      dateMap.putIfAbsent(s.localDate, () => s.localDateLabel);
    }
    final dateEntries = dateMap.entries.toList();
    final daySlots =
        _slots.where((s) => s.localDate == _selectedDate).toList();

    return Scaffold(
      backgroundColor: palette.canvas,
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  OdSaathiColors.darkOceanTeal,
                  OdSaathiColors.signatureTeal,
                ],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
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
                Text(
                  HealthcareStrings.t(locale, 'book_appointment'),
                  style: const TextStyle(
                    color: OdSaathiColors.pureWhite,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: OdSaathiColors.signatureTeal,
                    ),
                  )
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: _loadSlots,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: palette.border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.doctorName,
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  widget.specialization,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.location.businessName,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            HealthcareStrings.t(locale, 'select_date'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (dateEntries.isEmpty)
                            const Text('No upcoming scheduled dates.')
                          else
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: dateEntries.map((entry) {
                                  final selected = entry.key == _selectedDate;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      checkmarkColor: Colors.white,
                                      label: Text(entry.value),
                                      selected: selected,
                                      selectedColor:
                                          OdSaathiColors.signatureTeal,
                                      backgroundColor:
                                          palette.card,
                                      labelStyle: TextStyle(
                                        color: selected
                                            ? OdSaathiColors.pureWhite
                                            : palette.navActiveText,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      side: BorderSide(
                                        color: palette.border,
                                      ),
                                      onSelected: (_) {
                                        setState(() {
                                          _selectedDate = entry.key;
                                          final firstAvail = _slots.where(
                                            (s) =>
                                                s.localDate == _selectedDate &&
                                                s.isAvailable,
                                          );
                                          _selectedSlotId =
                                              firstAvail.isNotEmpty
                                                  ? firstAvail.first.id
                                                  : null;
                                        });
                                      },
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          const SizedBox(height: 18),
                          Text(
                            HealthcareStrings.t(locale, 'available_time_slots'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: daySlots.length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 2.35,
                            ),
                            itemBuilder: (_, idx) {
                              final slot = daySlots[idx];
                              final isSelected = slot.id == _selectedSlotId;
                              final bg = !slot.isAvailable
                                  ? palette.cardElevated
                                  : isSelected
                                      ? OdSaathiColors.signatureTeal
                                      : palette.card;
                              final fg = !slot.isAvailable
                                  ? palette.textMuted
                                  : isSelected
                                      ? OdSaathiColors.pureWhite
                                      : palette.navActiveText;
                              return InkWell(
                                onTap: slot.isAvailable
                                    ? () => setState(
                                          () => _selectedSlotId = slot.id,
                                        )
                                    : null,
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: bg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? OdSaathiColors.signatureTeal
                                          : palette.border,
                                    ),
                                  ),
                                  child: Text(
                                    slot.localStartLabel,
                                    style: TextStyle(
                                      color: fg,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 18),
                          TextField(
                            controller: _patientNameController,
                            decoration: InputDecoration(
                              labelText: HealthcareStrings.t(
                                locale,
                                'patient_name',
                              ),
                              filled: true,
                              fillColor: palette.card,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(
                                  color: palette.border,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: palette.border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      HealthcareStrings.t(
                                        locale,
                                        'consultation_fee',
                                      ),
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      '₹${widget.location.feeInr}',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 20),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.check_circle_outline,
                                      size: 18,
                                      color: palette.navActiveText,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      HealthcareStrings.t(
                                        locale,
                                        'pay_at_location',
                                      ),
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: palette.navActiveText,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  HealthcareStrings.t(
                                    locale,
                                    'no_online_payment',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            height: 52,
                            child: ElevatedButton(
                              onPressed:
                                  _selectedSlotId == null || _submitting
                                      ? null
                                      : _submitAppointment,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: OdSaathiColors.signatureTeal,
                                foregroundColor: OdSaathiColors.pureWhite,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _submitting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: OdSaathiColors.pureWhite,
                                      ),
                                    )
                                  : Text(
                                      HealthcareStrings.t(
                                        locale,
                                        'request_appointment',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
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

// lib/widgets/working_shift_editor.dart
//
// Reusable schedule editor supporting single-shift and split-shift daily
// sessions (e.g., Morning 09:00 AM - 12:00 PM & Evening 03:00 PM - 09:00 PM).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/working_hours_helper.dart';

/// Renders quick presets (`Single Shift`, `Split Shift`), editable daily
/// session cards with start/end time pickers, and validation feedback.
class WorkingShiftScheduleEditor extends StatelessWidget {
  final List<WorkingShift> shifts;
  final ValueChanged<List<WorkingShift>> onChanged;
  final String? errorText;

  const WorkingShiftScheduleEditor({
    super.key,
    required this.shifts,
    required this.onChanged,
    this.errorText,
  });

  Future<void> _pickTime(
    BuildContext context, {
    required int index,
    required bool isStart,
  }) async {
    final shift = shifts[index];
    final current = WorkingHoursHelper.parseTime(isStart ? shift.start : shift.end) ??
        (isStart ? const TimeOfDay(hour: 9, minute: 0) : const TimeOfDay(hour: 18, minute: 0));
    final picked = await showTimePicker(
      context: context,
      initialTime: current,
    );
    if (picked == null) return;

    final formatted = WorkingHoursHelper.formatTimeOfDay(picked);
    final updated = List<WorkingShift>.from(shifts);
    updated[index] = isStart
        ? updated[index].copyWith(start: formatted)
        : updated[index].copyWith(end: formatted);
    onChanged(updated);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(
                Icons.wb_sunny_outlined,
                size: 16,
                color: Color(0xFF0052CC),
              ),
              label: Text(
                'Single Shift (9–6)',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              backgroundColor: const Color(0xFFEFF6FF),
              onPressed: () => onChanged(
                List<WorkingShift>.from(WorkingHoursHelper.defaultSingleShift()),
              ),
            ),
            ActionChip(
              avatar: const Icon(
                Icons.splitscreen_outlined,
                size: 16,
                color: Color(0xFF059669),
              ),
              label: Text(
                'Split Shift (9–12 & 3–9)',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              backgroundColor: const Color(0xFFECFDF5),
              onPressed: () => onChanged(
                List<WorkingShift>.from(WorkingHoursHelper.defaultSplitShifts()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Daily Operating Sessions (${shifts.length})',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF374151),
                      ),
                    ),
                  ),
                  if (shifts.length < WorkingHoursHelper.maxShiftsPerDay)
                    TextButton.icon(
                      onPressed: () =>
                          onChanged(WorkingHoursHelper.appendNextShift(shifts)),
                      icon: const Icon(Icons.add_circle_outline, size: 16),
                      label: Text(
                        'Add Session',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF0052CC),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < shifts.length; i++) ...[
                Container(
                  margin: EdgeInsets.only(bottom: i < shifts.length - 1 ? 10 : 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            shifts[i].label,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0052CC),
                            ),
                          ),
                          if (shifts.length > 1)
                            GestureDetector(
                              onTap: () {
                                final updated = List<WorkingShift>.from(shifts)
                                  ..removeAt(i);
                                onChanged(updated);
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.delete_outline,
                                    size: 16,
                                    color: Color(0xFFDC2626),
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    'Remove',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      color: const Color(0xFFDC2626),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _TimeSlotButton(
                              caption: 'Opens At',
                              value: shifts[i].start,
                              onTap: () => _pickTime(
                                context,
                                index: i,
                                isStart: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _TimeSlotButton(
                              caption: 'Closes At',
                              value: shifts[i].end,
                              onTap: () => _pickTime(
                                context,
                                index: i,
                                isStart: false,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              if (errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  errorText!,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: const Color(0xFFDC2626),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TimeSlotButton extends StatelessWidget {
  final String caption;
  final String value;
  final VoidCallback onTap;

  const _TimeSlotButton({
    required this.caption,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFD1D5DB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              caption,
              style: GoogleFonts.poppins(
                fontSize: 10.5,
                color: const Color(0xFF6B7280),
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0052CC),
                  ),
                ),
                const Icon(
                  Icons.access_time,
                  size: 15,
                  color: Color(0xFF0052CC),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

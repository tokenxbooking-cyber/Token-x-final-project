// lib/services/working_hours_helper.dart
//
// Helpers for single-shift and split-shift (multi-session) provider schedules.
// Maintains backward compatibility with legacy `{start, end}` maps while
// supporting multiple daily sessions (e.g. Morning 09:00 AM - 12:00 PM and
// Evening 03:00 PM - 09:00 PM).

import 'package:flutter/material.dart';

/// Represents a single contiguous operating session within a day.
class WorkingShift {
  final String label;
  final String start;
  final String end;

  const WorkingShift({
    this.label = 'Session',
    required this.start,
    required this.end,
  });

  factory WorkingShift.fromJson(
    Map<String, dynamic> json, {
    int index = 0,
  }) {
    final rawLabel = json['label']?.toString().trim();
    final rawStart = json['start']?.toString().trim();
    final rawEnd = json['end']?.toString().trim();
    return WorkingShift(
      label: (rawLabel != null && rawLabel.isNotEmpty)
          ? rawLabel
          : defaultLabelForIndex(index),
      start: (rawStart != null && rawStart.isNotEmpty) ? rawStart : '09:00 AM',
      end: (rawEnd != null && rawEnd.isNotEmpty) ? rawEnd : '06:00 PM',
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'start': start,
        'end': end,
      };

  WorkingShift copyWith({
    String? label,
    String? start,
    String? end,
  }) {
    return WorkingShift(
      label: label ?? this.label,
      start: start ?? this.start,
      end: end ?? this.end,
    );
  }

  static String defaultLabelForIndex(int index) {
    switch (index) {
      case 0:
        return 'Morning Session';
      case 1:
        return 'Evening Session';
      case 2:
        return 'Night Session';
      default:
        return 'Session ${index + 1}';
    }
  }
}

class WorkingHoursHelper {
  WorkingHoursHelper._();

  static const int maxShiftsPerDay = 4;

  static List<WorkingShift> defaultSingleShift() => const [
        WorkingShift(
          label: 'Full Day',
          start: '09:00 AM',
          end: '06:00 PM',
        ),
      ];

  static List<WorkingShift> defaultSplitShifts() => const [
        WorkingShift(
          label: 'Morning Session',
          start: '09:00 AM',
          end: '12:00 PM',
        ),
        WorkingShift(
          label: 'Evening Session',
          start: '03:00 PM',
          end: '09:00 PM',
        ),
      ];

  /// Returns a new list with an additional non-overlapping session appended
  /// after the last configured shift, up to [maxShiftsPerDay].
  static List<WorkingShift> appendNextShift(List<WorkingShift> current) {
    if (current.length >= maxShiftsPerDay) {
      return List<WorkingShift>.from(current);
    }
    if (current.isEmpty) {
      return List<WorkingShift>.from(defaultSingleShift());
    }

    final updated = List<WorkingShift>.from(current);
    if (updated.length == 1 && updated[0].label == 'Full Day') {
      updated[0] = updated[0].copyWith(label: 'Morning Session');
    }

    final lastEnd = parseTime(updated.last.end);
    final lastEndMin = lastEnd != null ? toMinutes(lastEnd) : 12 * 60;
    final suggestedStartMin =
        (lastEndMin + 120 <= 21 * 60) ? lastEndMin + 120 : 15 * 60;
    final suggestedEndMin =
        (suggestedStartMin + 240 <= 22 * 60) ? suggestedStartMin + 240 : 21 * 60;

    updated.add(
      WorkingShift(
        label: WorkingShift.defaultLabelForIndex(updated.length),
        start: formatMinutes(suggestedStartMin),
        end: formatMinutes(suggestedEndMin),
      ),
    );
    return updated;
  }

  /// Parses `"09:00 AM"`, `"3:30 PM"`, `"15:30"`, or `"9 AM"` into [TimeOfDay].
  static TimeOfDay? parseTime(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim().toUpperCase();
    if (clean.isEmpty) return null;

    final amPmMatch =
        RegExp(r'^(\d{1,2})(?::(\d{1,2}))?\s*(AM|PM)$').firstMatch(clean);
    if (amPmMatch != null) {
      var h = int.tryParse(amPmMatch.group(1) ?? '');
      final m = int.tryParse(amPmMatch.group(2) ?? '0');
      final period = amPmMatch.group(3)!;
      if (h == null || m == null || h < 1 || h > 12 || m < 0 || m > 59) {
        return null;
      }
      if (period == 'PM' && h != 12) h += 12;
      if (period == 'AM' && h == 12) h = 0;
      return TimeOfDay(hour: h, minute: m);
    }

    final twentyFourMatch =
        RegExp(r'^(\d{1,2}):(\d{1,2})$').firstMatch(clean);
    if (twentyFourMatch != null) {
      final h = int.tryParse(twentyFourMatch.group(1) ?? '');
      final m = int.tryParse(twentyFourMatch.group(2) ?? '');
      if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
        return null;
      }
      return TimeOfDay(hour: h, minute: m);
    }

    return null;
  }

  static int toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  static String formatMinutes(int totalMinutes) {
    final clamped = ((totalMinutes % 1440) + 1440) % 1440;
    final hour24 = clamped ~/ 60;
    final minute = clamped % 60;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final displayHour = hour24 > 12 ? hour24 - 12 : (hour24 == 0 ? 12 : hour24);
    return '${displayHour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')} $period';
  }

  static String formatTimeOfDay(TimeOfDay t) => formatMinutes(toMinutes(t));

  /// Extracts normalized operating sessions from a provider `working_hours`
  /// map. Supports both multi-shift `shifts` lists and legacy `{start, end}`.
  static List<WorkingShift> extractShifts(Map<String, dynamic>? workingHours) {
    if (workingHours == null) {
      return defaultSingleShift();
    }

    final rawShifts = workingHours['shifts'];
    if (rawShifts is List && rawShifts.isNotEmpty) {
      final parsed = <WorkingShift>[];
      for (var i = 0; i < rawShifts.length; i++) {
        final item = rawShifts[i];
        if (item is Map) {
          parsed.add(
            WorkingShift.fromJson(
              Map<String, dynamic>.from(item),
              index: i,
            ),
          );
        }
      }
      if (parsed.isNotEmpty) {
        return parsed;
      }
    }

    final legacyStart = workingHours['start']?.toString().trim();
    final legacyEnd = workingHours['end']?.toString().trim();
    return [
      WorkingShift(
        label: 'Full Day',
        start: (legacyStart != null && legacyStart.isNotEmpty)
            ? legacyStart
            : '09:00 AM',
        end: (legacyEnd != null && legacyEnd.isNotEmpty)
            ? legacyEnd
            : '06:00 PM',
      ),
    ];
  }

  /// Validates that every shift has valid times with end strictly after start,
  /// and that no two shifts overlap. Returns `null` when valid, or an error
  /// message ready for the UI.
  static String? validateShifts(List<WorkingShift> shifts) {
    if (shifts.isEmpty) {
      return 'Add at least one working session.';
    }

    final ranges = <({int start, int end, String label})>[];
    for (var i = 0; i < shifts.length; i++) {
      final shift = shifts[i];
      final startTime = parseTime(shift.start);
      final endTime = parseTime(shift.end);
      final label =
          shift.label.trim().isNotEmpty ? shift.label.trim() : 'Session ${i + 1}';

      if (startTime == null || endTime == null) {
        return 'Enter valid start and end times for $label.';
      }
      final sMin = toMinutes(startTime);
      final eMin = toMinutes(endTime);
      if (eMin <= sMin) {
        return '$label end time must be after its start time.';
      }
      ranges.add((start: sMin, end: eMin, label: label));
    }

    ranges.sort((a, b) => a.start.compareTo(b.start));
    for (var i = 1; i < ranges.length; i++) {
      if (ranges[i].start < ranges[i - 1].end) {
        return '${ranges[i - 1].label} and ${ranges[i].label} overlap. '
            'Keep sessions separate or combine them.';
      }
    }
    return null;
  }

  /// Builds the `providers.working_hours` JSON payload while preserving legacy
  /// top-level `start`/`end` summary keys.
  static Map<String, dynamic> buildWorkingHoursPayload({
    required List<WorkingShift> shifts,
    List<String>? daysOff,
    List<String>? workingDays,
  }) {
    final normalized = (shifts.isEmpty ? defaultSingleShift() : shifts)
        .asMap()
        .entries
        .map((entry) {
      final s = entry.value;
      final parsedStart = parseTime(s.start);
      final parsedEnd = parseTime(s.end);
      return WorkingShift(
        label: s.label.trim().isNotEmpty
            ? s.label.trim()
            : (shifts.length == 1
                ? 'Full Day'
                : WorkingShift.defaultLabelForIndex(entry.key)),
        start: parsedStart != null ? formatTimeOfDay(parsedStart) : s.start.trim(),
        end: parsedEnd != null ? formatTimeOfDay(parsedEnd) : s.end.trim(),
      );
    }).toList(growable: false);

    // Order shifts chronologically so UI & summaries stay intuitive.
    final sorted = List<WorkingShift>.from(normalized)
      ..sort((a, b) {
        final aMin = parseTime(a.start);
        final bMin = parseTime(b.start);
        if (aMin == null || bMin == null) return 0;
        return toMinutes(aMin).compareTo(toMinutes(bMin));
      });

    var earliestStartMin = 24 * 60;
    var latestEndMin = -1;
    for (final s in sorted) {
      final st = parseTime(s.start);
      final et = parseTime(s.end);
      if (st != null && toMinutes(st) < earliestStartMin) {
        earliestStartMin = toMinutes(st);
      }
      if (et != null && toMinutes(et) > latestEndMin) {
        latestEndMin = toMinutes(et);
      }
    }

    final summaryStart = earliestStartMin < 24 * 60
        ? formatMinutes(earliestStartMin)
        : sorted.first.start;
    final summaryEnd =
        latestEndMin >= 0 ? formatMinutes(latestEndMin) : sorted.last.end;

    return <String, dynamic>{
      'start': summaryStart,
      'end': summaryEnd,
      'shifts': sorted.map((s) => s.toJson()).toList(growable: false),
      if (daysOff != null) 'days_off': daysOff,
      if (workingDays != null) 'working_days': workingDays,
    };
  }

  /// Formats all configured daily sessions into a concise display string, e.g.
  /// `"09:00 AM - 12:00 PM · 03:00 PM - 09:00 PM"`.
  static String formatDisplayHours(Map<String, dynamic>? workingHours) {
    final shifts = extractShifts(workingHours);
    return shifts.map((s) => '${s.start} - ${s.end}').join(' · ');
  }

  /// Generates sorted, deduplicated token booking slots across all configured
  /// sessions so break intervals between split shifts have no slots.
  static List<Map<String, dynamic>> generateTimeSlots(
    Map<String, dynamic>? workingHours, {
    int intervalMinutes = 30,
  }) {
    final shifts = extractShifts(workingHours);
    final entries = <({int minute, Map<String, dynamic> slot})>[];
    final seenTimes = <String>{};

    for (final shift in shifts) {
      final startTime = parseTime(shift.start);
      final endTime = parseTime(shift.end);
      if (startTime == null || endTime == null) continue;

      final sTotal = toMinutes(startTime);
      final eTotal = toMinutes(endTime);
      if (eTotal <= sTotal) continue;

      for (var m = sTotal; m < eTotal; m += intervalMinutes) {
        final formatted = formatMinutes(m);
        if (seenTimes.add(formatted)) {
          entries.add((
            minute: m,
            slot: <String, dynamic>{
              'time': formatted,
              'session': shift.label,
              'available': true,
              'booked': false,
            },
          ));
        }
      }
    }

    entries.sort((a, b) => a.minute.compareTo(b.minute));
    if (entries.isNotEmpty) {
      return entries.map((e) => e.slot).toList();
    }

    return const [
      {'time': '09:00 AM', 'session': 'Full Day', 'available': true, 'booked': false},
      {'time': '10:00 AM', 'session': 'Full Day', 'available': true, 'booked': false},
      {'time': '11:00 AM', 'session': 'Full Day', 'available': true, 'booked': false},
      {'time': '02:00 PM', 'session': 'Full Day', 'available': true, 'booked': false},
      {'time': '03:00 PM', 'session': 'Full Day', 'available': true, 'booked': false},
      {'time': '04:00 PM', 'session': 'Full Day', 'available': true, 'booked': false},
    ];
  }
}

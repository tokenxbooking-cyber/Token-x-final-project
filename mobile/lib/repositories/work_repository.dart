// lib/repositories/work_repository.dart
//
// DEPRECATED — these methods referenced non-existent tables (queue_tokens, jobs)
// that were never created in the InsForge schema.
//
// The real queue system is based on the `bookings` table.
// See BookingRepository in lib/services/insforge_repository.dart.
//
// This file is kept as a stub to avoid compilation errors while existing
// references are cleaned up. Do not add new methods here.

class WorkRepository {
  WorkRepository();
  // All methods removed — use BookingRepository instead.
}

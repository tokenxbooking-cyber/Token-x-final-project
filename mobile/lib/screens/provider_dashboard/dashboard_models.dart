// dashboard_models.dart
// Extracted from provider_dashboard_screen.dart for better Dart analyzer performance.
// Smaller files = faster analysis, faster hot reload.

enum DashboardTokenStatus { serving, waiting, completed, held }

class DashboardMockToken {
  final String id, token, name, service, time, phone;
  final bool isPaid;
  DashboardTokenStatus status;

  DashboardMockToken({
    required this.id,
    required this.token,
    required this.name,
    required this.service,
    required this.time,
    required this.phone,
    this.isPaid = true,
    this.status = DashboardTokenStatus.waiting,
  });
}

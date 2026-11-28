import 'package:flutter/material.dart';
import 'provider_dashboard_screen.dart';

/// Legacy ProviderSettingsScreen now redirects to the unified Provider Profile
/// inside ProviderDashboardScreen (initialTab: 4), eliminating redundancy.
class ProviderSettingsScreen extends StatelessWidget {
  const ProviderSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ProviderDashboardScreen(initialTab: 4);
  }
}

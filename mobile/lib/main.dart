import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'firebase_options.dart';
import 'globals.dart';
import 'screens/logo_screen.dart';
import 'screens/role_selection_screen.dart';
import 'services/auth_service.dart';
import 'services/crash_shield_service.dart';
import 'services/env_config.dart';
import 'services/insforge_client.dart';
import 'services/local_storage_helper.dart';
import 'services/network_service.dart';
import 'services/notification_service.dart';
import 'widgets/consumer_safe_fallback.dart';
import 'widgets/offline_error_view.dart';

void main() {
  CrashShieldService.runGuardedBoot(() async {
    WidgetsFlutterBinding.ensureInitialized();

    CrashShieldService.instance.installGlobalHandlers(
      offlineBuilder: (_) => const Material(child: OfflineErrorView()),
      fallbackBuilder: (_) => ConsumerSafeErrorView(
        onHome: () => CrashShieldService.instance.resetToWidget(
          (kDebugMode && kDevelopmentAuthBypass)
              ? const RoleSelectionScreen()
              : const LogoScreen(),
        ),
        onBack: () => CrashShieldService.instance.tryPop(),
      ),
    );

    // Fault-isolated startup initialization so slow or flaky connectivity on
    // cold start never blocks the UI from booting.
    await CrashShieldService.instance.runSafeInit(
      'local_storage',
      () => LocalStorageHelper.init(),
    );
    await CrashShieldService.instance.runSafeInit(
      'crash_log_restore',
      () => CrashShieldService.instance.loadPersistedIncidents(),
    );
    await CrashShieldService.instance.runSafeInit(
      'cached_location',
      () => restoreCachedSearchLocation(),
    );

    // Allow GoogleFonts to fetch font variants dynamically without asset exceptions
    GoogleFonts.config.allowRuntimeFetching = true;

    await CrashShieldService.instance.runSafeInit(
      'firebase',
      () async {
        if (!EnvConfig.hasFirebaseConfig) {
          throw StateError(
            'Missing Firebase compile-time config (--dart-define-from-file=../.env.local)',
          );
        }
        if (Firebase.apps.isEmpty) {
          await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform,
          );
        }
      },
    );

    await CrashShieldService.instance.runSafeInit(
      'supabase',
      () async {
        if (!EnvConfig.hasSupabaseConfig) {
          throw StateError(
            'Missing Supabase compile-time config (--dart-define-from-file=../.env.local)',
          );
        }
        await Supabase.initialize(
          url: kInsforgeUrl,
          anonKey: kInsforgeServiceRoleKey.isNotEmpty
              ? kInsforgeServiceRoleKey
              : kInsforgeAnonKey,
        );
      },
    );

    await CrashShieldService.instance.runSafeInit(
      'auth',
      () => AuthService.initialize(),
    );

    await CrashShieldService.instance.runSafeInit(
      'notifications',
      () => NotificationService().initializePlatformNotifications(),
    );

    NetworkService.instance.startMonitoring();

    runApp(const ProviderScope(child: TokenXApp()));
  });
}

class TokenXApp extends StatefulWidget {
  const TokenXApp({super.key});

  @override
  State<TokenXApp> createState() => _TokenXAppState();
}

class _TokenXAppState extends State<TokenXApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService().onAppForeground();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationService().onAppForeground();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      NotificationService().onAppBackground();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool allowDevBypass = kDebugMode && kDevelopmentAuthBypass;
    return MaterialApp(
      title: 'TokenX',
      navigatorKey: CrashShieldService.instance.navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Poppins',
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0052CC)),
        textTheme: GoogleFonts.poppinsTextTheme(),
        useMaterial3: true,
      ),
      // Only honor kDevelopmentAuthBypass in debug builds.
      home: allowDevBypass ? const RoleSelectionScreen() : const LogoScreen(),
    );
  }
}

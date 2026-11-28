import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/insforge_repository.dart';
import '../models/provider_model.dart';
import '../globals.dart';
import '../services/auth_service.dart';

// --- Repository Providers ---
final providerRepositoryProvider = Provider<ProviderRepository>((ref) {
  return ProviderRepository();
});

// --- State Providers ---

/// Stream of Firebase Auth state changes (safe when Firebase is uninitialized)
final authStateProvider = StreamProvider<User?>((ref) {
  if (!AuthService.isFirebaseReady) {
    return Stream<User?>.value(null);
  }
  return FirebaseAuth.instance.authStateChanges();
});

/// Provides the current authenticated user's ID (null if not signed in).
final currentProviderIdProvider = Provider<String?>((ref) {
  final authUser = ref.watch(authStateProvider).value;
  return authUser?.uid ?? AuthService.currentUser?.id;
});

/// Provides the full ProviderModel for the currently authenticated provider.
/// In dev-bypass mode, loads real data from the DB using the dev provider ID.
final providerProfileProvider = FutureProvider<ProviderModel?>((ref) async {
  final repository = ref.watch(providerRepositoryProvider);

  if (kDevelopmentAuthBypass) {
    // Fetch the real dev provider record from the database
    final data = await repository.getById(kDevProviderId);
    return data != null ? ProviderModel.fromJson(data) : null;
  }

  final profileId = ref.watch(currentProviderIdProvider);
  if (profileId == null) return null;

  final authUser = ref.watch(authStateProvider).value;
  final email = authUser?.email ?? AuthService.currentUser?.email ?? userEmail;

  // Look up the providers table by profile_id with email unification fallback
  final data = await repository.getByProfileId(profileId, email: email);
  return data != null ? ProviderModel.fromJson(data) : null;
});

// NOTE: queueTokensStreamProvider and currentJobsStreamProvider have been
// removed. They referenced non-existent tables (queue_tokens, jobs).
// Queue data now comes from BookingRepository.getProviderQueue().

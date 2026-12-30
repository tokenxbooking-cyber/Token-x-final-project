import 'services/env_config.dart';
import 'services/local_storage_helper.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Global state for the TokenX prototype
// ─────────────────────────────────────────────────────────────────────────────

// Possible values: 'Customer', 'Individual Service Provider'
String selectedRole = 'Customer';

// ── Customer profile fields ───────────────────────────────────────────────────
// First name (populated from profile setup — used for greeting)
String userName = '';

// Full profile (populated from profile setup / edit profile)
String userFullName = '';
String userEmail = '';
String userPhone = '';
String userCity = '';
String userUpiId = ''; // for payment

// Saved addresses
List<Map<String, String>> userSavedAddresses = [];

// Active discovery / booking address (GPS or custom searched address)
double activeSearchLat = 21.2514;
double activeSearchLng = 81.6296;
String activeSearchAddress = '';
String activeSearchShortLabel = 'Detecting location...';
bool isCustomSearchAddress = false;
String activeBookingAddress = '';

void setActiveSearchLocation({
  required double lat,
  required double lng,
  required String address,
  required String shortLabel,
  required bool isCustom,
}) {
  activeSearchLat = lat;
  activeSearchLng = lng;
  activeSearchAddress = address;
  activeSearchShortLabel = shortLabel;
  isCustomSearchAddress = isCustom;
  if (isCustom && address.trim().isNotEmpty) {
    activeBookingAddress = address.trim();
  }

  // Persist to local storage immediately so subsequent app opens restore seamlessly
  LocalStorageHelper.setString('active_search_lat', lat.toString());
  LocalStorageHelper.setString('active_search_lng', lng.toString());
  LocalStorageHelper.setString('active_search_address', address);
  LocalStorageHelper.setString('active_search_short_label', shortLabel);
  LocalStorageHelper.setString('active_search_is_custom', isCustom ? 'true' : 'false');
}

/// Pre-warms the active location from the locally persisted session cache
Future<void> restoreCachedSearchLocation() async {
  try {
    final cachedLat = await LocalStorageHelper.getString('active_search_lat');
    final cachedLng = await LocalStorageHelper.getString('active_search_lng');
    final cachedAddress = await LocalStorageHelper.getString('active_search_address');
    final cachedShortLabel = await LocalStorageHelper.getString('active_search_short_label');
    final cachedIsCustom = await LocalStorageHelper.getString('active_search_is_custom');

    if (cachedLat != null &&
        cachedLng != null &&
        cachedAddress != null &&
        cachedShortLabel != null &&
        cachedShortLabel.isNotEmpty) {
      final lat = double.tryParse(cachedLat);
      final lng = double.tryParse(cachedLng);
      if (lat != null && lng != null && cachedAddress.isNotEmpty) {
        activeSearchLat = lat;
        activeSearchLng = lng;
        activeSearchAddress = cachedAddress;
        activeSearchShortLabel = cachedShortLabel;
        isCustomSearchAddress = (cachedIsCustom == 'true');
        return;
      }
    }

    // Secondary fallback: if user profile has a city saved
    final savedCity = await LocalStorageHelper.getString('user_city');
    if (savedCity != null && savedCity.trim().isNotEmpty) {
      activeSearchAddress = savedCity.trim();
      activeSearchShortLabel = savedCity.trim();
    }
  } catch (_) {}
}

void resetActiveSearchToDefault() {
  activeSearchLat = 21.2514;
  activeSearchLng = 81.6296;
  activeSearchAddress = 'Raipur, Chhattisgarh';
  activeSearchShortLabel = 'Raipur (Current Area)';
  isCustomSearchAddress = false;
  activeBookingAddress = '';
}

// Preferences
bool notificationsEnabled = true;
bool emailNotificationsEnabled = true;
String selectedLanguage = 'English (IN)';

// ─────────────────────────────────────────────────────────────────────────────
// TokenX Customer Booking Fee & Business UPI Configuration
// Customers pay ONLY ₹20 token fee to TokenX; provider service fee is paid
// directly to the provider via their QR/UPI on visit or work completion.
// ─────────────────────────────────────────────────────────────────────────────
const double kCustomerTokenFee = 20.0;
const double kProviderAnnualSubscriptionFee = 99.0;
const int kProviderSubscriptionDurationDays = 365;
const double kProviderMonthlySubscriptionFee = kProviderAnnualSubscriptionFee;

/// Exact-match tester/promotional code for free ₹99/yr plan & ₹20 token fee.
/// Must be entered in CAPITAL letters with no spaces anywhere.
const String kFreePromoCode = 'FREEFORYOU';

/// Legacy provider-only 1-month promo code.
const String kLegacyPromoCode = 'FIRST20';

/// Returns the free provider membership duration (in days) for an exact
/// promo code match without trimming or case conversion, or `null` if invalid.
int? resolveProviderPromoDurationDays(String raw) {
  if (raw == kFreePromoCode) return kProviderSubscriptionDurationDays;
  if (raw == kLegacyPromoCode) return 30;
  return null;
}

/// Validates promo codes strictly for the ₹20 customer booking token fee.
/// Only exact `FREEFORYOU` (CAPITAL letters, zero spaces) waives the fee.
bool isValidBookingFreePromoCode(String raw) => raw == kFreePromoCode;

/// Human-readable label for a resolved promo duration.
String promoDurationLabel(int days) =>
    days >= 365 ? '1 Year Free' : '1 Month Free';

/// Clear validation error shown when a promo code fails strict matching.
/// Intentionally does not reveal the secret promo code value.
String promoValidationErrorMessage(String raw) {
  if (raw.isEmpty) {
    return 'Please enter a promo code.';
  }
  if (RegExp(r'\s').hasMatch(raw)) {
    return 'Spaces are not allowed. Enter the code in CAPITAL letters without spaces.';
  }
  if (raw != raw.toUpperCase()) {
    return 'Enter the promo code in CAPITAL letters only (no lowercase or spaces).';
  }
  return 'Invalid promo code. Please check and try again.';
}
String get kTokenxUpiId =>
    EnvConfig.tokenxUpiId.isNotEmpty ? EnvConfig.tokenxUpiId : 'q533885478@ybl';
String get kTokenxUpiName => EnvConfig.tokenxUpiName.isNotEmpty
    ? EnvConfig.tokenxUpiName
    : 'Token x online';
String get kTokenxUpiMerchantCode => EnvConfig.tokenxUpiMerchantCode;
String get kRazorpayKeyId => EnvConfig.razorpayKeyId.trim();
String get kRazorpayMerchantName =>
    EnvConfig.razorpayMerchantName.trim().isNotEmpty
        ? EnvConfig.razorpayMerchantName.trim()
        : 'Token-X';
String get kRazorpayFunctionsBaseUrl {
  final custom = EnvConfig.razorpayFunctionsBaseUrl.trim();
  if (custom.isNotEmpty) return custom.replaceAll(RegExp(r'/+$'), '');
  final base = EnvConfig.supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  return base.isNotEmpty ? '$base/functions/v1' : '';
}
bool isProviderMembershipPaid = false;
DateTime? providerMembershipExpiryDate;
DateTime? providerMembershipPurchasedDate;
String providerMembershipPlanName = 'TokenX Pro Partner';
double providerMembershipPlanPrice = kProviderAnnualSubscriptionFee;
List<Map<String, dynamic>> providerMembershipHistory = [];

bool get isProviderMembershipActive {
  if (!isProviderMembershipPaid) return false;
  if (providerMembershipExpiryDate == null) return false;
  return providerMembershipExpiryDate!.isAfter(DateTime.now());
}

int get providerMembershipDaysRemaining {
  if (!isProviderMembershipActive || providerMembershipExpiryDate == null) return 0;
  final now = DateTime.now();
  if (now.isAfter(providerMembershipExpiryDate!)) return 0;
  final today = DateTime(now.year, now.month, now.day);
  final expiryDay = DateTime(
    providerMembershipExpiryDate!.year,
    providerMembershipExpiryDate!.month,
    providerMembershipExpiryDate!.day,
  );
  final diff = expiryDay.difference(today).inDays;
  return diff > 0 ? diff : (providerMembershipExpiryDate!.isAfter(now) ? 1 : 0);
}

/// Clears all in-memory and persisted provider membership & subscription
/// state (used on provider deletion, sign-out, or missing provider account).
Future<void> clearProviderMembershipState() async {
  isProviderMembershipPaid = false;
  providerMembershipExpiryDate = null;
  providerMembershipPurchasedDate = null;
  providerMembershipHistory = [];
  try {
    await LocalStorageHelper.setString('provider_membership_paid', 'false');
    await LocalStorageHelper.remove('provider_membership_expiry');
    await LocalStorageHelper.remove('provider_membership_purchased');
    await LocalStorageHelper.remove('provider_membership_history');
    await LocalStorageHelper.remove('provider_membership_promo');
    await LocalStorageHelper.remove('active_provider_id');
  } catch (_) {}
}

// ─────────────────────────────────────────────────────────────────────────────
// DEVELOPMENT BYPASS: Set to true to skip auth screens (logo, login, OTP)
// Set back to FALSE to restore full auth flow before production.
// ─────────────────────────────────────────────────────────────────────────────
const bool kDevelopmentAuthBypass = false;

// ─────────────────────────────────────────────────────────────────────────────
// InsForge Dev Seed IDs
// These correspond to the rows created by database/seed.sql
// Replace with real auth user IDs before production.
// ─────────────────────────────────────────────────────────────────────────────
const String kDevCustomerId = '00000000-0000-0000-0000-000000000001';
// This is the providers table ID for "Dr. Rajesh Verma Clinic" (individual provider seed row)
const String kDevProviderId = '11111111-1111-1111-1111-111111111112';
const String kDevProviderProfileId = '00000000-0000-0000-0000-000000000002';

// ─────────────────────────────────────────────────────────────────────────────
// Map Configuration
// Provider-neutral. Change tile/geocoding/routing URLs here without touching UI.
// ─────────────────────────────────────────────────────────────────────────────

/// Mapbox access token sourced from `--dart-define-from-file=../.env.local`.
const String kMapboxAccessToken = EnvConfig.mapboxAccessToken;

/// Mapbox vector and satellite styles.
const String kMapboxStreetsStyleUrl =
    'https://api.mapbox.com/styles/v1/mapbox/streets-v12?access_token=$kMapboxAccessToken';
const String kMapboxSatelliteHybridStyleUrl =
    'https://api.mapbox.com/styles/v1/mapbox/satellite-streets-v12?access_token=$kMapboxAccessToken';
const String kMapboxOutdoorsStyleUrl =
    'https://api.mapbox.com/styles/v1/mapbox/outdoors-v12?access_token=$kMapboxAccessToken';

/// OpenStreetMap / OpenFreeMap style.
const String kOpenFreeMapStyleUrl =
    'https://tiles.openfreemap.org/styles/liberty';

/// Active map style URL: OpenFreeMap Liberty for fast, guaranteed vector tile loading
/// without Mapbox proprietary URI schemes.
const String kMapStyleUrl = kOpenFreeMapStyleUrl;

/// Attribution text required by Mapbox & OSM.
const String kMapAttribution = '© Mapbox © OpenStreetMap contributors';

/// Nominatim geocoding base URL. Public endpoint — dev/low traffic only.
/// Rate-limited in app to ≤1 req/s via debounce + cache.
/// For production, deploy self-hosted Nominatim or use a commercial geocoder.
const String kGeocodingBaseUrl = 'https://nominatim.openstreetmap.org';

/// OSRM routing base URL. Public demo endpoint — dev/low traffic only.
/// For production, use Stadia Maps routing or self-hosted OSRM/Valhalla.
const String kRoutingBaseUrl = 'https://router.project-osrm.org';

// ─────────────────────────────────────────────────────────────────────────────
// Realtime Tracking / GPS Configuration
// ─────────────────────────────────────────────────────────────────────────────
const int kGpsDistanceFilterMeters = 10;
const int kGpsPublishIntervalSeconds = 3;
const double kGpsMinAccuracyMeters = 50.0;

const double kRouteMinMovementMeters = 50.0;
const int kRouteMinIntervalSeconds = 10;
const int kRouteMaxAgeSeconds = 120; // 2 minutes until marked stale

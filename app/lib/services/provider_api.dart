import '../screens/provider_earnings_screen.dart' show EarningsSummary;
import '../models/provider_models.dart';
import '../models/review_model.dart';
import 'api_client.dart';

/// Typed HTTP client for the provider endpoints.
///
/// Shares the same [ApiClient] instance as [AuthService], so the JWT set at
/// sign-in is automatically attached to every request. All routes hit
/// `/providers/me/*`, so the server resolves ownership from the token — never
/// from a client-supplied provider id.
class ProviderApi {
  ProviderApi._();
  static final ProviderApi instance = ProviderApi._();

  final ApiClient _api = ApiClient();

  /// Exposed so AuthService can share the same instance (see AuthService).
  ApiClient get client => _api;

  // ── Business ──────────────────────────────────────────────────────────────
  Future<ProviderBusinessModel> getMyBusiness() async {
    final json = await _api.get('/providers/me');
    return ProviderBusinessModel.fromApi(json);
  }

  Future<ProviderBusinessModel> createBusiness({
    required String businessName,
    required String categoryId,
    required String phone,
    required String location,
    String? customCategory,
    String? fullAddress,
    Map<String, double>? coords,
    String? description,
    int openTime = 8,
    int closeTime = 20,
    List<Map<String, dynamic>> services = const [],
    List<Map<String, dynamic>> workingHours = const [],
    List<Map<String, dynamic>> daysOff = const [],
  }) async {
    final body = <String, dynamic>{
      'businessName': businessName,
      'categoryId': categoryId,
      'customCategory': customCategory,
      'phone': phone,
      'location': location,
      'fullAddress': fullAddress,
      'coords': coords,
      'description': description,
      'openTime': openTime,
      'closeTime': closeTime,
      'services': services,
      'workingHours': workingHours,
      'daysOff': daysOff,
    };

    // The API's Zod schemas mark optional string fields as `.optional()`,
    // which accepts a missing key but rejects an explicit `null`. Sending
    // `null` for an unset description/logo/cover fails validation, so drop
    // those keys entirely instead.
    body.removeWhere((_, value) => value == null);

    final json = await _api.post('/providers/me', body: body);
    return ProviderBusinessModel.fromApi(json);
  }

  Future<ProviderBusinessModel> updateBusiness({
    String? businessName,
    String? categoryId,
    String? phone,
    String? description,
    String? cancellationPolicy,
    String? location,
    bool? instantBooking,
    bool? acceptingBookings,
    int? capacity,
    DepositSetting? deposit,
    int? cancelWindowHours,
    Map<String, double>? coords,
  }) async {
    final json = await _api.patch(
      '/providers/me',
      body: {
        'businessName': ?businessName,
        'categoryId': ?categoryId,
        'phone': ?phone,
        'description': ?description,
        'cancellationPolicy': ?cancellationPolicy,
        'location': ?location,
        'instantBooking': ?instantBooking,
        'acceptingBookings': ?acceptingBookings,
        'capacity': ?capacity,
        'deposit': ?deposit?.toApi(),
        'cancelWindowHours': ?cancelWindowHours,
        'coords': ?coords,
      },
    );
    return ProviderBusinessModel.fromApi(json);
  }

  /// The spot in a pasted Google Maps link (or "lat, lng"), read by the
  /// server, which follows Google's short links.
  Future<({double lat, double lng})> spotFromMapsLink(String mapsLink) async {
    final json = await _api.post('/maps/spot', body: {'mapsLink': mapsLink});
    return (
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
    );
  }

  /// Turns the loyalty card on ([every] visits = [reward]) or off (nulls).
  Future<ProviderBusinessModel> setLoyalty(int? every, String? reward) async {
    final json = await _api.patch(
      '/providers/me',
      body: {
        'loyalty': every == null || reward == null
            ? null
            : {'every': every, 'reward': reward},
      },
    );
    return ProviderBusinessModel.fromApi(json);
  }

  /// The travel fee added to every home visit, in birr.
  Future<ProviderBusinessModel> setHomeFee(int feeETB) async {
    final json = await _api.patch(
      '/providers/me',
      body: {'homeFeeETB': feeETB},
    );
    return ProviderBusinessModel.fromApi(json);
  }

  /// Come-back reminders after [weeks], or off with null.
  Future<ProviderBusinessModel> setComeBack(int? weeks) async {
    final json = await _api.patch(
      '/providers/me',
      body: {'comeBackWeeks': weeks},
    );
    return ProviderBusinessModel.fromApi(json);
  }

  // ── Earnings ──

  /// The business's share of deposits paid this week, or this month.
  Future<EarningsSummary> getEarnings({required bool month}) async =>
      EarningsSummary.fromApi(
        await _api.get(
          '/providers/me/earnings?range=${month ? 'month' : 'week'}',
        ),
      );

  // ── Payouts ───────────────────────────────────────────────────────────────

  Future<PayoutInfo> getPayout() async =>
      PayoutInfo.fromApi(await _api.get('/providers/me/payout'));

  Future<PayoutInfo> setPayout({
    required String bankSlug,
    required String accountNumber,
    required String accountName,
  }) async => PayoutInfo.fromApi(
    await _api.put(
      '/providers/me/payout',
      body: {
        'bankSlug': bankSlug,
        'accountNumber': accountNumber,
        'accountName': accountName,
      },
    ),
  );

  Future<List<PayoutBank>> listPayoutBanks() async {
    final json = await _api.get('/payments/banks');
    return (json['banks'] as List)
        .cast<Map<String, dynamic>>()
        .map(PayoutBank.fromApi)
        .toList();
  }

  // ── Services ──────────────────────────────────────────────────────────────
  Future<List<ProviderServiceModel>> listServices() async {
    final json = await _api.get('/providers/me/services');
    final list = (json['services'] as List).cast<Map<String, dynamic>>();
    return list.map(ProviderServiceModel.fromApi).toList();
  }

  Future<ProviderServiceModel> createService({
    required String name,
    required int durationMins,
    required double priceETB,
    bool isActive = true,
    bool isPremium = false,
    List<String> included = const <String>[],
    bool atHome = false,
  }) async {
    final json = await _api.post(
      '/providers/me/services',
      body: {
        'name': name,
        'durationMins': durationMins,
        'priceETB': priceETB,
        'isActive': isActive,
        'isPremium': isPremium,
        'included': included,
        'atHome': atHome,
      },
    );
    return ProviderServiceModel.fromApi(json);
  }

  Future<ProviderServiceModel> updateService(
    String id, {
    String? name,
    int? durationMins,
    double? priceETB,
    bool? isActive,
    bool? isPremium,
    List<String>? included,
    bool? atHome,
  }) async {
    final json = await _api.patch(
      '/providers/me/services/$id',
      body: {
        'name': ?name,
        'durationMins': ?durationMins,
        'priceETB': ?priceETB,
        'isActive': ?isActive,
        'isPremium': ?isPremium,
        'included': ?included,
        'atHome': ?atHome,
      },
    );
    return ProviderServiceModel.fromApi(json);
  }

  Future<void> deleteService(String id) async {
    await _api.delete('/providers/me/services/$id');
  }

  // ── Availability ──────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> getAvailability() async {
    return _api.get('/providers/me/availability');
  }

  Future<void> updateAvailability({
    required List<Map<String, dynamic>> workingHours,
    required List<Map<String, dynamic>> daysOff,
  }) async {
    await _api.put(
      '/providers/me/availability',
      body: {'workingHours': workingHours, 'daysOff': daysOff},
    );
  }

  // ── Bookings ──────────────────────────────────────────────────────────────
  /// Lists all bookings for the provider's business, optionally filtered.
  Future<List<ProviderAppointmentModel>> listBookings({
    String? status,
    String? from,
    String? to,
  }) async {
    final qs = <String>[];
    if (status != null) qs.add('status=$status');
    if (from != null) qs.add('from=$from');
    if (to != null) qs.add('to=$to');
    final path = qs.isEmpty
        ? '/providers/me/bookings'
        : '/providers/me/bookings?${qs.join('&')}';
    final json = await _api.get(path);
    final list = (json['bookings'] as List).cast<Map<String, dynamic>>();
    return list.map(ProviderAppointmentModel.fromApi).toList();
  }

  /// Updates one booking's status. Returns the updated appointment.
  Future<ProviderAppointmentModel> updateBookingStatus(
    String id,
    ProviderAppointmentStatus status, {
    String? reason,
  }) async {
    final json = await _api.patch(
      '/providers/me/bookings/$id',
      body: {'status': status.apiValue, 'reason': ?reason},
    );
    return ProviderAppointmentModel.fromApi(json);
  }

  /// Adds someone who walked in; their seat is blocked for online booking.
  Future<ProviderAppointmentModel> addWalkIn({
    required String serviceId,
    DateTime? startsAt,
    String? name,
    String? phone,
  }) async {
    final json = await _api.post(
      '/providers/me/walk-ins',
      body: {
        'serviceId': serviceId,
        'startsAt': ?startsAt?.toUtc().toIso8601String(),
        'name': ?name,
        'phone': ?phone,
      },
    );
    return ProviderAppointmentModel.fromApi(json);
  }

  /// Answers a review in public. The server allows one reply per review.
  Future<ReviewModel> replyToReview(String reviewId, String reply) async {
    final json = await _api.post(
      '/providers/me/reviews/$reviewId/reply',
      body: {'reply': reply},
    );
    return ReviewModel.fromApi(json);
  }

  // ── Photos (multipart; the server re-encodes and strips camera data) ──────

  Future<ProviderBusinessModel> setCover(
    List<int> bytes,
    String filename,
  ) async => ProviderBusinessModel.fromApi(
    await _api.upload('PUT', '/providers/me/cover', bytes, filename),
  );

  Future<ProviderBusinessModel> addGalleryPhoto(
    List<int> bytes,
    String filename,
  ) async => ProviderBusinessModel.fromApi(
    await _api.upload('POST', '/providers/me/gallery', bytes, filename),
  );

  /// Removes a gallery photo by its address (the last part is its name).
  Future<ProviderBusinessModel> removeGalleryPhoto(String url) async =>
      ProviderBusinessModel.fromApi(
        await _api.delete(
          '/providers/me/gallery/${Uri.parse(url).pathSegments.last}',
        ),
      );
}

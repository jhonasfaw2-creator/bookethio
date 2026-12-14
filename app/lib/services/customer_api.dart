import '../models/json_utils.dart';
import '../models/booking_models.dart';
import '../models/category_model.dart';
import '../models/review_model.dart';
import '../models/availability_models.dart';
import '../models/service_model.dart';
import '../models/service_provider_model.dart';
import 'api_client.dart';

/// Typed HTTP client for public + customer-facing endpoints.
///
/// Public reads (`/providers`, `/providers/:id`, `/categories`) don't require
/// a token. Customer writes (`/bookings`, `/me/bookings`) use the auth token
/// already primed on the shared [ApiClient] by [AuthService].
class CustomerApi {
  CustomerApi._();
  static final CustomerApi instance = CustomerApi._();

  final ApiClient _api = ApiClient();

  // ── Public reads ──────────────────────────────────────────────────────────

  Future<List<CategoryModel>> listCategories() async {
    final json = await _api.get('/categories');
    final list = (json['categories'] as List).cast<Map<String, dynamic>>();
    return list.map(CategoryModel.fromApi).toList();
  }

  Future<ProviderListResult> listProviders({
    String? query,
    String? categoryId,
    String? location,
    String? near,
    bool atHome = false,
    String sort = 'recent',
    int limit = 20,
    int offset = 0,
  }) async {
    final qs = <String>[
      'sort=$sort',
      'limit=$limit',
      'offset=$offset',
      if (query != null && query.isNotEmpty) 'q=${Uri.encodeComponent(query)}',
      if (categoryId != null) 'category=${Uri.encodeComponent(categoryId)}',
      if (location != null) 'location=${Uri.encodeComponent(location)}',
      if (near != null) 'near=$near',
      if (atHome) 'atHome=true',
    ];
    final json = await _api.get('/providers?${qs.join('&')}');
    final list = (json['providers'] as List).cast<Map<String, dynamic>>();
    return ProviderListResult(
      providers: list.map(ServiceProviderModel.fromApi).toList(),
      total: json['total'] == null
          ? list.length
          : parseInt(json['total'], fallback: list.length),
    );
  }

  /// The business behind a share link.
  Future<ServiceProviderModel> getProviderBySlug(String slug) async {
    final json = await _api.get(
      '/providers/by-slug/${Uri.encodeComponent(slug)}',
    );
    return ServiceProviderModel.fromDetailApi(json);
  }

  Future<ServiceProviderModel> getProviderDetail(String id) async {
    final json = await _api.get('/providers/$id');
    return ServiceProviderModel.fromDetailApi(json);
  }

  Future<(ServiceProviderModel, List<ServiceModel>)> getProviderCatalog(
    String id,
  ) async {
    final json = await _api.get('/providers/$id');
    final services = (json['services'] as List)
        .cast<Map<String, dynamic>>()
        .map(ServiceModel.fromApi)
        .toList();
    return (ServiceProviderModel.fromDetailApi(json), services);
  }

  Future<List<ServiceModel>> getProviderServices(String id) async {
    final json = await _api.get('/providers/$id');
    final list = (json['services'] as List).cast<Map<String, dynamic>>();
    return list.map(ServiceModel.fromApi).toList();
  }

  // ── Customer bookings ─────────────────────────────────────────────────────

  Future<CustomerBookingModel> createBooking({
    required String providerId,
    required String serviceId,
    required DateTime scheduledAt,
    String? notes,
    String? idempotencyKey,
    int partySize = 1,
    String? homeAddress,
    double? homeLat,
    double? homeLng,
  }) async {
    final json = await _api.post(
      '/bookings',
      body: {
        'providerId': providerId,
        'serviceId': serviceId,
        'scheduledAt': scheduledAt.toUtc().toIso8601String(),
        'notes': ?notes,
        if (partySize > 1) 'partySize': partySize,
        if (homeAddress != null)
          'atHome': {'address': homeAddress, 'lat': ?homeLat, 'lng': ?homeLng},
      },
      headers: {'Idempotency-Key': ?idempotencyKey},
    );
    return CustomerBookingModel.fromApi(json);
  }

  Future<ProviderAvailabilityModel> getProviderAvailability({
    required String providerId,
    required String serviceId,
    int days = 14,
    int party = 1,
  }) async {
    final json = await _api.get(
      '/providers/$providerId/availability?serviceId=${Uri.encodeComponent(serviceId)}&days=$days&party=$party',
    );
    return ProviderAvailabilityModel.fromApi(json);
  }

  Future<List<CustomerBookingModel>> listMyBookings() async {
    final json = await _api.get('/me/bookings');
    final list = (json['bookings'] as List).cast<Map<String, dynamic>>();
    return list.map(CustomerBookingModel.fromApi).toList();
  }

  Future<CustomerBookingModel> cancelBooking(
    String id, {
    String? reason,
  }) async {
    final json = await _api.patch(
      '/me/bookings/$id',
      body: {'status': 'CANCELLED', 'reason': ?reason},
    );
    return CustomerBookingModel.fromApi(json);
  }

  Future<CustomerBookingModel> rescheduleBooking(
    String id,
    DateTime scheduledAt,
  ) async {
    final json = await _api.patch(
      '/me/bookings/$id',
      body: {'scheduledAt': scheduledAt.toUtc().toIso8601String()},
    );
    return CustomerBookingModel.fromApi(json);
  }

  // ── Deposits ──────────────────────────────────────────────────────────────

  /// Ways to pay the server has turned on: "chapa", "telebirr", "mock".
  Future<List<String>> listPaymentMethods() async {
    final json = await _api.get('/payments/methods');
    return (json['methods'] as List).cast<String>();
  }

  /// Starts (or resumes) paying a held booking's deposit. Calling it again
  /// returns the same checkout.
  Future<PaymentCheckout> startPayment(String bookingId, String method) async {
    final json = await _api.post(
      '/me/bookings/$bookingId/pay',
      body: {'method': method},
    );
    return PaymentCheckout(
      checkoutUrl: json['checkoutUrl'] as String,
      amountETB: parseDouble(json['amountETB']),
      payBy: DateTime.parse(json['payBy'] as String).toLocal(),
    );
  }

  /// Asks the server to check with the payment company now, and returns the
  /// booking as it stands after that.
  Future<CustomerBookingModel> checkPayment(String bookingId) async {
    final json = await _api.post('/me/bookings/$bookingId/payment/check');
    return CustomerBookingModel.fromApi(json);
  }

  /// Says the customer was not a no-show; an admin decides (decision 28).
  Future<CustomerBookingModel> disputeNoShow(
    String bookingId,
    String reason,
  ) async {
    final json = await _api.post(
      '/me/bookings/$bookingId/dispute',
      body: {'reason': reason},
    );
    return CustomerBookingModel.fromApi(json);
  }

  // ── Reviews ───────────────────────────────────────────────────────────────

  /// A business's reviews, newest first. Public.
  /// Offers running now at businesses customers can see (Home rail).
  Future<List<ProviderOffer>> listOffers() async {
    final json = await _api.get('/offers');
    return ((json['offers'] as List?) ?? const <Object>[])
        .cast<Map<String, dynamic>>()
        .map(ProviderOffer.fromApi)
        .toList();
  }

  /// Reports a review as offensive, spam or sharing personal details.
  Future<void> reportReview(String reviewId, String reason) async {
    await _api.post('/reviews/$reviewId/report', body: {'reason': reason});
  }

  Future<List<ReviewModel>> listProviderReviews(
    String providerId, {
    int limit = 20,
  }) async {
    final json = await _api.get('/providers/$providerId/reviews?limit=$limit');
    final list = (json['reviews'] as List).cast<Map<String, dynamic>>();
    return list.map(ReviewModel.fromApi).toList();
  }

  /// Rates a completed visit. Throws [ApiException] with `NOT_REVIEWABLE`
  /// or `ALREADY_REVIEWED` when the server refuses.
  Future<ReviewModel> reviewBooking(
    String bookingId, {
    required int rating,
    String? comment,
  }) async {
    final json = await _api.post(
      '/bookings/$bookingId/review',
      body: {'rating': rating, 'comment': ?comment},
    );
    return ReviewModel.fromApi(json);
  }
}

/// Where to send the customer to pay a deposit.
class PaymentCheckout {
  const PaymentCheckout({
    required this.checkoutUrl,
    required this.amountETB,
    required this.payBy,
  });

  final String checkoutUrl;
  final double amountETB;
  final DateTime payBy;
}

/// Simple container so callers get both the page and the total count.
class ProviderListResult {
  final List<ServiceProviderModel> providers;
  final int total;

  const ProviderListResult({required this.providers, required this.total});
}

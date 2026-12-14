import 'json_utils.dart';

import 'package:flutter/material.dart';

import 'availability_models.dart';
import 'category_model.dart';
import 'service_model.dart';
import 'service_provider_model.dart';
import '../design_system/bota_icons.dart';

/// Lifecycle state shown in the customer's bookings list.
enum BookingStatus {
  /// Booked, but the deposit isn't paid yet: the time is held for a few
  /// minutes and released if nobody pays.
  awaitingPayment,
  upcoming,
  pending,
  confirmed,
  completed,
  cancelled,

  /// The business said no to the request.
  declined,

  /// The business didn't answer the request in time.
  expired,
}

/// Statuses the Bookings tab lists under "Upcoming".
const Set<BookingStatus> upcomingStatuses = <BookingStatus>{
  BookingStatus.awaitingPayment,
  BookingStatus.upcoming,
  BookingStatus.pending,
  BookingStatus.confirmed,
};

/// Statuses the Bookings tab lists under "Cancelled": requests that ended
/// without a visit, whoever ended them.
const Set<BookingStatus> endedStatuses = <BookingStatus>{
  BookingStatus.cancelled,
  BookingStatus.declined,
  BookingStatus.expired,
};

/// How many bookings are still to come — the badge on "Booking history".
int upcomingCount(Iterable<CustomerBookingModel> bookings) =>
    bookings.where((b) => upcomingStatuses.contains(b.status)).length;

/// A refund of the deposit, as the server reports it.
enum RefundState { pending, done, failed }

@immutable
final class DepositRefund {
  const DepositRefund({required this.amountETB, required this.state});

  final double amountETB;
  final RefundState state;

  factory DepositRefund.fromApi(Map<String, dynamic> json) => DepositRefund(
    amountETB: parseDouble(json['amountETB']),
    state: switch (json['status']) {
      'done' => RefundState.done,
      'failed' => RefundState.failed,
      _ => RefundState.pending,
    },
  );
}

/// How an admin decided the customer's no-show dispute.
enum DisputeState { open, refunded, rejected }

/// A paid booking the business marked a no-show (BOTA decision 28): the
/// customer may dispute it once, until [disputeBy].
@immutable
final class NoShowInfo {
  const NoShowInfo({
    required this.disputeBy,
    required this.canDispute,
    this.dispute,
  });

  final DateTime disputeBy;
  final bool canDispute;
  final DisputeState? dispute;

  factory NoShowInfo.fromApi(Map<String, dynamic> json) => NoShowInfo(
    disputeBy: DateTime.parse(json['disputeBy'] as String).toLocal(),
    canDispute: json['canDispute'] == true,
    dispute: switch (json['dispute']) {
      'open' => DisputeState.open,
      'refunded' => DisputeState.refunded,
      'rejected' => DisputeState.rejected,
      _ => null,
    },
  );
}

/// The deposit on a booking (BOTA decision 24): paid upfront to confirm,
/// kept by the business on a late cancel or a no-show.
@immutable
final class DepositInfo {
  const DepositInfo({
    required this.amountETB,
    required this.payAtBusinessETB,
    required this.paid,
    required this.freeCancelUntil,
    required this.canMove,
    this.payBy,
    this.refund,
    this.noShow,
  });

  final double amountETB;

  /// What is left to pay at the business.
  final double payAtBusinessETB;

  /// While waiting for payment: pay before this or the time is released.
  final DateTime? payBy;
  final bool paid;

  /// Cancel before this to get the deposit back.
  final DateTime freeCancelUntil;

  /// A paid booking may be moved once, before [freeCancelUntil].
  final bool canMove;
  final DepositRefund? refund;

  /// Set when the business marked the booking a no-show.
  final NoShowInfo? noShow;

  /// True while a cancel would still return the deposit.
  bool freeCancelAt(DateTime now) => now.isBefore(freeCancelUntil);

  factory DepositInfo.fromApi(Map<String, dynamic> json) => DepositInfo(
    amountETB: parseDouble(json['amountETB']),
    payAtBusinessETB: parseDouble(json['payAtBusinessETB']),
    payBy: json['payBy'] == null
        ? null
        : DateTime.parse(json['payBy'] as String).toLocal(),
    paid: json['paid'] == true,
    freeCancelUntil: DateTime.parse(
      json['freeCancelUntil'] as String,
    ).toLocal(),
    canMove: json['canMove'] == true,
    refund: json['refund'] == null
        ? null
        : DepositRefund.fromApi(json['refund'] as Map<String, dynamic>),
    noShow: json['noShow'] is Map<String, dynamic>
        ? NoShowInfo.fromApi(json['noShow'] as Map<String, dynamic>)
        : null,
  );
}

/// UI-ready customer booking record.
///
/// This model intentionally contains no payment or repository behavior. A
/// booking data source can replace the demo records without changing the
/// bookings screen contract.
@immutable
final class CustomerBookingModel {
  const CustomerBookingModel({
    required this.id,
    required this.provider,
    required this.service,
    required this.date,
    required this.slot,
    required this.status,
    this.reference,
    this.customerName,
    this.canCancel = false,
    this.canReschedule = false,
    this.canReview = false,
    this.myRating,
    this.deposit,
    this.cancelledByBusiness,
    this.cancelReason,
    this.partySize = 1,
    this.homeAddress,
  });

  /// People in the booking.
  final int partySize;

  /// A home visit: where the business comes. Null at the business.
  final String? homeAddress;

  final String id;
  final ServiceProviderModel provider;
  final ServiceModel service;
  final DateTime date;
  final TimeSlotModel slot;
  final BookingStatus status;

  /// The server's booking reference, e.g. "BE-7KQ2MX". Null on demo records.
  final String? reference;

  /// Who the appointment is for — shown on the provider dashboard's
  /// appointment list. Null on older demo records renders as "Customer".
  final String? customerName;

  final bool canCancel;
  final bool canReschedule;

  /// A completed visit from the last 30 days that hasn't been rated yet.
  final bool canReview;

  /// The stars this customer gave the visit, once rated.
  final int? myRating;

  /// The deposit, when the business asks for one; null otherwise.
  final DepositInfo? deposit;

  /// For a cancelled or declined booking: true when the business did it,
  /// false when the customer did; null otherwise.
  final bool? cancelledByBusiness;

  /// Why it was cancelled or declined, as that side said.
  final String? cancelReason;

  /// Booked but not paid yet: the customer still has to pay to keep it.
  bool get needsPayment => status == BookingStatus.awaitingPayment;

  /// The business marked it a no-show and the customer may still say so.
  bool get canDispute => deposit?.noShow?.canDispute == true;

  /// Builds from the API's booking shape. The API returns provider and
  /// service summaries; the model's `ServiceProviderModel` and `ServiceModel`
  /// are reconstructed with the minimum fields the bookings UI renders.
  factory CustomerBookingModel.fromApi(Map<String, dynamic> json) {
    final provider = json['provider'] as Map<String, dynamic>;
    final service = json['service'] as Map<String, dynamic>;

    final DateTime scheduled = DateTime.parse(
      json['scheduledAt'] as String,
    ).toLocal();
    final DateTime dateOnly = DateTime(
      scheduled.year,
      scheduled.month,
      scheduled.day,
    );

    final String status = json['status'] as String;
    final DepositInfo? deposit = json['deposit'] == null
        ? null
        : DepositInfo.fromApi(json['deposit'] as Map<String, dynamic>);

    return CustomerBookingModel(
      id: json['id'] as String,
      reference: json['reference'] as String?,
      provider: ServiceProviderModel(
        id: provider['id'] as String,
        name: provider['name'] as String,
        imageUrl: null,
        isVerified: true,
        rating: 0,
        reviewCount: 0,
        location: provider['location'] as String? ?? '',
        phone: provider['phone'] as String?,
        fullAddress: provider['address'] as String?,
        lat: ((provider['coords'] as Map<String, dynamic>?)?['lat'] as num?)
            ?.toDouble(),
        lng: ((provider['coords'] as Map<String, dynamic>?)?['lng'] as num?)
            ?.toDouble(),
        startingPriceETB: 0,
        category: const CategoryModel(
          id: 'other',
          titleEn: 'Business',
          titleAm: '',
          icon: BotaIcons.storefrontFill,
        ),
      ),
      service: ServiceModel(
        id: service['id'] as String,
        name: service['name'] as String,
        durationMinutes: parseInt(service['durationMinutes']),
        description: null,
        priceETB: (parseDouble(json['priceETB'])),
      ),
      date: dateOnly,
      slot: TimeSlotModel(
        id: '${json['id']}_slot',
        hour: scheduled.hour,
        minute: scheduled.minute,
        isAvailable: false,
      ),
      status: switch (status) {
        'awaiting_payment' => BookingStatus.awaitingPayment,
        'pending' => BookingStatus.pending,
        'confirmed' => BookingStatus.confirmed,
        'completed' => BookingStatus.completed,
        'cancelled' => BookingStatus.cancelled,
        'declined' => BookingStatus.declined,
        'expired' => BookingStatus.expired,
        _ => BookingStatus.upcoming,
      },
      canCancel:
          status == 'awaiting_payment' ||
          status == 'upcoming' ||
          status == 'pending' ||
          status == 'confirmed',
      // A paid booking moves once, early enough; the server says when.
      canReschedule:
          status == 'pending' ||
          (status == 'confirmed' && (deposit == null || deposit.canMove)),
      deposit: deposit,
      cancelledByBusiness: switch (json['cancelledBy']) {
        'business' => true,
        'you' => false,
        _ => null,
      },
      cancelReason: json['cancelReason'] as String?,
      partySize: (json['partySize'] as num?)?.toInt() ?? 1,
      homeAddress:
          (json['atHome'] as Map<String, dynamic>?)?['address'] as String?,
      canReview: json['canReview'] == true,
      myRating: (json['review'] as Map<String, dynamic>?)?['rating'] as int?,
    );
  }

  /// "Selam T." or the neutral fallback when a record predates the
  /// customer-name field.
  String get customerLabel => customerName ?? 'Customer';

  String get formattedDate {
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String get formattedPrice => service.formattedPrice.replaceFirst('From ', '');
  String get formattedDuration => service.formattedDuration;
}

/// A customer's pending booking selection — service + provider + date +
/// time. This is the exact payload a booking repository will receive when
/// the backend lands (§24); until then the confirmation screen renders it.
@immutable
final class BookingDraftModel {
  const BookingDraftModel({
    required this.service,
    required this.provider,
    required this.date,
    required this.slot,
    this.partySize = 1,
    this.homeAddress,
    this.homeLat,
    this.homeLng,
  });

  /// People coming together.
  final int partySize;

  /// A home visit's address; null at the business.
  final String? homeAddress;
  final double? homeLat;
  final double? homeLng;

  bool get atHome => homeAddress != null;

  /// Price per person × people, plus the travel fee for a home visit.
  double get totalETB =>
      service.priceETB * partySize + (atHome ? provider.homeFeeETB : 0);

  /// The bookable service being reserved.
  final ServiceModel service;

  /// The business providing [service].
  final ServiceProviderModel provider;

  /// Calendar day of the booking (date-only semantics — keep local
  /// midnight when constructing).
  final DateTime date;

  /// The selected time slot on [date]. Must be an available slot — the
  /// booking screen only emits those.
  final TimeSlotModel slot;

  /// "Tuesday, Sep 22" summary copy. Kept Latin-format for both locales for
  /// this milestone; Amharic calendar rendering lands with l10n (§3.3).
  String get formattedDate {
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const List<String> weekdays = <String>[
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} '
        '${date.day}';
  }

  /// "2:30 PM" chip copy, delegated from the slot.
  String get formattedTime => slot.formattedTime;

  /// "45 min" / "1 hr 15 min", delegated from the service.
  String get formattedDuration => service.formattedDuration;

  /// "ETB 350" with thousands grouping: the whole booking's price.
  String get formattedPrice =>
      partySize == 1 && !atHome ? service.formattedPrice : formatEtb(totalETB);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BookingDraftModel &&
          other.service == service &&
          other.provider == provider &&
          other.date == date &&
          other.slot == slot;

  @override
  int get hashCode => Object.hash(service, provider, date, slot);

  @override
  String toString() =>
      'BookingDraftModel(${service.name}, '
      '${provider.name}, $formattedDate $formattedTime)';
}

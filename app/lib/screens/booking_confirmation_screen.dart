import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/booking_models.dart';
import '../models/service_model.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../services/idempotency_key.dart';
import '../widgets/verified_badge.dart';
import 'pay_deposit_screen.dart';

/// Booking confirmation screen (§20): review summary → success.
///
/// Phase 1 renders the full booking summary — business, service, date &
/// time, duration, ETB price, location, customer info — with a sticky
/// **Confirm Booking** action and an affordance to go back and change the
/// selected date/time (a plain pop: the booking screen underneath keeps
/// its selection state, so the customer lands exactly where they left).
///
/// Phase 2 is the polished **Booking Successful** state: confirmation
/// message, booking details, reference number, and the two exits —
/// "View My Booking" and "Back to Home".
///
/// When the business asks for a deposit, booking holds the time and opens
/// [PayDepositScreen]; paying confirms the booking (BOTA decision 25).
class BookingConfirmationScreen extends StatefulWidget {
  const BookingConfirmationScreen({
    super.key,
    required this.draft,
    this.customerName = '',
    this.customerPhone = '',
    this.onConfirm,
    this.onViewBooking,
    this.onBackToHome,
    this.payDeposit,
  });

  /// Opens the pay step for a held booking; returns the booking once paid,
  /// or null if the customer left without paying. Tests replace it.
  final Future<CustomerBookingModel?> Function(
    BuildContext context,
    CustomerBookingModel booking,
  )?
  payDeposit;

  /// The complete booking selection to confirm.
  final BookingDraftModel draft;

  /// Customer identity display fields.
  final String customerName;
  final String customerPhone;

  /// Called when the customer confirms; returns the database booking.
  final Future<CustomerBookingModel> Function(BookingDraftModel draft)?
  onConfirm;

  /// Invoked by "View My Booking" — the host navigates to the Bookings tab.
  final VoidCallback? onViewBooking;

  /// Invoked by "Back to Home" — the host navigates to the Home tab.
  final VoidCallback? onBackToHome;

  @override
  State<BookingConfirmationScreen> createState() =>
      _BookingConfirmationScreenState();
}

class _BookingConfirmationScreenState extends State<BookingConfirmationScreen> {
  bool _submitting = false;
  String? _reference;
  String? _submitError;
  bool _pendingApproval = false;

  /// Booked, but the customer left the pay step: the time is only held.
  DateTime? _heldUntil;

  /// One key per booking attempt, reused if the connection drops so a retry
  /// gets the same booking back instead of a second one.
  String _attemptKey = newIdempotencyKey();

  bool get _isAmharic => Localizations.localeOf(context).languageCode == 'am';

  Future<void> _handleConfirm() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    CustomerBookingModel? booking;
    try {
      final handler = widget.onConfirm;
      if (handler != null) {
        booking = await handler(widget.draft);
      } else {
        final draft = widget.draft;
        final scheduledAt = DateTime.parse(draft.slot.id);
        booking = await CustomerApi.instance.createBooking(
          providerId: draft.provider.id,
          serviceId: draft.service.id,
          scheduledAt: scheduledAt,
          idempotencyKey: _attemptKey,
        );
      }
    } on ApiException catch (error) {
      if (!keepKeyAfter(error.code)) _attemptKey = newIdempotencyKey();
      if (mounted) {
        setState(() {
          _submitError =
              error.code == 'SLOT_TAKEN' || error.code == 'SLOT_UNAVAILABLE'
              ? 'That time is no longer available. Go back and choose another slot.'
              : error.message;
        });
      }
    } on Exception {
      if (mounted) {
        setState(() => _submitError = 'Booking failed. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }

    if (booking == null || !mounted) return;

    if (booking.needsPayment) {
      final open = widget.payDeposit ?? _openPayStep;
      final CustomerBookingModel? paid = await open(context, booking);
      if (!mounted) return;
      if (paid == null) {
        setState(() {
          _heldUntil = booking!.deposit?.payBy;
          _reference = booking.reference ?? booking.id;
        });
        return;
      }
      booking = paid;
    }

    setState(() {
      _pendingApproval = booking!.status == BookingStatus.pending;
      _reference = booking.reference ?? booking.id;
    });
  }

  static Future<CustomerBookingModel?> _openPayStep(
    BuildContext context,
    CustomerBookingModel booking,
  ) => Navigator.of(context).push<CustomerBookingModel>(
    MaterialPageRoute<CustomerBookingModel>(
      builder: (_) => PayDepositScreen(booking: booking),
    ),
  );

  void _handleChangeDateTime() {
    // Pop back to the booking screen — its state (selected day, selected
    // slot) is alive underneath, so the customer resumes mid-flow.
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final BookingDraftModel draft = widget.draft;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _reference == null
          ? AppBar(
              title: Text(_isAmharic ? 'ማረጋገጫ' : 'Confirm booking'),
              leading: IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back),
              ),
            )
          : null, // success phase is a dead end — no back affordance
      body: _reference == null
          ? _SummaryView(
              draft: draft,
              customerName: widget.customerName,
              customerPhone: widget.customerPhone,
              isAmharic: _isAmharic,
              onChangeDateTime: _handleChangeDateTime,
              errorMessage: _submitError,
            )
          : _SuccessView(
              draft: draft,
              reference: _reference!,
              isAmharic: _isAmharic,
              pendingApproval: _pendingApproval,
              heldUntil: _heldUntil,
              // Demo fallbacks for an unwired host — exit the dead end.
              onViewBooking:
                  widget.onViewBooking ??
                  () => Navigator.of(
                    context,
                  ).popUntil((Route<dynamic> route) => route.isFirst),
              onBackToHome:
                  widget.onBackToHome ??
                  () => Navigator.of(
                    context,
                  ).popUntil((Route<dynamic> route) => route.isFirst),
            ),
      // Sticky confirm bar only while reviewing (§19.3.7).
      bottomNavigationBar: _reference == null
          ? BottomAppBar(
              color: AppColors.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _submitting ? null : _handleConfirm,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    textStyle: AppTypography.labelLarge.copyWith(fontSize: 16),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.onPrimary,
                          ),
                        )
                      : Text(
                          draft.service.depositETB != null
                              ? 'Book and pay ${draft.service.formattedDeposit}'
                              : (_isAmharic
                                    ? 'ቦታ ማስያዙን አረጋግጥ'
                                    : 'Confirm Booking'),
                        ),
                ),
              ),
            )
          : null,
    );
  }
}

// ── Phase 1: review summary ──────────────────────────────────────────────────

/// Review summary: business header card, detail rows, change affordance.
class _SummaryView extends StatelessWidget {
  const _SummaryView({
    required this.draft,
    required this.customerName,
    required this.customerPhone,
    required this.isAmharic,
    required this.onChangeDateTime,
    this.errorMessage,
  });

  final BookingDraftModel draft;
  final String customerName;
  final String customerPhone;
  final bool isAmharic;
  final VoidCallback onChangeDateTime;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final BookingDraftModel draft = this.draft;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: <Widget>[
        if (errorMessage != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.errorSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              errorMessage!,
              style: AppTypography.bodyMedium.copyWith(color: AppColors.error),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _BusinessCard(draft: draft),
        const SizedBox(height: 24),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: <Widget>[
              _SummaryRow(
                icon: Icons.room_service_outlined,
                label: isAmharic ? 'አገልግሎት' : 'Service',
                value: draft.service.name,
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.event_outlined,
                label: isAmharic ? 'ቀን እና ሰዓት' : 'Date & time',
                value: '${draft.formattedDate} · ${draft.formattedTime}',
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.schedule,
                label: isAmharic ? 'ቆይታ' : 'Duration',
                value: draft.formattedDuration,
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.sell_outlined,
                label: isAmharic ? 'ዋጋ' : 'Price',
                value: draft.formattedPrice,
                valueColor: AppColors.primary,
                valueWeight: FontWeight.w700,
              ),
              if (draft.service.depositETB != null) ...<Widget>[
                const Divider(height: 1, thickness: 1, indent: 56),
                _SummaryRow(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Deposit to book',
                  value:
                      '${draft.service.formattedDeposit} now · '
                      '${formatEtb(draft.service.priceETB - draft.service.depositETB!)} at the business',
                ),
              ],
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.location_on_outlined,
                label: isAmharic ? 'አድራሻ' : 'Location',
                value: draft.provider.fullAddress ?? draft.provider.location,
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.person_outline,
                label: isAmharic ? 'ደንበኛ' : 'Customer',
                value: <String>[
                  customerName,
                  customerPhone,
                ].where((String s) => s.isNotEmpty).join(' · '),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Back-and-change affordance — pops to the alive booking screen.
        OutlinedButton.icon(
          onPressed: onChangeDateTime,
          icon: const Icon(Icons.edit_calendar_outlined, size: 18),
          label: Text(isAmharic ? 'ቀን ወይም ሰዓት ቀይር' : 'Change date or time'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Business header: avatar with the category icon, name, verified badge,
/// and the short location line.
class _BusinessCard extends StatelessWidget {
  const _BusinessCard({required this.draft});

  final BookingDraftModel draft;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              draft.provider.category.icon,
              size: 24,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        draft.provider.name,
                        style: AppTypography.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (draft.provider.isVerified) ...<Widget>[
                      const SizedBox(width: 6),
                      const VerifiedBadge(size: 18),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  draft.provider.location,
                  style: AppTypography.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One label/value row in the summary card, matching the profile's
/// contact-row language (40px icon chip + label + value).
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.valueWeight,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final FontWeight? valueWeight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: AppTypography.labelSmall),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: AppTypography.bodyMedium.copyWith(
                    color: valueColor,
                    fontWeight: valueWeight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Phase 2: booking successful ──────────────────────────────────────────────

/// Success state: animated check, confirmation message, details card with
/// the booking reference, and the two exits.
class _SuccessView extends StatelessWidget {
  const _SuccessView({
    required this.draft,
    required this.reference,
    required this.isAmharic,
    required this.pendingApproval,
    required this.onViewBooking,
    required this.onBackToHome,
    this.heldUntil,
  });

  final BookingDraftModel draft;
  final String reference;
  final bool isAmharic;
  final bool pendingApproval;

  /// Not paid yet: the time is held until then.
  final DateTime? heldUntil;
  final VoidCallback? onViewBooking;
  final VoidCallback? onBackToHome;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
      children: <Widget>[
        // Check animation — a single subtle pop, no looping (§6).
        Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutBack,
            builder: (BuildContext context, double scale, Widget? child) {
              return Transform.scale(scale: scale, child: child);
            },
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: heldUntil != null
                    ? AppColors.primarySoft
                    : AppColors.successSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                heldUntil != null ? Icons.timer_outlined : Icons.check_rounded,
                size: 48,
                color: heldUntil != null
                    ? AppColors.primary
                    : AppColors.success,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          heldUntil != null
              ? 'Pay to confirm'
              : pendingApproval
              ? (isAmharic ? 'ጥያቄው ተልኳል!' : 'Request sent!')
              : (isAmharic ? 'ቦታ ማስያዙ ተሳክቷል!' : 'Booking confirmed!'),
          style: AppTypography.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          heldUntil != null
              ? 'We hold this time until ${formatDayTime(heldUntil!)}. '
                    'Pay the deposit from My Bookings before then, or the time is released.'
              : pendingApproval
              ? (isAmharic
                    ? 'ንግዱ ጥያቄዎን ሲያረጋግጥ እናሳውቅዎታለን።'
                    : 'The business will review your request. You can track it in My Bookings.')
              : (isAmharic
                    ? 'ዝርዝሮች ከታች ይመልከቱ።'
                    : 'Your appointment is confirmed. We saved it to My Bookings.'),
          style: AppTypography.bodyLarge.copyWith(
            color: AppColors.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        // Booking details + reference.
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: <Widget>[
              _SummaryRow(
                icon: Icons.room_service_outlined,
                label: isAmharic ? 'አገልግሎት' : 'Service',
                value: draft.service.name,
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.storefront_outlined,
                label: isAmharic ? 'ንግድ' : 'Business',
                value: draft.provider.name,
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.event_outlined,
                label: isAmharic ? 'ቀን እና ሰዓት' : 'Date & time',
                value: '${draft.formattedDate} · ${draft.formattedTime}',
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.schedule,
                label: isAmharic ? 'ቆይታ' : 'Duration',
                value: draft.formattedDuration,
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              _SummaryRow(
                icon: Icons.sell_outlined,
                label: isAmharic ? 'ዋጋ' : 'Price',
                value: draft.formattedPrice,
                valueColor: AppColors.primary,
                valueWeight: FontWeight.w700,
              ),
              const Divider(height: 1, thickness: 1, indent: 56),
              // Reference row with copy affordance.
              _ReferenceRow(reference: reference, isAmharic: isAmharic),
            ],
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: onViewBooking,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            textStyle: AppTypography.labelLarge.copyWith(fontSize: 16),
          ),
          child: Text(isAmharic ? 'የእኔን ቦታ ማስያዣ ይመልከቱ' : 'View My Booking'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: onBackToHome,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
          child: Text(isAmharic ? 'ወደ ዋና ገጽ ተመለስ' : 'Back to Home'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Booking-reference row with a copy-to-clipboard affordance.
class _ReferenceRow extends StatelessWidget {
  const _ReferenceRow({required this.reference, required this.isAmharic});

  final String reference;
  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.confirmation_number_outlined,
              size: 20,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  isAmharic ? 'የቦታ ማስያዣ ቁጥር' : 'Booking reference',
                  style: AppTypography.labelSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  reference,
                  style: AppTypography.titleSmall.copyWith(letterSpacing: 1.2),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy reference',
            visualDensity: VisualDensity.compact,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: reference));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isAmharic
                          ? 'ቁጥሩ ተቀድቷል።'
                          : 'Reference copied to clipboard.',
                    ),
                  ),
                );
              }
            },
            icon: const Icon(
              Icons.copy_outlined,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

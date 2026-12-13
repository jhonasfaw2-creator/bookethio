import 'package:flutter/material.dart';

import '../config/support_config.dart';
import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../services/links.dart';
import '../widgets/settings_parts.dart';

/// Answers to common questions, the support contact, and the legal pages.
/// [forBusiness] switches the answers to the ones businesses need. Every
/// answer matches what the server does (limits from bookings/schemas.ts,
/// booking.service.ts and payments/views.ts).
class HelpScreen extends StatelessWidget {
  const HelpScreen({
    super.key,
    this.forBusiness = false,
    this.supportEmail = SupportConfig.supportEmail,
  });

  final bool forBusiness;
  final String? supportEmail;

  static const List<(String, String)> _customerAnswers = <(String, String)>[
    (
      'How do I book?',
      'Open a business, choose a service and a free time. If the business '
          'asks for a deposit, your booking is confirmed once it is paid. '
          'Otherwise some businesses confirm at once and others shortly after.',
    ),
    (
      'How do I cancel or move a booking?',
      'Open Bookings, tap the booking, and choose Move to another time or '
          'Cancel booking. Cancel '
          'before the free-cancel time shown on the booking and your deposit '
          "comes back through Chapa, less Chapa's small fee. A paid booking "
          'can be moved once, up to the same time.',
    ),
    (
      "What if I can't make it?",
      'Cancel as early as you can. If you miss the booking, the business '
          'can mark it as a no-show and keep the deposit. If you were there, '
          'tap "I was there" on the booking within 24 hours and we look into it.',
    ),
    (
      'How far ahead can I book?',
      'From one hour from now up to 60 days ahead. You can hold up to 3 '
          'upcoming bookings at the same business.',
    ),
    (
      'What is my booking code for?',
      'Each booking has a code like BE-7KQ2MX. Show or read it to the '
          'business when you arrive.',
    ),
  ];

  static const List<(String, String)> _businessAnswers = <(String, String)>[
    (
      'Why does my business say Waiting for review?',
      'New businesses are listed at once and can take bookings. Our team '
          'checks each one; after that, customers see a Verified badge next '
          'to its name.',
    ),
    (
      'How do I confirm bookings automatically?',
      'In the Business tab, turn on Instant booking. Otherwise each new '
          'booking waits for you to accept or decline it.',
    ),
    (
      'How do I change my hours or take a day off?',
      'In the Business tab, open Hours. Customers can only book the times '
          'you are open.',
    ),
    (
      'When do I get paid?',
      'Customers pay the deposit through Chapa. Your share goes to the '
          'payout account in the Business tab; the rest of the price is paid '
          'to you at your business.',
    ),
    (
      'Can I still book other places?',
      'Yes. Tap Switch to booking in the Business tab to book with the same '
          'account.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final List<(String, String)> answers = forBusiness
        ? _businessAnswers
        : _customerAnswers;
    final String? email = supportEmail;
    return SettingsPage(
      title: forBusiness ? 'Help for businesses' : 'Help',
      subtitle: 'Quick answers, and how to reach us.',
      children: <Widget>[
        for (int i = 0; i < answers.length; i++)
          _Answer(
            question: answers[i].$1,
            answer: answers[i].$2,
            divider: i < answers.length - 1,
          ),
        const SettingsLabel('Contact us'),
        if (email == null)
          const SettingsRow(
            icon: BotaIcons.envelopeSimpleFill,
            title: 'Support email',
            value:
                'Our support email is being set up and will appear here '
                'before launch.',
          )
        else
          SettingsRow(
            icon: BotaIcons.envelopeSimpleFill,
            title: 'Email support',
            value: email,
            onTap: () =>
                openLink(context, emailUri(email, subject: 'Help with BOTA')),
          ),
        SettingsRow(
          icon: BotaIcons.shieldCheckFill,
          title: 'Privacy policy',
          onTap: () => openLink(context, legalUri('privacy')),
        ),
        SettingsRow(
          icon: BotaIcons.fileTextFill,
          title: 'Terms of service',
          onTap: () => openLink(context, legalUri('terms')),
          divider: false,
        ),
      ],
    );
  }
}

/// A question that opens in place: the caret turns and the answer eases
/// open under it (one at a time is not enforced; people compare answers).
class _Answer extends StatefulWidget {
  const _Answer({
    required this.question,
    required this.answer,
    required this.divider,
  });

  final String question;
  final String answer;
  final bool divider;

  @override
  State<_Answer> createState() => _AnswerState();
}

class _AnswerState extends State<_Answer> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final Duration d = AppMotion.durationOf(
      context,
      const Duration(milliseconds: 260),
    );
    return Semantics(
      button: true,
      expanded: _open,
      child: InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            border: widget.divider
                ? const Border(bottom: BorderSide(color: AppColors.border))
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.question,
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: d,
                    curve: AppMotion.std,
                    child: const Icon(
                      BotaIcons.caretDown,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              AnimatedSize(
                duration: d,
                curve: AppMotion.std,
                alignment: Alignment.topLeft,
                child: _open
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8, right: 30),
                        child: Text(
                          widget.answer,
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                            height: 21 / 14,
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

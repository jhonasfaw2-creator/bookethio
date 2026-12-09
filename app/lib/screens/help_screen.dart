import 'package:flutter/material.dart';

import '../config/support_config.dart';
import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../services/links.dart';

/// Answers to common questions, the support contact, and the legal pages.
/// [forBusiness] switches the answers to the ones providers need.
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
      'Open a business, choose a service and a free time, and confirm. Some '
          'businesses confirm at once; others confirm your booking shortly after.',
    ),
    (
      'How do I cancel or move a booking?',
      'Go to Bookings, open the booking, and choose Cancel or Reschedule. You '
          'can do this any time before the appointment starts.',
    ),
    (
      'How far ahead can I book?',
      'From one hour from now up to 60 days ahead. You can hold up to 3 '
          'upcoming bookings at the same business.',
    ),
    (
      'Is my booking reference important?',
      'Yes. Each booking has a reference like BE-7KQ2MX. Show or read it to '
          'the business if they ask.',
    ),
  ];

  static const List<(String, String)> _businessAnswers = <(String, String)>[
    (
      'Why does my business say Pending?',
      'New businesses are listed right away and can take bookings. Pending '
          'means our team hasn\'t reviewed it yet; once we do, customers see a '
          'Verified badge.',
    ),
    (
      'How do I accept bookings automatically?',
      'In the Business tab, turn on Instant booking. Otherwise new bookings '
          'wait for you to accept or decline them.',
    ),
    (
      'How do I change my hours or take a day off?',
      'In the Business tab, open Opening hours. Customers can only book the '
          'times you are open.',
    ),
    (
      'Can I still book other services?',
      'Yes. Use Switch to booking in the Business tab to book with the same '
          'account.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final answers = forBusiness ? _businessAnswers : _customerAnswers;
    final String? email = supportEmail;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(forBusiness ? 'Business support' : 'Help & Support'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          for (final (question, answer) in answers)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ExpansionTile(
                title: Text(question, style: AppTypography.titleSmall),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: <Widget>[
                  Text(answer, style: AppTypography.bodyMedium),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Text('Contact us', style: AppTypography.titleMedium),
          const SizedBox(height: 8),
          if (email == null)
            Text(
              'Our support email is being set up and will appear here before '
              'launch.',
              style: AppTypography.bodyMedium,
            )
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.email_outlined,
                color: AppColors.primary,
              ),
              title: const Text('Email support'),
              subtitle: Text(email),
              onTap: () => openLink(
                context,
                emailUri(email, subject: 'Help with BookEthio'),
              ),
            ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy Policy'),
            onTap: () => openLink(context, legalUri('privacy')),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of Service'),
            onTap: () => openLink(context, legalUri('terms')),
          ),
        ],
      ),
    );
  }
}

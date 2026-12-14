import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../widgets/settings_parts.dart';
import '../design_system/bota_icons.dart';

/// The business's booking link and its QR code (BOTA decision 29): copy it,
/// share it to Telegram or WhatsApp, or show the code at the counter.
class ShareLinkScreen extends StatelessWidget {
  const ShareLinkScreen({
    super.key,
    required this.businessName,
    required this.url,
    this.onShare,
  });

  final String businessName;
  final String url;

  /// Defaults to the phone's share sheet; tests pass their own.
  final Future<void> Function(String text)? onShare;

  /// What goes out with the link.
  String get message => 'Book $businessName on BOTA: $url';

  Future<void> _share() async {
    final share = onShare;
    if (share != null) return share(message);
    await SharePlus.instance.share(ShareParams(text: message));
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Link copied')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const BotaAppBar(title: 'Your booking link'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        children: <Widget>[
          Text(
            'Customers who open this link or scan the code see your '
            'services and book you directly.',
            style: AppTypography.bodyMedium,
          ),
          const SizedBox(height: 24),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: <Widget>[
                  QrImageView(
                    data: url,
                    size: 220,
                    backgroundColor: Colors.white,
                    semanticsLabel: 'QR code for your booking link',
                  ),
                  const SizedBox(height: 8),
                  Text(businessName, style: AppTypography.titleSmall),
                  Text('Scan to book on BOTA', style: AppTypography.bodySmall),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Material(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            child: ListTile(
              title: SelectableText(url, style: AppTypography.bodyMedium),
              trailing: IconButton(
                tooltip: 'Copy link',
                icon: const Icon(BotaIcons.copyFill),
                onPressed: () => _copy(context),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _share,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(BotaIcons.shareNetworkFill),
            label: const Text('Share link'),
          ),
          const SizedBox(height: 12),
          Text(
            'Tip: print the code and put it at your counter, or add the '
            'link to your Telegram channel and Instagram bio.',
            style: AppTypography.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// The business slug in a share link (`bota://b/<slug>` or
/// `https://<host>/b/<slug>`), or null when the link is something else.
String? slugFromLink(Uri uri) {
  final List<String> parts;
  if (uri.scheme == 'bota' && uri.host == 'b') {
    parts = uri.pathSegments;
  } else if ((uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.pathSegments.length == 2 &&
      uri.pathSegments.first == 'b') {
    parts = uri.pathSegments.sublist(1);
  } else {
    return null;
  }
  if (parts.length != 1) return null;
  final String slug = parts.single.toLowerCase();
  return RegExp(r'^[a-z0-9-]{1,60}$').hasMatch(slug) ? slug : null;
}

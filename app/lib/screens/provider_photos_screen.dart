import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../services/api_client.dart';
import '../widgets/settings_parts.dart';
import '../design_system/bota_icons.dart';

/// The server keeps up to 8 gallery photos per business.
const int galleryMax = 8;

/// The business's cover and gallery. Each action picks and uploads through
/// the callbacks (null means the person backed out), so the screen can be
/// tested without a phone camera or a server.
class ProviderPhotosScreen extends StatefulWidget {
  const ProviderPhotosScreen({
    super.key,
    required this.coverUrl,
    required this.gallery,
    required this.onChangeCover,
    required this.onAddPhoto,
    required this.onRemovePhoto,
  });

  final String? coverUrl;
  final List<String> gallery;

  /// Picks and uploads a cover; returns its address.
  final Future<String?> Function() onChangeCover;

  /// Picks and uploads a gallery photo; returns the new gallery.
  final Future<List<String>?> Function() onAddPhoto;

  /// Removes a photo; returns the new gallery.
  final Future<List<String>> Function(String url) onRemovePhoto;

  @override
  State<ProviderPhotosScreen> createState() => _ProviderPhotosScreenState();
}

class _ProviderPhotosScreenState extends State<ProviderPhotosScreen> {
  late String? _cover = widget.coverUrl;
  late List<String> _gallery = widget.gallery;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeCover() => _run(() async {
    final url = await widget.onChangeCover();
    if (url != null && mounted) setState(() => _cover = url);
  });

  Future<void> _add() => _run(() async {
    final next = await widget.onAddPhoto();
    if (next != null && mounted) setState(() => _gallery = next);
  });

  Future<void> _remove(String url) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this photo?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      final next = await widget.onRemovePhoto(url);
      if (mounted) setState(() => _gallery = next);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BotaAppBar(
        title: 'Photos',
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text('Cover photo', style: AppTypography.titleSmall),
          const SizedBox(height: 4),
          Text(
            'The first thing customers see. A wide photo works best.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _busy ? null : _changeCover,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: _Photo(
                url: _cover,
                emptyLabel: 'Add a cover photo',
                emptyIcon: BotaIcons.plusCircleFill,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: <Widget>[
              Expanded(child: Text('Gallery', style: AppTypography.titleSmall)),
              Text(
                '${_gallery.length} of $galleryMax',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: <Widget>[
              for (final String url in _gallery)
                Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    _Photo(url: url),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton.filledTonal(
                        key: ValueKey('remove-$url'),
                        tooltip: 'Remove',
                        visualDensity: VisualDensity.compact,
                        iconSize: 16,
                        onPressed: _busy ? null : () => _remove(url),
                        icon: const Icon(BotaIcons.x),
                      ),
                    ),
                  ],
                ),
              if (_gallery.length < galleryMax)
                InkWell(
                  key: const ValueKey('add-photo'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: _busy ? null : _add,
                  child: const _Photo(
                    url: null,
                    emptyLabel: 'Add',
                    emptyIcon: BotaIcons.plus,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.url, this.emptyLabel, this.emptyIcon});

  final String? url;
  final String? emptyLabel;
  final IconData? emptyIcon;

  @override
  Widget build(BuildContext context) {
    final Widget empty = Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            emptyIcon ?? BotaIcons.imageFill,
            color: AppColors.textSecondary,
          ),
          if (emptyLabel != null)
            Text(emptyLabel!, style: AppTypography.labelSmall),
        ],
      ),
    );
    if (url == null) return empty;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => empty,
      ),
    );
  }
}

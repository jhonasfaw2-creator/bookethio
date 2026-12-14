import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../models/service_model.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import 'settings_parts.dart';

/// The line at one business, as anyone sees it.
@immutable
class LineView {
  const LineView({
    required this.open,
    required this.waiting,
    required this.waitMinutes,
  });

  final bool open;
  final int waiting;
  final int waitMinutes;

  factory LineView.fromApi(Map<String, dynamic> j) => LineView(
    open: j['open'] == true,
    waiting: (j['waiting'] as num).toInt(),
    waitMinutes: (j['waitMinutes'] as num).toInt(),
  );
}

/// My place in a line.
@immutable
class LinePlace {
  const LinePlace({
    required this.entryId,
    required this.businessId,
    required this.businessName,
    required this.serviceName,
    required this.called,
    required this.position,
    required this.waitMinutes,
  });

  final String entryId;
  final String businessId;
  final String businessName;
  final String serviceName;
  final bool called;
  final int position;
  final int waitMinutes;

  factory LinePlace.fromApi(Map<String, dynamic> j) => LinePlace(
    entryId: j['entryId'] as String,
    businessId: j['businessId'] as String,
    businessName: j['businessName'] as String,
    serviceName: j['serviceName'] as String,
    called: j['status'] == 'CALLED',
    position: (j['position'] as num).toInt(),
    waitMinutes: (j['waitMinutes'] as num).toInt(),
  );
}

/// "about 40 min", "about 1 h 10".
String waitLabel(int minutes) {
  if (minutes <= 0) return 'next';
  if (minutes < 60) return 'about $minutes min';
  final int r = minutes % 60;
  return r == 0 ? 'about ${minutes ~/ 60} h' : 'about ${minutes ~/ 60} h $r';
}

/// "1st", "2nd", "3rd", "11th".
String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// What the line card needs from the server; tests pass a fake.
abstract interface class LineApi {
  Future<LineView> view(String businessId);
  Future<List<LinePlace>> myPlaces();
  Future<LinePlace> join(String businessId, String serviceId);
  Future<void> leave(String entryId);
}

class LiveLineApi implements LineApi {
  LiveLineApi({ApiClient? api}) : _api = api ?? ApiClient();
  final ApiClient _api;

  @override
  Future<LineView> view(String businessId) async =>
      LineView.fromApi(await _api.get('/providers/$businessId/queue'));

  @override
  Future<List<LinePlace>> myPlaces() async {
    final json = await _api.get('/me/queues');
    return (json['places'] as List)
        .cast<Map<String, dynamic>>()
        .map(LinePlace.fromApi)
        .toList();
  }

  @override
  Future<LinePlace> join(String businessId, String serviceId) async =>
      LinePlace.fromApi(
        await _api.post(
          '/providers/$businessId/queue',
          body: {'serviceId': serviceId},
        ),
      );

  @override
  Future<void> leave(String entryId) async {
    await _api.delete('/me/queues/$entryId');
  }
}

/// On a business page: when its line is open, how many are waiting and
/// for how long, and Join; once in, my place counting down, refreshed every
/// 20 seconds while the page is open. Nothing shows when the line is closed.
class QueueCard extends StatefulWidget {
  const QueueCard({
    super.key,
    required this.businessId,
    required this.services,
    this.onSignIn,
    this.api,
    this.signedIn,
  });

  final String businessId;
  final List<ServiceModel> services;

  /// Asks a guest to sign in before joining.
  final VoidCallback? onSignIn;
  final LineApi? api;

  /// For tests; otherwise whether a session exists.
  final bool? signedIn;

  @override
  State<QueueCard> createState() => _QueueCardState();
}

class _QueueCardState extends State<QueueCard> {
  late final LineApi _api = widget.api ?? LiveLineApi();
  LineView? _view;
  LinePlace? _place;
  bool _busy = false;
  Timer? _tick;

  bool get _signedIn => widget.signedIn ?? AuthService.instance.session != null;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final LineView view = await _api.view(widget.businessId);
      LinePlace? place;
      if (_signedIn) {
        place = (await _api.myPlaces())
            .where((p) => p.businessId == widget.businessId)
            .firstOrNull;
      }
      if (!mounted) return;
      if (place?.called == true && _place?.called != true) {
        HapticFeedback.heavyImpact();
      }
      setState(() {
        _view = view;
        _place = place;
      });
    } on ApiException {
      // A line that can't load simply doesn't show.
    }
  }

  Future<void> _join() async {
    if (!_signedIn) {
      widget.onSignIn?.call();
      return;
    }
    final List<ServiceModel> offered = widget.services;
    if (offered.isEmpty) return;
    final String? serviceId = offered.length == 1
        ? offered.first.id
        : await showChoiceSheet<String>(
            context,
            title: 'What are you here for?',
            current: '',
            choices: <Choice<String>>[
              for (final ServiceModel s in offered)
                Choice<String>(
                  s.id,
                  s.name,
                  subtitle: '${s.formattedDuration} · ${s.formattedPrice}',
                ),
            ],
          );
    if (serviceId == null || !mounted) return;
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final LinePlace place = await _api.join(widget.businessId, serviceId);
      HapticFeedback.mediumImpact();
      if (mounted) setState(() => _place = place);
      await _load();
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final LinePlace? place = _place;
    if (place == null) return;
    setState(() => _busy = true);
    try {
      await _api.leave(place.entryId);
      if (mounted) setState(() => _place = null);
      await _load();
    } on ApiException {
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final LineView? view = _view;
    final LinePlace? place = _place;
    if (place == null && (view == null || !view.open)) {
      return const SizedBox.shrink();
    }
    final String title;
    final String line;
    if (place != null && place.called) {
      title = "It's your turn";
      line = 'Please go in now.';
    } else if (place != null) {
      title = "You're ${ordinal(place.position)} in line";
      line = '${place.serviceName} · ${waitLabel(place.waitMinutes)}';
    } else {
      title = 'Live line';
      line = view!.waiting == 0
          ? 'Nobody waiting. Join and go in next.'
          : '${view.waiting} waiting · ${waitLabel(view.waitMinutes)}';
    }
    final bool called = place?.called == true;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: called ? AppColors.primary : AppColors.primarySoft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  BotaIcons.clockFill,
                  size: 20,
                  color: called ? AppColors.onPrimary : AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.titleMedium.copyWith(
                      fontWeight: FontWeight.w700,
                      color: called
                          ? AppColors.onPrimary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              line,
              style: AppTypography.bodyMedium.copyWith(
                color: called ? AppColors.onPrimary : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            if (place == null)
              BotaButton(
                label: 'Join the line',
                loading: _busy,
                onPressed: widget.services.isEmpty ? null : _join,
              )
            else if (!called)
              TextButton(
                onPressed: _busy ? null : _leave,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                ),
                child: const Text('Leave the line'),
              ),
          ],
        ),
      ),
    );
  }
}

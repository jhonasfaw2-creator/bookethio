import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../services/api_client.dart';

/// One person in the business's own line.
@immutable
class LinePerson {
  const LinePerson({
    required this.id,
    required this.name,
    required this.serviceName,
    required this.minutes,
    required this.called,
    required this.joinedAt,
  });

  final String id;
  final String name;
  final String serviceName;
  final int minutes;
  final bool called;
  final DateTime joinedAt;

  factory LinePerson.fromApi(Map<String, dynamic> j) => LinePerson(
    id: j['id'] as String,
    name: j['name'] as String,
    serviceName: j['serviceName'] as String,
    minutes: (j['durationMinutes'] as num).toInt(),
    called: j['status'] == 'CALLED',
    joinedAt: DateTime.parse(j['joinedAt'] as String).toLocal(),
  );
}

/// What the panel needs from the server; tests pass a fake.
abstract interface class BusinessLineApi {
  Future<(bool, List<LinePerson>)> load();
  Future<(bool, List<LinePerson>)> setOpen(bool open);
  Future<(bool, List<LinePerson>)> act(String id, String action);
}

class LiveBusinessLineApi implements BusinessLineApi {
  LiveBusinessLineApi({ApiClient? api}) : _api = api ?? ApiClient();
  final ApiClient _api;

  (bool, List<LinePerson>) _read(Map<String, dynamic> j) => (
    j['open'] == true,
    (j['entries'] as List)
        .cast<Map<String, dynamic>>()
        .map(LinePerson.fromApi)
        .toList(),
  );

  @override
  Future<(bool, List<LinePerson>)> load() async =>
      _read(await _api.get('/providers/me/queue'));

  @override
  Future<(bool, List<LinePerson>)> setOpen(bool open) async =>
      _read(await _api.patch('/providers/me/queue', body: {'open': open}));

  @override
  Future<(bool, List<LinePerson>)> act(String id, String action) async =>
      _read(await _api.post('/providers/me/queue/$id/$action'));
}

/// On Today: the live line. A switch opens it to customers; each person has
/// Call (they're told it's their turn), Seat (a real booking in a free seat)
/// and Skip. Refreshes every 20 seconds while the line is open.
class BusinessLinePanel extends StatefulWidget {
  const BusinessLinePanel({super.key, this.api, this.onSeated});

  final BusinessLineApi? api;

  /// Someone sat down: Today should show their booking.
  final VoidCallback? onSeated;

  @override
  State<BusinessLinePanel> createState() => _BusinessLinePanelState();
}

class _BusinessLinePanelState extends State<BusinessLinePanel> {
  late final BusinessLineApi _api = widget.api ?? LiveBusinessLineApi();
  bool? _open;
  List<LinePerson> _people = const <LinePerson>[];
  String? _busy;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_open == true) _load();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _show((bool, List<LinePerson>) r) {
    if (!mounted) return;
    setState(() {
      _open = r.$1;
      _people = r.$2;
    });
  }

  Future<void> _load() async {
    try {
      _show(await _api.load());
    } on ApiException {
      // The panel stays as it was; the next refresh tries again.
    }
  }

  Future<void> _run(
    String key,
    Future<(bool, List<LinePerson>)> Function() f, {
    bool seated = false,
  }) async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    setState(() => _busy = key);
    try {
      _show(await f());
      HapticFeedback.selectionClick();
      if (seated) widget.onSeated?.call();
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool? open = _open;
    if (open == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Live line',
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      !open
                          ? 'Off. Turn on to let customers join from the app.'
                          : _people.isEmpty
                          ? 'On. Nobody waiting yet.'
                          : '${_people.length} waiting',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: open,
                onChanged: _busy != null
                    ? null
                    : (bool v) => _run('open', () => _api.setOpen(v)),
              ),
            ],
          ),
          for (int i = 0; i < _people.length; i++)
            _PersonRow(
              position: i + 1,
              person: _people[i],
              busy: _busy,
              onCall: () => _run(
                'call${_people[i].id}',
                () => _api.act(_people[i].id, 'call'),
              ),
              onSeat: () => _run(
                'seat${_people[i].id}',
                () => _api.act(_people[i].id, 'seat'),
                seated: true,
              ),
              onSkip: () => _run(
                'skip${_people[i].id}',
                () => _api.act(_people[i].id, 'skip'),
              ),
            ),
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.position,
    required this.person,
    required this.busy,
    required this.onCall,
    required this.onSeat,
    required this.onSkip,
  });

  final int position;
  final LinePerson person;
  final String? busy;
  final VoidCallback onCall;
  final VoidCallback onSeat;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 10, bottom: 4, right: 8),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '$position. ${person.name}${person.called ? ' · called' : ''}',
          style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(
          '${person.serviceName} · ${person.minutes} min',
          style: AppTypography.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            if (!person.called)
              _Small(
                label: 'Call',
                filled: position == 1,
                onTap: busy == null ? onCall : null,
              ),
            if (!person.called) const SizedBox(width: 8),
            _Small(
              label: 'Seat',
              filled: person.called,
              onTap: busy == null ? onSeat : null,
            ),
            const SizedBox(width: 8),
            _Small(label: 'Skip', onTap: busy == null ? onSkip : null),
          ],
        ),
      ],
    ),
  );
}

class _Small extends StatelessWidget {
  const _Small({required this.label, this.onTap, this.filled = false});

  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) => filled
      ? FilledButton(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            minimumSize: const Size(0, 38),
            shape: const StadiumBorder(),
          ),
          child: Text(label),
        )
      : OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            side: const BorderSide(color: AppColors.borderStrong),
            minimumSize: const Size(0, 38),
            shape: const StadiumBorder(),
          ),
          child: Text(label),
        );
}

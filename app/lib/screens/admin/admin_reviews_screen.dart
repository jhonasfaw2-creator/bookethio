import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../design_system/app_typography.dart';
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/settings_parts.dart';

/// Reported reviews, for the team to hide or keep (App Store Review
/// Guideline 1.2 asks for a timely response to reports). A review reported
/// by three people is already hidden and waits here for a final decision.
class AdminReviewsScreen extends StatefulWidget {
  const AdminReviewsScreen({super.key, this.api});

  final AdminApi? api;

  @override
  State<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends State<AdminReviewsScreen> {
  late final AdminApi _api = widget.api ?? AdminApi.instance;
  List<Map<String, dynamic>>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final List<Map<String, dynamic>> items = await _api.reportedReviews();
      if (mounted) setState(() => _items = items);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _decide(Map<String, dynamic> r, {required bool hidden}) async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    try {
      await _api.moderateReview(r['id'] as String, hidden: hidden);
      if (!mounted) return;
      setState(
        () => _items = <Map<String, dynamic>>[
          for (final Map<String, dynamic> x in _items ?? const [])
            if (x['id'] != r['id']) x,
        ],
      );
      m.showSnackBar(
        SnackBar(content: Text(hidden ? 'Review hidden.' : 'Review kept.')),
      );
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>>? items = _items;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BotaAppBar(title: 'Reported reviews'),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _error != null
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: <Widget>[
                  Text(_error!),
                  TextButton(onPressed: _load, child: const Text('Try again')),
                ],
              )
            : items == null
            ? const Center(child: CircularProgressIndicator())
            : items.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: <Widget>[
                  Text(
                    'Nothing reported. Reviews people report show up here.',
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                itemCount: items.length,
                separatorBuilder: (_, _) => const Divider(height: 28),
                itemBuilder: (BuildContext context, int i) {
                  final Map<String, dynamic> r = items[i];
                  final bool hidden = r['hidden'] == true;
                  final List<String> reasons = (r['reasons'] as List)
                      .cast<String>();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${r['businessName']} · ${r['rating']}★ by ${r['authorName']}',
                        style: AppTypography.bodyLarge.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        (r['comment'] as String?) ?? '(no words, stars only)',
                        style: AppTypography.bodyMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${r['reports']} report${r['reports'] == 1 ? '' : 's'}: '
                        '${reasons.join(', ')}'
                        '${hidden ? ' · hidden until you decide' : ''}',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          OutlinedButton(
                            onPressed: () => _decide(r, hidden: false),
                            child: const Text('Keep'),
                          ),
                          const SizedBox(width: 10),
                          FilledButton(
                            onPressed: () => _decide(r, hidden: true),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.error,
                            ),
                            child: const Text('Hide'),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

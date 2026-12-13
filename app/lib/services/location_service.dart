import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';

/// A spot on the map, in degrees.
@immutable
class Spot {
  const Spot(this.lat, this.lng);

  final double lat;
  final double lng;

  /// "9.03460,38.75250" for the `near` query (five decimals is about 1 m).
  String get query => '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';

  Map<String, double> toApi() => <String, double>{'lat': lat, 'lng': lng};

  @override
  bool operator ==(Object other) =>
      other is Spot && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);
}

/// Why getting the phone's spot didn't work, in words for the person.
enum SpotProblem {
  off('Turn on Location in your phone settings, then try again.'),
  denied('Location is off for BOTA. You can allow it in your phone settings.'),
  failed("Couldn't find where you are. Try again outside or near a window.");

  const SpotProblem(this.message);
  final String message;
}

/// The phone's current spot, or a [SpotProblem]. Asks for permission only
/// after [explain] has said why (Apple HIG "Accessing private data": ask in
/// context, explain the benefit first). Only while the app is open.
class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  /// The last spot found, so lists can use it without asking again.
  Spot? last;

  Future<(Spot?, SpotProblem?)> current(
    BuildContext context, {
    required String why,
  }) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return (null, SpotProblem.off);
      }
      LocationPermission p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        if (!context.mounted) return (null, null);
        final bool go = await _explain(context, why);
        if (!go) return (null, null);
        p = await Geolocator.requestPermission();
      }
      if (p == LocationPermission.denied ||
          p == LocationPermission.deniedForever) {
        return (null, SpotProblem.denied);
      }
      final Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final Spot spot = Spot(pos.latitude, pos.longitude);
      last = spot;
      return (spot, null);
    } on Exception {
      return (null, SpotProblem.failed);
    }
  }

  Future<bool> _explain(BuildContext context, String why) async =>
      await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: AppColors.surface,
        barrierColor: AppColors.backdrop,
        builder: (BuildContext ctx) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      BotaIcons.mapPinFill,
                      size: 28,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Use your location?',
                  textAlign: TextAlign.center,
                  style: AppTypography.titleLarge.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  why,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                    height: 21 / 14,
                  ),
                ),
                const SizedBox(height: 20),
                BotaButton(
                  label: 'Continue',
                  onPressed: () => Navigator.of(ctx).pop(true),
                ),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                  ),
                  child: const Text('Not now'),
                ),
              ],
            ),
          ),
        ),
      ) ??
      false;
}

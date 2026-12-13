import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';

/// `tel:` link with only `+` and digits, so the dialer accepts it.
Uri phoneUri(String phone) =>
    Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^\d+]'), ''));

/// Google Maps search for an address (Maps URLs, `api=1`): opens the Maps
/// app when installed, the browser otherwise.
Uri mapsUri(String address) => Uri.https('www.google.com', '/maps/search/', {
  'api': '1',
  'query': address,
});

/// Directions to a business: Google Maps navigation straight to its pinned
/// spot when it has one (Maps URLs `dir/?api=1&destination=lat,lng`, which
/// opens the Maps app when installed), otherwise a search for its name and
/// address.
Uri directionsTo({
  required String name,
  required String address,
  double? lat,
  double? lng,
}) {
  if (lat != null && lng != null) {
    return Uri.https('www.google.com', '/maps/dir/', <String, String>{
      'api': '1',
      'destination': '$lat,$lng',
    });
  }
  return mapsUri(address.isEmpty ? name : '$name, $address');
}

/// `mailto:` link with an optional subject.
Uri emailUri(String email, {String? subject}) => Uri(
  scheme: 'mailto',
  path: email,
  query: subject == null ? null : 'subject=${Uri.encodeComponent(subject)}',
);

/// A legal page served by the backend (`privacy` or `terms`). The same URL
/// goes in the App Store and Play Console listings.
Uri legalUri(String doc, {String? baseUrl}) =>
    Uri.parse('${baseUrl ?? ApiConfig.baseUrl}/legal/$doc');

/// Opens [uri] outside the app (dialer, maps, mail) or, for web pages, in an
/// in-app browser. Says so if nothing on the phone can open it.
Future<void> openLink(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.of(context);
  final bool web = uri.scheme == 'https' || uri.scheme == 'http';
  bool opened = false;
  try {
    opened = await launchUrl(
      uri,
      mode: web ? LaunchMode.inAppBrowserView : LaunchMode.externalApplication,
    );
  } on Exception {
    opened = false;
  }
  if (!opened) {
    messenger.showSnackBar(
      const SnackBar(content: Text("Couldn't open that on this phone.")),
    );
  }
}

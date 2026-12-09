import '../config/api_config.dart';

/// The server stores photos as paths like `/uploads/abc.webp` so it doesn't
/// need to know its own address. The app turns them into full addresses on
/// the API server; full addresses (e.g. a future CDN) pass through.
String? mediaUrl(String? value, {String? baseUrl}) {
  if (value == null || value.isEmpty) return null;
  if (!value.startsWith('/')) return value;
  return '${baseUrl ?? ApiConfig.baseUrl}$value';
}

/// A gallery list from the server, each entry as a full address.
List<String> galleryFrom(Object? value) => value is List
    ? <String>[
        for (final Object? v in value)
          if (mediaUrl(v as String?) case final String url) url,
      ]
    : const <String>[];

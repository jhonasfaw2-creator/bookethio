/// Plain-language text for the admin screens.
library;

const Map<String, String> _actions = <String, String>{
  'USER_SUSPENDED': 'suspended an account',
  'USER_REACTIVATED': 'restored an account',
  'BUSINESS_STATUS_CHANGED': "changed a business's status",
  'CATEGORY_CREATED': 'added a category',
  'CATEGORY_UPDATED': 'edited a category',
};

/// One audit-log row as a sentence: "Hanna suspended an account · 5 min ago".
String describeActivity(Map<String, dynamic> row, {DateTime? now}) {
  final String name = (row['adminName'] as String?)?.trim() ?? '';
  final String action = row['action'] as String? ?? '';
  final String? known = _actions[action];
  final String who = name.isEmpty ? 'An admin' : name;
  final String what = known != null
      ? '$who $known'
      : '$who: ${action.toLowerCase().replaceAll('_', ' ')}';
  final DateTime? at = DateTime.tryParse(row['createdAt'] as String? ?? '');
  return at == null ? what : '$what · ${timeAgo(at, now: now)}';
}

/// "just now", "5 min ago", "3 h ago", "2 d ago".
String timeAgo(DateTime at, {DateTime? now}) {
  final Duration d = (now ?? DateTime.now()).difference(at);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// Weekday as the server numbers it: 0 = Sunday … 6 = Saturday.
String weekdayName(int day) {
  const List<String> names = <String>[
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];
  return day >= 0 && day < names.length ? names[day] : 'Day $day';
}

/// JSON-safe numeric parsing.
///
/// Prisma `Decimal` fields serialize as strings ("350.00"), while Int/Float
/// fields serialize as numbers. This helper handles both without crashing.
double parseDouble(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

int parseInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final d = double.tryParse(value);
    return d?.toInt() ?? fallback;
  }
  return fallback;
}

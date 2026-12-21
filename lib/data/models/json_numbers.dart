/// Safe numeric parsing for API JSON (values may arrive as int, double or
/// numeric strings).

/// A decimal-capable value (prices, coins, percentages). Keeps the exact
/// value: never rounded or truncated. Whole numbers stay `int` (so they are
/// sent back exactly as before, e.g. `5`, not `5.0`); fractional values stay
/// `double` (e.g. `0.1`). Returns null for null, empty or non-numeric input.
num? jsonNum(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.isFinite ? value : null;
  final parsed = num.tryParse(value.toString().trim());
  if (parsed == null || !parsed.isFinite) return null;
  return parsed;
}

/// A genuine integer (IDs, counts, part numbers, durations). Accepts
/// `12`, `12.0` and `"12"`; a fractional value (e.g. a duration of `12.5`
/// seconds) is truncated, which is fine for these non-financial fields.
int? jsonInt(dynamic value) {
  final n = jsonNum(value);
  return n?.toInt();
}

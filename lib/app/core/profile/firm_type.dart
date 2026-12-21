/// Firm Type master data shared by Production House registration and the
/// Edit Profile screen, so both offer the same options and submit the same
/// `firmType` values.
///
/// The backend stores `firmType` as free text and exposes no master-data
/// endpoint for it; the values below are the ones registration has always
/// submitted, so existing records match them.
abstract final class FirmTypeValue {
  static const privateLimited = 'Private Limited';
  static const llp = 'LLP';
  static const partnership = 'Partnership';
  static const proprietorship = 'Proprietory';
  static const other = 'Other';

  static const options = <String>[
    privateLimited,
    llp,
    partnership,
    proprietorship,
    other,
  ];

  /// Values the Edit Profile screen used to submit, mapped to their
  /// registration equivalent (only where the meaning is the same).
  static const _aliases = <String, String>{
    'private limited (pvt ltd)': privateLimited,
    'pvt ltd': privateLimited,
    'limited liability partnership (llp)': llp,
    'limited liability partnership': llp,
    'partnership firm': partnership,
    'sole proprietorship': proprietorship,
    'proprietorship': proprietorship,
  };

  /// The canonical option for [raw] (case/space-insensitive, legacy aliases
  /// mapped); any other non-empty value is returned trimmed so it is never
  /// lost. Null for an empty value.
  static String? normalize(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty || value.toLowerCase() == 'null') return null;
    final key = value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    for (final option in options) {
      if (option.toLowerCase() == key) return option;
    }
    return _aliases[key] ?? value;
  }

  /// [options], plus the stored value when it is not one of them, so an
  /// existing record keeps showing (and re-saving) its value.
  static List<String> optionsIncluding(String? current) {
    final normalized = normalize(current);
    if (normalized == null || options.contains(normalized)) return options;
    return [...options, normalized];
  }
}

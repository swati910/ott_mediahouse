import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/profile/firm_type.dart';

void main() {
  test('registration values are the shared options', () {
    expect(FirmTypeValue.options,
        ['Private Limited', 'LLP', 'Partnership', 'Proprietory', 'Other']);
  });

  test('stored registration values select their option as-is', () {
    for (final v in FirmTypeValue.options) {
      expect(FirmTypeValue.normalize(v), v);
      expect(FirmTypeValue.normalize(' ${v.toUpperCase()} '), v);
      expect(FirmTypeValue.optionsIncluding(v), FirmTypeValue.options);
    }
  });

  test('values saved by the old Edit Profile list map to registration values',
      () {
    expect(FirmTypeValue.normalize('Private Limited (Pvt Ltd)'),
        'Private Limited');
    expect(FirmTypeValue.normalize('Limited Liability Partnership (LLP)'),
        'LLP');
    expect(FirmTypeValue.normalize('Partnership Firm'), 'Partnership');
    expect(FirmTypeValue.normalize('Sole Proprietorship'), 'Proprietory');
  });

  test('an unknown stored value is kept (selected, not lost)', () {
    expect(FirmTypeValue.normalize('Public Limited'), 'Public Limited');
    expect(FirmTypeValue.optionsIncluding('Public Limited'),
        [...FirmTypeValue.options, 'Public Limited']);
  });

  test('empty values select nothing', () {
    expect(FirmTypeValue.normalize(null), isNull);
    expect(FirmTypeValue.normalize('  '), isNull);
    expect(FirmTypeValue.normalize('null'), isNull);
  });
}

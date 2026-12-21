import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/ui/pages/shorts/components/create_short_parts_page.dart';
import 'package:media_house/data/models/response/short_detail_response.dart';

void main() {
  group('new episode numbering', () {
    test('fills the gap left by a deleted part instead of repeating a number',
        () {
      // Parts 1 and 3 exist (2 was deleted); series has 4 parts.
      expect(
        CreateShortPartsDialog.pendingPartNumbers(
            totalParts: 4, existingPartCount: 2, existingPartNumbers: [1, 3]),
        [2, 4],
      );
    });

    test('continues after the last part when there are no gaps', () {
      expect(
        CreateShortPartsDialog.pendingPartNumbers(
            totalParts: 5, existingPartCount: 3, existingPartNumbers: [1, 2, 3]),
        [4, 5],
      );
    });

    test('nothing pending when all parts exist', () {
      expect(
        CreateShortPartsDialog.pendingPartNumbers(
            totalParts: 2, existingPartCount: 2, existingPartNumbers: [1, 2]),
        isEmpty,
      );
    });

    test('without part numbers it keeps the previous count-based behaviour',
        () {
      expect(
        CreateShortPartsDialog.pendingPartNumbers(
            totalParts: 3, existingPartCount: 1),
        [2, 3],
      );
    });
  });

  group('API results', () {
    test('a 200 response with success:false is a failure (edit series/part)',
        () {
      expect(
          ShortProvider.isApiSuccess(
              http.Response(jsonEncode({'success': false, 'message': 'no'}), 200)),
          isFalse);
      expect(ShortProvider.isApiSuccess(http.Response(jsonEncode({'success': true}), 200)),
          isTrue);
      expect(ShortProvider.isApiSuccess(http.Response('{}', 500)), isFalse);
    });

    test('a replaced part video carries its duration', () {
      final r = ShortProvider().resultFromUploadResponse(
          200,
          jsonEncode({
            'data': {'fullUrl': 'https://cdn/x.m3u8', 'duration': 95}
          }));
      expect(r.isSuccess, isTrue);
      expect(r.url, 'https://cdn/x.m3u8');
      expect(r.durationSec, 95);
    });
  });

  test('part IDs and numbers parse whether the API sends numbers or strings',
      () {
    final a = ShortPartModel.fromJson({'partId': 12, 'partNumber': '3'});
    expect(a.partId, '12');
    expect(a.partNumber, 3);
    final b = ShortPartModel.fromJson({'partId': '13', 'partNumber': 4});
    expect(b.partId, '13');
    expect(b.partNumber, 4);
  });
}

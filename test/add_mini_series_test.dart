import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The backend's actual 201 response (title contains a non-ASCII "–").
const _created = '''{"message":"Mini Series created successfully","data":{"id":1,"title":"Yeshu – A Divine Tale","description":"x","posterUrl":"https://x.jpeg","totalParts":7,"coinsPerPart":1,"creatorName":"Nitin Sir","viewCount":0,"likeCount":0,"isTrending":false,"category":"Inspirational","mediaHouseId":3,"rentlDuration":"Seven Days","castList":null,"crewList":[],"uploadDateTime":1794909629615,"approvalStatus":"PENDING","approvedDateTime":1794909629615,"languageList":[{"language":"English","fileUrl":""}],"mediaHouseRevenue":null,"totalRevenue":null,"AdminRevnue":null},"success":true}''';

Future<ShortCreateResult> _create(
  Future<http.Response> Function(http.Request) onPost, {
  void Function(int posts)? countPosts,
}) {
  var posts = 0;
  final client = MockClient((req) async {
    if (req.method == 'POST') {
      posts++;
      countPosts?.call(posts);
      return onPost(req);
    }
    return http.Response('{}', 200); // list refresh
  });
  return http.runWithClient(
      () => ShortProvider().createShortMasterWithResult({'title': 'x'}),
      () => client);
}

http.Response _json(String body, int status) => http.Response.bytes(
    utf8.encode(body), status,
    headers: {'content-type': 'application/json'}); // no charset, like the API

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('201 Created + success:true is a success with the backend message',
      () async {
    final r = await _create((_) async => _json(_created, 201));
    expect(r.isSuccess, isTrue);
    expect(r.message, 'Mini Series created successfully');
    expect(r.shortId, 1);
    // Decoded as UTF-8 even though the API sends no charset.
    expect(r.short?.title, 'Yeshu – A Divine Tale');
  });

  test('200 + success:true is a success', () async {
    final r = await _create((_) async => _json(_created, 200));
    expect(r.isSuccess, isTrue);
    expect(r.message, 'Mini Series created successfully');
  });

  test('a record field the app cannot parse does not hide a successful create',
      () async {
    final weird = _created.replaceFirst('"crewList":[]', '"crewList":{"x":1}');
    final r = await _create((_) async => _json(weird, 201));
    expect(r.isSuccess, isTrue);
    expect(r.shortId, 1);
  });

  for (final c in [
    (400, '{"success":false,"message":"Title is required"}', 'Title is required'),
    (409, '{"success":false,"message":"Mini Series already exists"}',
        'Mini Series already exists'),
    (200, '{"success":false,"message":"Invalid category"}', 'Invalid category'),
  ]) {
    test('HTTP ${c.$1} shows the backend message', () async {
      final r = await _create((_) async => _json(c.$2, c.$1));
      expect(r.isSuccess, isFalse);
      expect(r.message, c.$3);
    });
  }

  for (final c in [
    (401, 'session has expired'),
    (500, 'server could not create'),
  ]) {
    test('HTTP ${c.$1} without a message shows a specific fallback', () async {
      final r = await _create((_) async => _json('{}', c.$1));
      expect(r.isSuccess, isFalse);
      expect(r.message, contains(c.$2));
    });
  }

  test('403 is reported as a failure, not as a network error', () async {
    // (ApiHelper clears protected caches on 403, which needs app storage
    // that unit tests do not initialise; the outcome must still be a
    // failure that is not mislabelled as a connectivity problem.)
    final r = await _create((_) async => _json('{}', 403));
    expect(r.isSuccess, isFalse);
    expect(r.message, isNot(contains('Could not reach the server')));
  });

  test('network failure shows a network error', () async {
    final r = await _create((_) async => throw http.ClientException('offline'));
    expect(r.isSuccess, isFalse);
    expect(r.message, contains('Could not reach the server'));
  });

  test('timeout shows a timeout error', () async {
    final r = await _create((_) async => throw TimeoutException('slow'));
    expect(r.isSuccess, isFalse);
    expect(r.message, contains('timed out'));
  });

  test('empty or malformed 2xx body shows a fallback, not a false success',
      () async {
    for (final body in ['', '<html>oops</html>']) {
      final r = await _create((_) async => _json(body, 201));
      expect(r.isSuccess, isFalse);
      expect(r.message, contains('may have been created'));
    }
  });
}

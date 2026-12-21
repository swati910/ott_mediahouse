import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The exact payload from the failing request.
final _payload = <String, dynamic>{
  'audioFileUrl': '',
  'coins': 1,
  'description':
      'Experience the beginning of a divine journey filled with faith, hope, love, and miracles. Yeshu – A Divine Tale brings to life an inspiring story of compassion, sacrifice, and the power of belief. Witness a world-changing journey that touches hearts, inspires souls, and spreads the message of humanity and divine love.',
  'durationSec': 116,
  'id': 0,
  'isFreePreview': false,
  'likes': 0,
  'partNumber': 1,
  'shortId': 1,
  'subtitleFileUrl': '',
  'thumbnail':
      'https://filmytell-document.s3.ap-south-1.amazonaws.com/documents/whatsapp-image-2026-11-06-at-16-41-54-1794913357334.jpeg',
  'title': 'Yeshu – A Divine Tale',
  'videoUrl':
      'https://d3vbkzy3heipvb.cloudfront.net/output/episode_1_1794913317725_9ac4/episode_1_1794913317725_9ac4.m3u8',
  'views': 0,
};

Future<PartCreateResult> _create(http.Response response,
    {List<http.Request>? sent}) {
  final client = MockClient((req) async {
    sent?.add(req);
    return response;
  });
  return http.runWithClient(
      () => ShortProvider().createShortPartWithResult(_payload), () => client);
}

http.Response _json(Map<String, dynamic> body, int status) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the reported 500 DataException is a failure that names the over-long '
      'description, not a raw SQL message', () async {
    final r = await _create(_json({
      'success': false,
      'message':
          'could not execute statement; SQL [n/a]; nested exception is org.hibernate.exception.DataException: could not execute statement',
    }, 500));
    expect(r.isSuccess, isFalse);
    expect(r.message, contains('description (319 characters)'));
    expect(r.message, isNot(contains('hibernate')));
  });

  test('other backend errors are shown as the backend sent them', () async {
    final r = await _create(
        _json({'success': false, 'message': 'Short not found'}, 404));
    expect(r.isSuccess, isFalse);
    expect(r.message, 'Short not found');
  });

  test('201 + success:true is a created part with the backend message',
      () async {
    final sent = <http.Request>[];
    final r = await _create(
        _json({'success': true, 'message': 'Short part created', 'data': {'id': 9}}, 201),
        sent: sent);
    expect(r.isSuccess, isTrue);
    expect(r.message, 'Short part created');
    // The request carries the payload as UTF-8 JSON, unchanged.
    expect(jsonDecode(utf8.decode(sent.single.bodyBytes)), _payload);
    expect(sent.single.url.path, endsWith('/api/short-parts'));
  });

  test('200 with success:false is not treated as created', () async {
    final r = await _create(
        _json({'success': false, 'message': 'Duplicate part number'}, 200));
    expect(r.isSuccess, isFalse);
    expect(r.message, 'Duplicate part number');
  });

  test('a database error with no over-long field gets a neutral message', () {
    final msg = ShortProvider.partCreateFailureMessage(
      status: 500,
      backendMessage: 'could not execute statement; SQL [n/a]',
      body: {'title': 'x', 'description': 'short'},
    );
    expect(msg, contains('rejected by the database'));
  });
}

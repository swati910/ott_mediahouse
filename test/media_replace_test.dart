import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/provider/videoProvider.dart';
import 'package:media_house/app/ui/pages/uploadContent_page/component/upload_media_helpers.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(VideoProvider provider, Widget child) =>
    ChangeNotifierProvider<VideoProvider>.value(
      value: provider,
      child: MaterialApp(home: Scaffold(body: child)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Poster preview Replace', () {
    testWidgets('routes Replace to the tile\'s own upload callback',
        (tester) async {
      final provider = VideoProvider();
      var replaceCalls = 0;
      await tester.pumpWidget(_host(
        provider,
        Builder(
          builder: (context) => UploadMediaHelpers.buildImagePreview(
            'https://cdn.example.com/posters/hindi_p1.jpg',
            'Poster 1',
            ThemeData(),
            context,
            onReplace: () => replaceCalls++,
          ),
        ),
      ));
      await tester.tap(find.text('Replace'));
      await tester.pump();
      expect(replaceCalls, 1);
    });

    testWidgets('is disabled and labelled while that poster is replacing',
        (tester) async {
      final provider = VideoProvider();
      var replaceCalls = 0;
      await tester.pumpWidget(_host(
        provider,
        Builder(
          builder: (context) => UploadMediaHelpers.buildImagePreview(
            'https://cdn.example.com/posters/hindi_p1.jpg',
            'Poster 1',
            ThemeData(),
            context,
            isBusy: true,
            onReplace: () => replaceCalls++,
          ),
        ),
      ));
      expect(find.text('Replace'), findsNothing);
      await tester.tap(find.text('Replacing...'));
      await tester.pump();
      expect(replaceCalls, 0, reason: 'no duplicate upload while busy');
    });

    testWidgets('a new URL rebuilds the preview (no stale image)',
        (tester) async {
      final provider = VideoProvider();
      Widget build(String url) => _host(
            provider,
            Builder(
              builder: (context) => UploadMediaHelpers.buildImagePreview(
                  url, 'Poster 1', ThemeData(), context,
                  onReplace: () {}),
            ),
          );
      await tester.pumpWidget(build('https://cdn.example.com/p/old.jpg'));
      expect(find.byKey(const ValueKey('image-preview::https://cdn.example.com/p/old.jpg')),
          findsOneWidget);
      await tester.pumpWidget(build('https://cdn.example.com/p/new.jpg'));
      expect(find.byKey(const ValueKey('image-preview::https://cdn.example.com/p/old.jpg')),
          findsNothing);
      expect(find.byKey(const ValueKey('image-preview::https://cdn.example.com/p/new.jpg')),
          findsOneWidget);
    });
  });
}

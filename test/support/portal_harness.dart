import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/storage/storage_service.dart';
import 'package:media_house/app/provider/content_provider.dart';
import 'package:media_house/app/provider/graphProvider.dart';
import 'package:media_house/app/provider/mediaHouseProvider.dart';
import 'package:media_house/app/provider/notification_provider.dart';
import 'package:media_house/app/provider/notification_settings_provider.dart';
import 'package:media_house/app/provider/series_provider.dart';
import 'package:media_house/app/provider/settelementProvider.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/provider/sign_up_provider.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/provider/ticketProvider.dart';
import 'package:media_house/app/provider/user_provider.dart';
import 'package:media_house/app/provider/videoProvider.dart';
import 'package:media_house/app/provider/wallet_provider.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared harness for portal navigation tests (one dashboard scenario per
/// file: the Syncfusion chart's teardown error stops a test's app from
/// unmounting fully, which would leak into the next test in the file).

/// OTP verification that succeeds without a backend.
class OkUserProvider extends UserProvider {
  @override
  Future<Map<String, dynamic>> verifyOtp(
          String mobile, String otp, BuildContext context) async =>
      {'success': true, 'message': 'Signed in'};
}

http.Response _json(Object b, [int s = 200]) => http.Response(jsonEncode(b), s,
    headers: {'content-type': 'application/json'});

/// Records platform calls such as `SystemNavigator.pop` (Exit).
final platformCalls = <String>[];

class PortalHarness {
  static void install() {
    setUpAll(() async {
      SharedPreferences.setMockInitialValues({
        'loggedUser': jsonEncode({'id': 7, 'firstName': 'Demo'}),
        'MediaHouse': jsonEncode({'id': 3, 'mediaHouseName': 'Demo House'}),
      });
      FlutterSecureStorage.setMockInitialValues({});
      await StorageService.initialize();
      // Real text metrics (the default test font is ~2x wider).
      const dir =
          '/Users/swatinavale/workspace/SDK/flutter/bin/cache/artifacts/material_fonts';
      final loader = FontLoader('Roboto');
      for (final f in [
        'Roboto-Regular.ttf',
        'Roboto-Medium.ttf',
        'Roboto-Bold.ttf'
      ]) {
        final file = File('$dir/$f');
        if (file.existsSync()) {
          loader.addFont(
              Future.value(ByteData.view(file.readAsBytesSync().buffer)));
        }
      }
      await loader.load();
    });

    setUp(() {
      platformCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        platformCalls.add(call.method);
        return null;
      });
    });
  }

  static Widget app(Widget home,
          {UserProvider? user, NavigatorObserver? observer}) =>
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider(isDark: false)),
          ChangeNotifierProvider<UserProvider>(
              create: (_) => user ?? UserProvider()),
          ChangeNotifierProvider(create: (_) => ContentProvider()),
          ChangeNotifierProvider(create: (_) => MediaHouseProvider()),
          ChangeNotifierProvider(create: (_) => VideoProvider()),
          ChangeNotifierProvider(create: (_) => TicketProvider()),
          ChangeNotifierProvider(create: (_) => SettelementProvider()),
          ChangeNotifierProvider(create: (_) => GraphProvider()),
          ChangeNotifierProvider(create: (_) => ShortProvider()),
          ChangeNotifierProvider(create: (_) => SeriesProvider()),
          ChangeNotifierProvider(create: (_) => SignUpProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => NotificationSettingsProvider()),
          ChangeNotifierProvider(create: (_) => WalletProvider()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: home,
          navigatorObservers: [if (observer != null) observer],
        ),
      );

  /// Runs [body] against an empty backend. The dashboard's revenue graph
  /// (not under test) reads a web-only JS global on the test VM.
  static Future<void> run(WidgetTester tester, Future<void> Function() body) {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      final t = d.toString();
      if (d.library == 'image resource service') return;
      if (t.contains('RenderChartFadeTransition')) return;
      previous?.call(d);
    };
    addTearDown(() => FlutterError.onError = previous);
    final done = Completer<void>();
    runZonedGuarded(() async {
      await http.runWithClient(body,
          () => MockClient((_) async => _json({'success': true, 'data': {}})));
      done.complete();
    }, (e, st) {
      if ('$st'.contains('universal_html')) return;
      if (!done.isCompleted) done.completeError(e, st);
    });
    return done.future;
  }

  static Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  static Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  static Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }
}

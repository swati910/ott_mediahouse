// Portal smoke test: renders every portal screen in light and dark theme at
// desktop (1440), tablet (800) and phone (390) widths, against a failing
// (HTTP 500) and an empty backend, and fails on any exception, layout
// overflow, raw error text, or a spinner still running after 10 seconds.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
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
import 'package:media_house/app/ui/pages/allContent_page/allContent.dart';
import 'package:media_house/app/ui/pages/analytics_page/analyticsPage.dart';
import 'package:media_house/app/ui/pages/dashboard_page/dashboardpage.dart';
import 'package:media_house/app/ui/pages/document_page/documentpage.dart';
import 'package:media_house/app/ui/pages/help%20support%20page/helpDesk.dart';
import 'package:media_house/app/ui/pages/notification_page/notifications_screen.dart';
import 'package:media_house/app/ui/pages/profile%20page/ProfilePage.dart';
import 'package:media_house/app/ui/pages/profile%20page/component/EditProfilePage.dart';
import 'package:media_house/app/ui/pages/released_content_page/released_content.dart';
import 'package:media_house/app/ui/pages/revenue_management_page/revenue_management_page.dart';
import 'package:media_house/app/ui/pages/settings_page/settings_page.dart';
import 'package:media_house/app/ui/pages/settlemet_page/SettlementPage.dart';
import 'package:media_house/app/ui/pages/wallet_page/wallet_page.dart';
import 'package:media_house/app/ui/pages/sign%20in%20page/SignInPage.dart';
import 'package:media_house/app/ui/pages/sign%20up%20page/SignUpPage.dart';
import 'package:media_house/app/ui/pages/sign%20in%20page/forgot_password_pages.dart';
import 'package:media_house/app/ui/pages/sign%20in%20page/otp_screen.dart';
import 'package:media_house/app/ui/pages/movie%20details%20page/MovieDetailsPage.dart';
import 'package:media_house/app/ui/pages/sereis/components/series_details_page.dart';
import 'package:media_house/app/ui/pages/shorts/components/short_master_page.dart';
import 'package:media_house/app/ui/pages/uploadContent_page/select_upload_type.dart';
import 'package:media_house/app/ui/pages/uploadContent_page/upload_video.dart';
import 'package:media_house/app/ui/pages/editMovie.dart';
import 'package:media_house/domain/entities/content.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final pages = <String, Widget Function()>{
  'Dashboard': () => DashboardPage(),
  'Released Content': () => ReleasedContentPage(),
  'All Content': () => AllContentPage(),
  'Analytics': () => AnalyticsPage(),
  'Revenue Management': () => const RevenueManagementPage(),
  'Documents': () => DocumentsPage(),
  'Settlement': () => SettlementPage(),
  'Wallet': () => WalletPage(),
  'Notifications': () => NotificationsScreen(),
  'Profile': () => ProfilePage(),
  'Settings': () => ProductionSettingsPage(),
  'Help Desk': () => HelpDeskPage(),
  'Edit Profile': () => EditProfilePage(),
  'Sign In': () => const SignInPage(),
  'Sign Up': () => const SignUpPage(),
  'Forgot Password': () => const ForgotPasswordPage(),
  'OTP': () =>
      const OtpVerificationPage(mobileNumber: '9999999999', password: 'x'),
  for (var t = 0; t < 9; t++)
    'Content Details tab $t': () => MovieDetailsPage(movieId: 7, initialTab: t),
  'Series Details': () => SeriesDetailsPage(
      seriesId: 9, content: Content(id: 9, type: 'SERIES', title: 'S')),
  'Mini Series Details': () => const ShortMasterPage(shortId: 5),
  'Upload Type Dialog': () => const SelectUploadTypeDialog(),
  'Upload Movie': () =>
      const UploadVideoWidget(uploadType: UploadContentType.movie),
  'Edit Content': () =>
      EditVideoMovie(movie: Content(id: 7, type: 'MOVIE', title: 'T')),
};

http.Response j(Object b, [int s = 200]) => http.Response(jsonEncode(b), s,
    headers: {'content-type': 'application/json'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'loggedUser': jsonEncode({'id': 7, 'firstName': 'Demo'}),
      'MediaHouse': jsonEncode({'id': 3, 'mediaHouseName': 'Demo House'}),
    });
    FlutterSecureStorage.setMockInitialValues({});
    await StorageService.initialize();
    // Real Roboto metrics: the default test font draws every glyph as a
    // full-em square (about 2x wider), which would report false overflows.
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    final dir = '$root/bin/cache/artifacts/material_fonts';
    final loader = FontLoader('Roboto');
    for (final f in [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
      'Roboto-Black.ttf'
    ]) {
      final file = File('$dir/$f');
      if (file.existsSync()) {
        loader.addFont(
            Future.value(ByteData.view(file.readAsBytesSync().buffer)));
      }
    }
    await loader.load();
  });

  final modes = <String, http.Response Function(http.Request)>{
    'fail500': (_) => j({'message': 'Internal error'}, 500),
    'empty': (_) => j({'success': true, 'data': {}}),
  };

  for (final entry in pages.entries) {
    for (final mode in modes.entries) {
      for (final dark in [false, true]) {
        for (final w in [1440.0, 800.0, 390.0]) {
          final label =
              '${entry.key} | ${mode.key} | ${dark ? 'dark' : 'light'} | ${w.toInt()}';
          testWidgets(label, (tester) async {
            final problems = <String>[];
            tester.view.physicalSize = Size(w, 1000);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);
            final prev = FlutterError.onError;
            FlutterError.onError = (d) {
              final t = d.toString();
              if (d.library == 'image resource service') return;
              if (t.contains('RenderChartFadeTransition')) return;
              final first = t
                  .split('\n')
                  .where((l) => l.trim().isNotEmpty && !l.startsWith('═'))
                  .take(3)
                  .join(' / ');
              final loc = RegExp(r'(package:media_house/|lib/app/)[^\s)]+:\d+')
                  .allMatches(t)
                  .take(2)
                  .map((m) => m.group(0))
                  .join(' <- ');
              problems.add('FLUTTER_ERROR: $first @ $loc');
            };
            addTearDown(() => FlutterError.onError = prev);
            final client = MockClient((r) async => mode.value(r));
            final done = Completer<void>();
            runZonedGuarded(() async {
              await http.runWithClient(() async {
                await tester.pumpWidget(MultiProvider(
                  providers: [
                    ChangeNotifierProvider(
                        create: (_) => ThemeProvider(isDark: dark)),
                    ChangeNotifierProvider(create: (_) => UserProvider()),
                    ChangeNotifierProvider(create: (_) => ContentProvider()),
                    ChangeNotifierProvider(create: (_) => MediaHouseProvider()),
                    ChangeNotifierProvider(create: (_) => VideoProvider()),
                    ChangeNotifierProvider(create: (_) => TicketProvider()),
                    ChangeNotifierProvider(
                        create: (_) => SettelementProvider()),
                    ChangeNotifierProvider(create: (_) => GraphProvider()),
                    ChangeNotifierProvider(create: (_) => ShortProvider()),
                    ChangeNotifierProvider(create: (_) => SeriesProvider()),
                    ChangeNotifierProvider(create: (_) => SignUpProvider()),
                    ChangeNotifierProvider(
                        create: (_) => NotificationProvider()),
                    ChangeNotifierProvider(
                        create: (_) => NotificationSettingsProvider()),
                    ChangeNotifierProvider(create: (_) => WalletProvider()),
                  ],
                  child: Builder(builder: (context) {
                    final theme =
                        dark ? AppTheme.darkTheme : AppTheme.lightTheme;
                    return MaterialApp(
                        theme: theme, home: Scaffold(body: entry.value()));
                  }),
                ));
                for (var i = 0; i < 20; i++) {
                  await tester.pump(const Duration(milliseconds: 500));
                }
                final spinners =
                    find.byType(CircularProgressIndicator).evaluate().length;
                if (spinners > 0) problems.add('SPINNER_AFTER_10S: $spinners');
                final errTexts = find
                    .textContaining(
                        RegExp(r'Exception|Error:|null|Instance of'))
                    .evaluate()
                    .map((e) => (e.widget as Text).data ?? '')
                    .take(3)
                    .toList();
                if (errTexts.isNotEmpty) problems.add('RAW_TEXT: $errTexts');
                await tester.pumpWidget(const SizedBox());
                await tester.pump(const Duration(seconds: 5));
              }, () => client);
              done.complete();
            }, (e, st) {
              if ('$st'.contains('universal_html')) return;
              final loc = RegExp(r'package:media_house/[^\s)]+')
                  .allMatches('$st')
                  .take(2)
                  .map((m) => m.group(0))
                  .join(' <- ');
              problems.add('ZONE_ERROR: ${'$e'.split('\n').first} @ $loc');
              if (!done.isCompleted) done.complete();
            });
            await done.future;
            expect(problems.toSet(), isEmpty, reason: label);
          });
        }
      }
    }
  }
}

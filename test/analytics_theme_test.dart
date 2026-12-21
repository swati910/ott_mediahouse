import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/analytics/movie_revenue_analytics_service.dart';
import 'package:media_house/app/provider/graphProvider.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/ui/pages/analytics_page/movie_revenue_analytics_section.dart';
import 'package:media_house/app/widget/TopMoviesLineGraph.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

/// WCAG contrast ratio of [fg] (alpha-blended over [bg]) against [bg].
double _contrast(Color fg, Color bg) {
  final blended = Color.alphaBlend(fg, bg);
  final a = blended.computeLuminance();
  final b = bg.computeLuminance();
  final hi = a > b ? a : b;
  final lo = a > b ? b : a;
  return (hi + 0.05) / (lo + 0.05);
}

Color _textColor(WidgetTester tester, String text) {
  final widget = tester.widget<Text>(find.text(text).first);
  return widget.style!.color!;
}

/// Serves graph data without the network or stored session.
class _FakeGraphProvider extends GraphProvider {
  void _fill() {
    graphData = [
      {'label': 'Alpha', 'value': 12},
      {'label': 'Beta', 'value': 30},
      {'label': 'Gamma', 'value': 21},
    ];
    notifyListeners();
  }

  @override
  Future<void> fetchTopRatedMovieGraph(context, int selectedTimeRange) async =>
      _fill();

  @override
  Future<void> fetchTopPerformingMovieGraph(
          context, int selectedTimeRange) async =>
      _fill();
}

String _contentPage(List<Map<String, dynamic>> items) => jsonEncode({
      'success': true,
      'data': {'contentList': items, 'totalPages': 1, 'currentPage': 0},
    });

void main() {
  final themes = {
    'light': AppTheme.lightTheme,
    'dark': AppTheme.darkTheme,
  };

  for (final entry in themes.entries) {
    final name = entry.key;
    final theme = entry.value;
    final surface = theme.cardColor;

    group('Analytics ($name theme)', () {
      testWidgets('movie revenue section text is readable on its card',
          (tester) async {
        tester.view.physicalSize = const Size(1400, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final service = MovieRevenueAnalyticsService(get: (url) async {
          final q = Uri.parse(url).queryParameters;
          if (url.contains('content-revenue')) {
            return AnalyticsHttpResult(
                200,
                jsonEncode({
                  'success': true,
                  'statusCode': 200,
                  'data': {
                    'customerPayment': 200,
                    'grossRevenue': 140,
                    'netRevenue': 126,
                  },
                }));
          }
          return AnalyticsHttpResult(
              200,
              q['type'] == 'MOVIE'
                  ? _contentPage([
                      {'id': 1, 'title': 'Movie A'}
                    ])
                  : _contentPage([]));
        });

        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MovieRevenueAnalyticsSection(
                theme: theme,
                service: service,
                productionHouseIdLoader: () async => 21,
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        for (final text in [
          'Movie Analytics',
          'Revenue Summary',
          'Select a movie to see its revenue.',
        ]) {
          expect(_contrast(_textColor(tester, text), surface),
              greaterThanOrEqualTo(4.5),
              reason: '"$text" on the card surface');
        }

        await tester.tap(find.byKey(const Key('movieAnalyticsDropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Movie A').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final card = find.byKey(const Key('movieAnalyticsCard:Net Revenue'));
        final cardTexts = tester.widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)));
        for (final t in cardTexts) {
          expect(_contrast(t.style!.color!, surface), greaterThanOrEqualTo(4.5),
              reason: '"${t.data}" in the revenue card');
        }
      });

      testWidgets('top content chart: readable header, axes, labels, tooltip',
          (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>(
                create: (_) => ThemeProvider(isDark: name == 'dark')),
            ChangeNotifierProvider<GraphProvider>(
                create: (_) => _FakeGraphProvider()),
          ],
          child: MaterialApp(
            theme: theme,
            home: Scaffold(
              backgroundColor: theme.scaffoldBackgroundColor,
              body: Container(
                height: 360,
                color: surface,
                child: const TopMoviesLineGraph(isRevenue: false),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(_contrast(_textColor(tester, 'Top Rated Content'), surface),
            greaterThanOrEqualTo(4.5));
        final active =
            tester.element(find.byType(TopMoviesLineGraph)).read<GraphProvider>()
                .activeButton;
        for (final label in ['Week', 'Month', 'Year', 'Custom Dates']) {
          // The selected range is white on the brand red; others sit on the
          // chart card.
          final bg = label == active ? theme.primaryColor : surface;
          expect(_contrast(_textColor(tester, label), bg),
              greaterThanOrEqualTo(4.5),
              reason: 'date range button "$label"');
        }

        final chart =
            tester.widget<SfCartesianChart>(find.byType(SfCartesianChart));
        expect(
            _contrast(chart.primaryXAxis.labelStyle!.color!, surface),
            greaterThanOrEqualTo(4.5));
        expect(
            _contrast(chart.primaryYAxis.labelStyle!.color!, surface),
            greaterThanOrEqualTo(4.5));
        final grid = chart.primaryYAxis.majorGridLines.color!;
        expect(_contrast(grid, surface), lessThan(1.6),
            reason: 'grid lines should stay subtle');

        final tooltip = chart.tooltipBehavior!;
        expect(_contrast(tooltip.textStyle!.color!, tooltip.color!),
            greaterThanOrEqualTo(4.5));
        expect(_contrast(tooltip.color!, surface), greaterThanOrEqualTo(3));

        final series = chart.series.single as LineSeries;
        expect(_contrast(series.color!, surface), greaterThanOrEqualTo(3),
            reason: 'line must stand out from the chart surface');
        expect(_contrast(series.dataLabelSettings.textStyle!.color!, surface),
            greaterThanOrEqualTo(4.5));

        await _unmountChart(tester);
      });
    });
  }
}

/// syncfusion_flutter_charts asserts "A disposed RenderObject was mutated"
/// (RenderChartFadeTransition) while its element unmounts in debug/test mode.
/// That is a library teardown quirk unrelated to theming, so unmount the
/// chart explicitly and ignore only that specific error.
Future<void> _unmountChart(WidgetTester tester) async {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = details.toString();
    if (text.contains('A disposed RenderObject was mutated') &&
        text.contains('RenderChartFadeTransition')) {
      return;
    }
    original?.call(details);
  };
  try {
    await tester.pumpWidget(const SizedBox());
  } finally {
    FlutterError.onError = original;
  }
}

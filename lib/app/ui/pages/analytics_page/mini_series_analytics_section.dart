import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/analytics/mini_series_analytics.dart';
import '../../../core/utils/sharepreferences.dart';
import 'analytics_colors.dart';
import 'analytics_summary_card.dart';

/// Loads the totals for the current production house.
typedef MiniSeriesTotalsLoader = Future<MiniSeriesAnalyticsTotals> Function();

Future<MiniSeriesAnalyticsTotals> _loadForSession() async {
  final mediaHouse = await LocalSharePreferences().getMediaHouse();
  final id = mediaHouse?.id;
  if (id == null || id == 0) {
    throw const MiniSeriesAnalyticsException('Production house not found.');
  }
  return MiniSeriesAnalyticsService().fetchTotals(id);
}

/// Mini-Series Views / Likes / Purchases totals for the Analytics page.
class MiniSeriesAnalyticsSection extends StatefulWidget {
  const MiniSeriesAnalyticsSection({
    super.key,
    required this.theme,
    this.loader,
  });

  final ThemeData theme;

  /// Defaults to the production house in the current session.
  final MiniSeriesTotalsLoader? loader;

  static const notAvailable = 'Not available';
  static const purchasesUnavailableTip =
      'The backend does not provide a Mini Series purchase count yet.';
  static const metricUnavailableTip =
      'The backend does not provide this Mini Series value yet.';

  @override
  State<MiniSeriesAnalyticsSection> createState() =>
      _MiniSeriesAnalyticsSectionState();
}

class _MiniSeriesAnalyticsSectionState
    extends State<MiniSeriesAnalyticsSection> {
  static final _numberFormat = NumberFormat('#,##0');

  late Future<MiniSeriesAnalyticsTotals> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<MiniSeriesAnalyticsTotals> _load() =>
      (widget.loader ?? _loadForSession)();

  void _retry() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final errorColor =
        analyticsIsDark(theme) ? Colors.red.shade300 : Colors.red.shade700;
    return FutureBuilder<MiniSeriesAnalyticsTotals>(
      future: _future,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final error = snapshot.hasError
            ? (snapshot.error is MiniSeriesAnalyticsException
                ? snapshot.error.toString()
                : 'Unable to load Mini Series analytics.')
            : null;
        final totals = snapshot.data;

        Widget card(String title, IconData icon, Color color,
            int? Function(MiniSeriesAnalyticsTotals t) pick,
            {required String unavailableTip}) {
          if (loading) {
            return AnalyticsSummaryCard(
              theme: theme,
              title: title,
              icon: icon,
              color: color,
              valueWidget: SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: analyticsAccentText(theme),
                ),
              ),
            );
          }
          if (error != null || totals == null) {
            return AnalyticsSummaryCard(
              theme: theme,
              title: title,
              icon: icon,
              color: color,
              value: '—',
            );
          }
          final value = pick(totals);
          return AnalyticsSummaryCard(
            theme: theme,
            title: title,
            icon: icon,
            color: color,
            value: value == null
                ? MiniSeriesAnalyticsSection.notAvailable
                : _numberFormat.format(value),
            tooltip: value == null ? unavailableTip : null,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mini-Series',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: analyticsAccentText(theme),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              totals != null && error == null
                  ? 'Totals across all ${totals.seriesCount} of your mini series.'
                  : 'Totals across all of your mini series.',
              style: TextStyle(color: analyticsSecondaryText(theme)),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.error_outline, size: 18, color: errorColor),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      error,
                      style: TextStyle(color: errorColor),
                    ),
                  ),
                  TextButton(
                    onPressed: _retry,
                    style: TextButton.styleFrom(
                      foregroundColor: analyticsAccentText(theme),
                    ),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final cardWidth = width > 760
                    ? (width - 24) / 3
                    : width > 520
                        ? (width - 12) / 2
                        : width;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: cardWidth,
                      child: card(
                          'Mini-Series Views',
                          Icons.visibility_outlined,
                          Colors.deepPurple,
                          (t) => t.views,
                          unavailableTip:
                              MiniSeriesAnalyticsSection.metricUnavailableTip),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: card(
                          'Mini-Series Likes',
                          Icons.thumb_up_alt_outlined,
                          Colors.pink,
                          (t) => t.likes,
                          unavailableTip:
                              MiniSeriesAnalyticsSection.metricUnavailableTip),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: card(
                          'Mini-Series Purchases',
                          Icons.shopping_bag_outlined,
                          Colors.teal,
                          (t) => t.purchases,
                          unavailableTip: MiniSeriesAnalyticsSection
                              .purchasesUnavailableTip),
                    ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../../data/models/response/mini_series_analytics_models.dart';
import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../core/analytics/mini_series_detail_analytics_service.dart';
import '../../../widget/content_details_kit.dart';
import 'mini_series_analytics_widgets.dart';
import 'mini_series_cast_crew_section.dart';
import 'mini_series_detail_widgets.dart';

/// Overview tab: Revenue Overview KPI cards, 62/38 Earnings Trend & Purchase
/// Breakdown charts, Episode Performance preview table, and preserved series
/// details (About + Cast & Crew).
class MiniSeriesOverviewTab extends StatelessWidget {
  const MiniSeriesOverviewTab({
    super.key,
    required this.detail,
    required this.sortedParts,
    required this.dateFilter,
    required this.onDateFilterChanged,
    required this.chartGroupBy,
    required this.onChartGroupByChanged,
    required this.summary,
    required this.summaryLoading,
    required this.summaryError,
    required this.onRetrySummary,
    required this.chartData,
    required this.chartLoading,
    required this.chartError,
    required this.onRetryChart,
    required this.episodeAnalytics,
    required this.episodesLoading,
    required this.episodesError,
    required this.onRetryEpisodes,
    required this.onViewAllEpisodes,
  });

  final ShortDetailModel detail;
  final List<ShortPartModel> sortedParts;

  final MiniSeriesDateFilter dateFilter;
  final ValueChanged<MiniSeriesDateFilter> onDateFilterChanged;

  final MiniSeriesChartGroupBy chartGroupBy;
  final ValueChanged<MiniSeriesChartGroupBy> onChartGroupByChanged;

  final MiniSeriesRevenueSummary? summary;
  final bool summaryLoading;
  final String? summaryError;
  final VoidCallback onRetrySummary;

  final MiniSeriesRevenueChartData? chartData;
  final bool chartLoading;
  final String? chartError;
  final VoidCallback onRetryChart;

  final List<MiniSeriesEpisodeAnalyticsItem> episodeAnalytics;
  final bool episodesLoading;
  final String? episodesError;
  final VoidCallback onRetryEpisodes;

  final VoidCallback onViewAllEpisodes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildRevenueHeader(theme),
        const SizedBox(height: 14),
        _buildSummaryCards(theme),
        const SizedBox(height: 20),
        _buildChartsRow(theme),
        const SizedBox(height: 20),
        _buildEpisodePerformanceCard(theme),
        const SizedBox(height: 20),
        _buildPreservedDetails(theme),
      ],
    );
  }

  Widget _buildRevenueHeader(ThemeData theme) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        Text(
          'Revenue Overview',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: msTextPrimary(theme),
            letterSpacing: -0.2,
          ),
        ),
        MsDateFilterDropdown(
          key: const Key('miniSeriesOverviewDateFilter'),
          value: dateFilter,
          onChanged: onDateFilterChanged,
        ),
      ],
    );
  }

  Widget _buildSummaryCards(ThemeData theme) {
    if (summaryLoading) {
      return LayoutBuilder(builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 4
            : (constraints.maxWidth >= 420 ? 2 : 1);
        const gap = 14.0;
        final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < 4; i++)
              SizedBox(
                width: w,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: msCardDecoration(theme),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MsSkeletonBox(width: 120, height: 16),
                      SizedBox(height: 18),
                      MsSkeletonBox(width: 140, height: 26),
                    ],
                  ),
                ),
              ),
          ],
        );
      });
    }

    if (summaryError != null) {
      return MsErrorBanner(
        key: const Key('miniSeriesSummaryError'),
        message: summaryError!,
        onRetry: onRetrySummary,
      );
    }

    final cards = [
      MsSummaryCard(
        key: const Key('kpiYourEarnings'),
        label: 'Your Earnings',
        value: formatMiniSeriesInr(summary?.productionHouseEarnings),
        icon: Icons.account_balance_wallet_outlined,
        highlighted: true,
        subtitle: summary?.productionHouseEarnings == null
            ? 'Not returned by API'
            : null,
      ),
      MsSummaryCard(
        key: const Key('kpiCustomerPayments'),
        label: 'Customer Payments',
        value: formatMiniSeriesInr(summary?.customerPayments),
        icon: Icons.payments_outlined,
        subtitle: summary?.customerPayments == null
            ? 'Not returned by API'
            : null,
      ),
      MsSummaryCard(
        key: const Key('kpiTransactions'),
        label: 'Transactions',
        value: formatMiniSeriesInt(summary?.transactionsCount),
        icon: Icons.swap_horiz_rounded,
        subtitle: summary?.transactionsCount == null
            ? 'Not returned by API'
            : null,
      ),
      MsSummaryCard(
        key: const Key('kpiUniqueBuyers'),
        label: 'Unique Buyers',
        value: formatMiniSeriesInt(summary?.uniqueBuyers),
        icon: Icons.people_outline_rounded,
        subtitle: summary?.uniqueBuyers == null
            ? 'Not returned by API'
            : null,
      ),
    ];

    return LayoutBuilder(builder: (context, constraints) {
      const gap = 14.0;
      final width = constraints.maxWidth;
      if (width >= 900) {
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                Expanded(child: cards[i]),
              ],
            ],
          ),
        );
      }
      final cols = width >= 380 ? 2 : 1;
      final cardWidth = (width - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final card in cards)
            SizedBox(width: cardWidth, child: card),
        ],
      );
    });
  }

  Widget _buildChartsRow(ThemeData theme) {
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      final trendCard = _EarningsTrendCard(
        chartData: chartData,
        loading: chartLoading,
        error: chartError,
        groupBy: chartGroupBy,
        onGroupByChanged: onChartGroupByChanged,
        onRetry: onRetryChart,
      );
      final breakdownCard = _PurchaseBreakdownCard(
        summary: summary,
        loading: summaryLoading,
        error: summaryError,
        onRetry: onRetrySummary,
      );

      if (wide) {
        return SizedBox(
          height: 320,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 62, child: trendCard),
              const SizedBox(width: 16),
              Expanded(flex: 38, child: breakdownCard),
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 300, child: trendCard),
          const SizedBox(height: 16),
          SizedBox(
            height: constraints.maxWidth < 460 ? 340 : 280,
            child: breakdownCard,
          ),
        ],
      );
    });
  }

  Widget _buildEpisodePerformanceCard(ThemeData theme) {
    return Container(
      key: const Key('miniSeriesEpisodePerformanceCard'),
      decoration: msCardDecoration(theme),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  'Episode Performance',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: msTextPrimary(theme),
                  ),
                ),
                TextButton(
                  key: const Key('viewAllEpisodesBtn'),
                  onPressed: onViewAllEpisodes,
                  style: TextButton.styleFrom(
                    foregroundColor: msAccentText(theme),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View All Episodes',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (episodesLoading)
            const MsTableSkeleton(rows: 4)
          else if (episodesError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: MsErrorBanner(
                message: episodesError!,
                onRetry: onRetryEpisodes,
                compact: true,
              ),
            )
          else
            _buildEpisodeTable(theme),
        ],
      ),
    );
  }

  Widget _buildEpisodeTable(ThemeData theme) {
    final rows = _mergeEpisodePreviewRows();
    if (rows.isEmpty) {
      return const MsEmptyState(
        icon: Icons.video_collection_outlined,
        title: 'No episodes available yet',
        subtitle: 'Add episodes from the Episodes tab to track performance.',
      );
    }

    return LayoutBuilder(builder: (context, constraints) {
      final minTableWidth = 680.0;
      final tableWidth = math.max(constraints.maxWidth, minTableWidth);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: tableWidth,
          child: Column(
            children: [
              // Table header
              Container(
                color: msTableHeaderBg(theme),
                padding: const EdgeInsets.symmetric(
                    horizontal: 20, vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text('Episode', style: _thStyle(theme)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Views',
                        textAlign: TextAlign.right,
                        style: _thStyle(theme),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Likes',
                        textAlign: TextAlign.right,
                        style: _thStyle(theme),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Direct Purchases',
                        textAlign: TextAlign.right,
                        style: _thStyle(theme),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Your Earnings',
                        textAlign: TextAlign.right,
                        style: _thStyle(theme),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: msBorderColor(theme)),
              for (var i = 0; i < rows.length; i++) ...[
                _EpisodePerfRowTile(row: rows[i]),
                if (i < rows.length - 1)
                  Divider(height: 1, color: msBorderColor(theme)),
              ],
            ],
          ),
        ),
      );
    });
  }

  TextStyle _thStyle(ThemeData theme) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: msTextSecondary(theme),
      );

  List<_EpisodePerfRow> _mergeEpisodePreviewRows() {
    final analyticsByEpId = <String, MiniSeriesEpisodeAnalyticsItem>{};
    final analyticsByNumber = <int, MiniSeriesEpisodeAnalyticsItem>{};
    for (final item in episodeAnalytics) {
      if (item.episodeId != null) {
        analyticsByEpId['${item.episodeId}'] = item;
      }
      if (item.partNumber != null) {
        analyticsByNumber[item.partNumber!] = item;
      }
    }

    final merged = <_EpisodePerfRow>[];
    if (sortedParts.isNotEmpty) {
      for (final p in sortedParts) {
        final a = (p.partId != null ? analyticsByEpId[p.partId!] : null) ??
            (p.partNumber != null ? analyticsByNumber[p.partNumber!] : null);
        merged.add(_EpisodePerfRow(
          number: p.partNumber ?? a?.partNumber,
          title: detailsText(p.title) ??
              detailsText(a?.title) ??
              'Episode ${p.partNumber ?? '-'}',
          thumbnail: detailsText(p.thumbnail) ?? a?.thumbnail,
          views: a?.views ?? p.views,
          likes: a?.likes ?? p.likes,
          directPurchases: a?.directPurchasesCount,
          earnings: a?.productionHouseEarnings,
        ));
      }
    } else {
      for (final a in episodeAnalytics) {
        merged.add(_EpisodePerfRow(
          number: a.partNumber,
          title: detailsText(a.title) ?? 'Episode ${a.partNumber ?? '-'}',
          thumbnail: a.thumbnail,
          views: a.views,
          likes: a.likes,
          directPurchases: a.directPurchasesCount,
          earnings: a.productionHouseEarnings,
        ));
      }
    }
    return merged.take(5).toList(growable: false);
  }

  Widget _buildPreservedDetails(ThemeData theme) {
    final languages = detailsList(
      (detail.languageList ?? const []).map((l) => l.language),
    );
    final category = detailsText(detail.category);
    final creator = detailsText(detail.creatorName);
    final rental = detailsText(detail.rentlDuration);
    final coinsPerPart = miniSeriesCoins(detail.coinsPerPart);
    final status = miniSeriesStatusLabel(detail.approvalStatus);
    final tags = detailsList(detail.tags);
    final totalParts = detail.totalParts ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MiniSeriesAboutSection(
          key: const Key('miniSeriesAbout'),
          theme: theme,
          description: detail.description,
          fields: [
            DetailsField('Creator', creator, icon: Icons.person_outline),
            DetailsField('Approval Status', status,
                icon: Icons.verified_outlined),
            DetailsField(
              'Uploaded On',
              miniSeriesDate(detail.uploadDateTime),
              icon: Icons.cloud_upload_outlined,
            ),
            DetailsField(
              'Approved On',
              miniSeriesDate(detail.approvedDateTime),
              icon: Icons.event_available_outlined,
            ),
            DetailsField('Rental Duration', rental, icon: Icons.timelapse),
            DetailsField('Category', category,
                icon: Icons.category_outlined),
            DetailsField(
              'Languages',
              languages.isEmpty ? null : languages.join(', '),
              icon: Icons.translate,
            ),
            DetailsField(
              'Total Episodes',
              totalParts > 0 ? '$totalParts' : null,
              icon: Icons.video_library_outlined,
            ),
            DetailsField('Coins Per Episode', coinsPerPart,
                icon: Icons.monetization_on_outlined),
            if (tags.isNotEmpty)
              DetailsField('Tags', tags.join(', '), icon: Icons.tag_rounded),
          ],
        ),
        const SizedBox(height: 18),
        MiniSeriesCastCrewSection(detail: detail),
      ],
    );
  }
}

class _EpisodePerfRow {
  const _EpisodePerfRow({
    required this.number,
    required this.title,
    required this.thumbnail,
    required this.views,
    required this.likes,
    required this.directPurchases,
    required this.earnings,
  });

  final int? number;
  final String title;
  final String? thumbnail;
  final int? views;
  final int? likes;
  final int? directPurchases;
  final num? earnings;
}

class _EpisodePerfRowTile extends StatelessWidget {
  const _EpisodePerfRowTile({required this.row});
  final _EpisodePerfRow row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final epLabel = row.number == null ? 'EP' : 'EP ${row.number}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Row(
              children: [
                MsEpisodeThumb(
                  url: row.thumbnail,
                  label: epLabel,
                  width: 54,
                  height: 36,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.number == null
                            ? row.title
                            : 'Episode ${row.number}: ${row.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: msTextPrimary(theme),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInt(row.views),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInt(row.likes),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInt(row.directPurchases),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInr(row.earnings),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: msTextPrimary(theme),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Earnings Trend Chart Card (62% width)
// ===========================================================================

class _EarningsTrendCard extends StatelessWidget {
  const _EarningsTrendCard({
    required this.chartData,
    required this.loading,
    required this.error,
    required this.groupBy,
    required this.onGroupByChanged,
    required this.onRetry,
  });

  final MiniSeriesRevenueChartData? chartData;
  final bool loading;
  final String? error;
  final MiniSeriesChartGroupBy groupBy;
  final ValueChanged<MiniSeriesChartGroupBy> onGroupByChanged;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('miniSeriesEarningsTrendCard'),
      padding: const EdgeInsets.all(20),
      decoration: msCardDecoration(theme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Earnings Trend',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: msTextPrimary(theme),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: msCardBg(theme),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: msBorderColor(theme)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<MiniSeriesChartGroupBy>(
                    key: const Key('miniSeriesChartInterval'),
                    value: groupBy,
                    isDense: true,
                    dropdownColor: msCardBg(theme),
                    icon: Icon(Icons.keyboard_arrow_down_rounded,
                        size: 18, color: msTextSecondary(theme)),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: msTextPrimary(theme),
                    ),
                    items: [
                      for (final g in MiniSeriesChartGroupBy.values)
                        DropdownMenuItem(value: g, child: Text(g.label)),
                    ],
                    onChanged: (v) {
                      if (v != null) onGroupByChanged(v);
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(child: _buildChartBody(theme)),
        ],
      ),
    );
  }

  Widget _buildChartBody(ThemeData theme) {
    if (loading) {
      return const MsSkeletonBox(height: double.infinity, radius: 10);
    }
    if (error != null) {
      return Center(
        child: MsErrorBanner(
          message: error!,
          onRetry: onRetry,
          compact: true,
        ),
      );
    }
    final points = chartData?.points ?? const [];
    if (points.isEmpty) {
      return const MsEmptyState(
        icon: Icons.show_chart_rounded,
        title: 'No earnings data for this period',
        subtitle: 'Earnings will plot here once paid transactions occur.',
      );
    }

    final spots = <FlSpot>[];
    double maxY = 0;
    for (var i = 0; i < points.length; i++) {
      final y = (points[i].earnings ?? 0).toDouble();
      if (y > maxY) maxY = y;
      spots.add(FlSpot(i.toDouble(), y));
    }
    final chartMaxY = maxY <= 0 ? 10.0 : maxY * 1.22;
    final yInterval = chartMaxY / 4;
    final labelStep = points.length <= 6
        ? 1
        : (points.length / 6).ceil();
    final gridColor = msIsDark(theme)
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFEFF2F6);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: math.max(0, points.length - 1).toDouble(),
        minY: 0,
        maxY: chartMaxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (_) => FlLine(
            color: gridColor,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 64,
              interval: yInterval,
              getTitlesWidget: (value, meta) {
                if (value > chartMaxY) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    formatMiniSeriesCompactInr(value),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: msTextSecondary(theme),
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if (idx < 0 || idx >= points.length) {
                  return const SizedBox.shrink();
                }
                final isEdge = idx == 0 || idx == points.length - 1;
                if (!isEdge && idx % labelStep != 0) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    points[idx].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: msTextSecondary(theme),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) =>
                msIsDark(theme) ? const Color(0xFF27272F) : kMiniSeriesDarkNavy,
            getTooltipItems: (touchedSpots) => [
              for (final s in touchedSpots)
                LineTooltipItem(
                  '${points[s.x.round()].label}\n${formatMiniSeriesInr(points[s.x.round()].earnings ?? s.y)}',
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: points.length > 2,
            curveSmoothness: 0.25,
            preventCurveOverShooting: true,
            color: kMiniSeriesPrimaryRed,
            barWidth: 2.6,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: points.length <= 31,
              getDotPainter: (spot, percent, bar, idx) => FlDotCirclePainter(
                radius: 3.5,
                color: kMiniSeriesPrimaryRed,
                strokeWidth: 1.5,
                strokeColor: msCardBg(theme),
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  kMiniSeriesPrimaryRed.withValues(alpha: 0.22),
                  kMiniSeriesPrimaryRed.withValues(alpha: 0.01),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Purchase Breakdown Donut Chart Card (38% width)
// ===========================================================================

class _PurchaseBreakdownCard extends StatelessWidget {
  const _PurchaseBreakdownCard({
    required this.summary,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final MiniSeriesRevenueSummary? summary;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('miniSeriesPurchaseBreakdownCard'),
      padding: const EdgeInsets.all(20),
      decoration: msCardDecoration(theme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Purchase Breakdown',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: msTextPrimary(theme),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(child: _buildBody(theme)),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (loading) {
      return const Center(
        child: MsSkeletonBox(width: 150, height: 150, radius: 75),
      );
    }
    if (error != null) {
      return Center(
        child: MsErrorBanner(
          message: error!,
          onRetry: onRetry,
          compact: true,
        ),
      );
    }
    if (summary == null || !summary!.hasReliableBreakdown) {
      return const MsEmptyState(
        icon: Icons.pie_chart_outline_rounded,
        title: 'Breakdown unavailable',
        subtitle:
            'The backend response did not include separate full-series, single-episode, and gift order counts.',
      );
    }

    final full = summary!.fullSeriesPurchasesCount ?? 0;
    final single = summary!.singleEpisodePurchasesCount ?? 0;
    final gifts = summary!.giftOrdersCount ?? 0;
    final total = full + single + gifts;

    if (total == 0) {
      return const MsEmptyState(
        icon: Icons.pie_chart_outline_rounded,
        title: 'No purchases yet',
        subtitle: 'Purchase categories will appear once orders are completed.',
      );
    }

    final sections = <PieChartSectionData>[
      if (full > 0)
        PieChartSectionData(
          value: full.toDouble(),
          color: kMiniSeriesPrimaryRed,
          radius: 26,
          showTitle: false,
        ),
      if (single > 0)
        PieChartSectionData(
          value: single.toDouble(),
          color: msIsDark(theme)
              ? const Color(0xFF475569)
              : kMiniSeriesDarkNavy,
          radius: 26,
          showTitle: false,
        ),
      if (gifts > 0)
        PieChartSectionData(
          value: gifts.toDouble(),
          color: msIsDark(theme)
              ? const Color(0xFF94A3B8)
              : kMiniSeriesLightGrey,
          radius: 26,
          showTitle: false,
        ),
    ];

    final navyColor =
        msIsDark(theme) ? const Color(0xFF475569) : kMiniSeriesDarkNavy;
    final greyColor =
        msIsDark(theme) ? const Color(0xFF94A3B8) : kMiniSeriesLightGrey;

    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 380;
      final donut = SizedBox(
        width: compact ? 124 : 156,
        height: compact ? 124 : 156,
        child: Stack(
          alignment: Alignment.center,
          children: [
            PieChart(
              PieChartData(
                sections: sections,
                centerSpaceRadius: compact ? 38 : 48,
                sectionsSpace: 2,
                startDegreeOffset: -90,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatMiniSeriesInt(total),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: msTextPrimary(theme),
                  ),
                ),
                Text(
                  'Purchases',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: msTextSecondary(theme),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      final legend = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LegendItem(
            color: kMiniSeriesPrimaryRed,
            label: 'Full Series',
            count: summary!.fullSeriesPurchasesCount,
          ),
          const SizedBox(height: 12),
          _LegendItem(
            color: navyColor,
            label: 'Single Episodes',
            count: summary!.singleEpisodePurchasesCount,
          ),
          const SizedBox(height: 12),
          _LegendItem(
            color: greyColor,
            label: 'Gifts',
            count: summary!.giftOrdersCount,
          ),
        ],
      );

      if (compact) {
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [donut, const SizedBox(height: 12), legend],
          ),
        );
      }

      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          donut,
          const SizedBox(width: 22),
          Flexible(child: legend),
        ],
      );
    });
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    required this.count,
  });

  final Color color;
  final String label;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: msTextSecondary(theme),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          formatMiniSeriesInt(count),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: msTextPrimary(theme),
          ),
        ),
      ],
    );
  }
}

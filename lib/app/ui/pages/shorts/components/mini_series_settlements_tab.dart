import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../data/models/response/mini_series_analytics_models.dart';
import '../../../../core/analytics/mini_series_detail_analytics_service.dart';
import 'mini_series_analytics_widgets.dart';

/// Settlements tab connected to `GET .../settlement-details`.
/// Shows 5 four-decimal summary cards, any legacy attribution gap notice from
/// the backend, and the settlement history table.
class MiniSeriesSettlementsTab extends StatefulWidget {
  const MiniSeriesSettlementsTab({
    super.key,
    required this.miniSeriesId,
    required this.service,
  });

  final int miniSeriesId;
  final MiniSeriesDetailAnalyticsService service;

  @override
  State<MiniSeriesSettlementsTab> createState() =>
      _MiniSeriesSettlementsTabState();
}

class _MiniSeriesSettlementsTabState extends State<MiniSeriesSettlementsTab>
    with AutomaticKeepAliveClientMixin {
  MiniSeriesDateFilter _dateFilter = const MiniSeriesDateFilter();
  MiniSeriesSettlementDetails? _details;
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.service.fetchSettlementDetails(
        widget.miniSeriesId,
        filter: _dateFilter,
      );
      if (!mounted) return;
      setState(() {
        _details = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final d = _details;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Text(
              'Settlement Overview',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: msTextPrimary(theme),
              ),
            ),
            MsDateFilterDropdown(
              value: _dateFilter,
              onChanged: (f) {
                setState(() => _dateFilter = f);
                _load();
              },
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_error != null)
          MsErrorBanner(message: _error!, onRetry: _load)
        else ...[
          _buildSummaryCards(theme, d),
          if (d?.attributionGapNote != null &&
              d!.attributionGapNote!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            MsInfoBanner(
              message: d.attributionGapNote!,
              icon: Icons.info_outline_rounded,
            ),
          ],
          const SizedBox(height: 18),
          Container(
            decoration: msCardDecoration(theme),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Settlement History',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: msTextPrimary(theme),
                    ),
                  ),
                ),
                if (_loading)
                  const MsTableSkeleton(rows: 4)
                else if (d == null || d.rows.isEmpty)
                  MsEmptyState(
                    icon: Icons.account_balance_outlined,
                    title: 'No settlement records tagged to this Mini Series',
                    subtitle: d?.hasLegacyAttributionGap == true
                        ? d?.attributionGapNote ??
                            'Legacy settlement rows are not content-tagged; no historical figures are invented.'
                        : 'Settled payout batches attributed to this Mini Series will appear here.',
                  )
                else
                  LayoutBuilder(builder: (context, constraints) {
                    final tableW = math.max(constraints.maxWidth, 920.0);
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: tableW,
                        child: Column(
                          children: [
                            Container(
                              color: msTableHeaderBg(theme),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 11),
                              child: Row(
                                children: [
                                  Expanded(
                                      flex: 2,
                                      child:
                                          Text('Reference', style: _th(theme))),
                                  Expanded(
                                      flex: 2,
                                      child: Text('Date', style: _th(theme))),
                                  Expanded(
                                      flex: 2,
                                      child: Text('Revenue',
                                          textAlign: TextAlign.right,
                                          style: _th(theme))),
                                  Expanded(
                                      flex: 1,
                                      child: Text('TDS',
                                          textAlign: TextAlign.right,
                                          style: _th(theme))),
                                  Expanded(
                                      flex: 2,
                                      child: Text('Other Deductions',
                                          textAlign: TextAlign.right,
                                          style: _th(theme))),
                                  Expanded(
                                      flex: 2,
                                      child: Text('Final Settlement',
                                          textAlign: TextAlign.right,
                                          style: _th(theme))),
                                  Expanded(
                                      flex: 2,
                                      child: Text('Status',
                                          textAlign: TextAlign.center,
                                          style: _th(theme))),
                                ],
                              ),
                            ),
                            Divider(height: 1, color: msBorderColor(theme)),
                            for (var i = 0; i < d.rows.length; i++) ...[
                              _row(theme, d.rows[i]),
                              if (i < d.rows.length - 1)
                                Divider(height: 1, color: msBorderColor(theme)),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSummaryCards(ThemeData theme, MiniSeriesSettlementDetails? d) {
    final cards = [
      MsSummaryCard(
        label: 'Total Earnings',
        value: _loading ? '...' : formatMiniSeriesInr(d?.totalEarnings),
        icon: Icons.account_balance_wallet_outlined,
        highlighted: true,
      ),
      MsSummaryCard(
        label: 'Settled Amount',
        value: _loading ? '...' : formatMiniSeriesInr(d?.settledAmount),
        icon: Icons.check_circle_outline_rounded,
      ),
      MsSummaryCard(
        label: 'Pending Amount',
        value: _loading ? '...' : formatMiniSeriesInr(d?.pendingAmount),
        icon: Icons.schedule_rounded,
      ),
      MsSummaryCard(
        label: 'Total Deductions',
        value: _loading ? '...' : formatMiniSeriesInr(d?.totalDeductions),
        icon: Icons.remove_circle_outline_rounded,
      ),
      MsSummaryCard(
        label: 'Net Payable Amount',
        value: _loading ? '...' : formatMiniSeriesInr(d?.netPayableAmount),
        icon: Icons.payments_outlined,
      ),
    ];

    return LayoutBuilder(builder: (context, constraints) {
      const gap = 12.0;
      final w = constraints.maxWidth;
      if (w >= 1000) {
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
      final cols = w >= 620 ? 3 : (w >= 380 ? 2 : 1);
      final cardW = (w - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final c in cards) SizedBox(width: cardW, child: c),
        ],
      );
    });
  }

  Widget _row(ThemeData theme, MiniSeriesSettlementRow r) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              r.reference ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesDate(r.settlementDate),
              style: TextStyle(fontSize: 12.5, color: msTextSecondary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInr(r.revenueAmount),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12.5, color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              formatMiniSeriesInr(r.tds),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12.5, color: msTextSecondary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInr(r.otherDeductions),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12.5, color: msTextSecondary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInr(r.finalSettlementAmount),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: msAccentText(theme),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Center(
              child: MsStatusBadge.fromStatus(r.status, theme),
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _th(ThemeData theme) => TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: msTextSecondary(theme),
      );
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../data/models/response/mini_series_analytics_models.dart';
import '../../../../core/analytics/mini_series_detail_analytics_service.dart';
import 'mini_series_analytics_widgets.dart';

/// Gifts tab connected to `GET .../gift-purchases`.
/// Never exposes complete gift redemption codes.
class MiniSeriesGiftsTab extends StatefulWidget {
  const MiniSeriesGiftsTab({
    super.key,
    required this.miniSeriesId,
    required this.service,
  });

  final int miniSeriesId;
  final MiniSeriesDetailAnalyticsService service;

  @override
  State<MiniSeriesGiftsTab> createState() => _MiniSeriesGiftsTabState();
}

class _MiniSeriesGiftsTabState extends State<MiniSeriesGiftsTab>
    with AutomaticKeepAliveClientMixin {
  final _searchCtrl = TextEditingController();
  MiniSeriesDateFilter _dateFilter = const MiniSeriesDateFilter();
  String? _statusFilter;

  MiniSeriesGiftPurchasesData? _data;
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load(int page) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.service.fetchGiftPurchases(
        widget.miniSeriesId,
        status: _statusFilter,
        keyword: _searchCtrl.text.trim(),
        filter: _dateFilter,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _data = res;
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
    final summary = _data?.summary;
    final page = _data?.page;
    final items = page?.items ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSummaryCards(theme, summary),
        const SizedBox(height: 18),
        Container(
          decoration: msCardDecoration(theme),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Gift Transactions',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: msTextPrimary(theme),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 240,
                          child: MsSearchField(
                            controller: _searchCtrl,
                            hint: 'Search purchaser or order ID',
                            onSubmitted: (_) => _load(0),
                          ),
                        ),
                        MsDateFilterDropdown(
                          value: _dateFilter,
                          onChanged: (f) {
                            setState(() => _dateFilter = f);
                            _load(0);
                          },
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: msCardBg(theme),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: msBorderColor(theme)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String?>(
                              value: _statusFilter,
                              isDense: true,
                              dropdownColor: msCardBg(theme),
                              items: const [
                                DropdownMenuItem(
                                    value: null, child: Text('All Statuses')),
                                DropdownMenuItem(
                                    value: 'PURCHASED',
                                    child: Text('Purchased')),
                                DropdownMenuItem(
                                    value: 'PARTIALLY_CLAIMED',
                                    child: Text('Partially Claimed')),
                                DropdownMenuItem(
                                    value: 'CLAIMED', child: Text('Claimed')),
                                DropdownMenuItem(
                                    value: 'EXPIRED', child: Text('Expired')),
                              ],
                              onChanged: (v) {
                                setState(() => _statusFilter = v);
                                _load(0);
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_loading)
                const MsTableSkeleton(rows: 5)
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: MsErrorBanner(
                      message: _error!, onRetry: () => _load(0)),
                )
              else if (items.isEmpty)
                const MsEmptyState(
                  icon: Icons.card_giftcard_outlined,
                  title: 'No gift purchases yet',
                  subtitle:
                      'Gift orders purchased for this Mini Series will appear here. Gift redemptions are not counted as additional payments.',
                )
              else
                LayoutBuilder(builder: (context, constraints) {
                  final tableW = math.max(constraints.maxWidth, 940.0);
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
                                    child: Text('Purchaser', style: _th(theme))),
                                Expanded(
                                    flex: 2,
                                    child: Text('Gift Type / Code',
                                        style: _th(theme))),
                                Expanded(
                                    flex: 1,
                                    child: Text('Qty',
                                        textAlign: TextAlign.right,
                                        style: _th(theme))),
                                Expanded(
                                    flex: 2,
                                    child: Text('Amount',
                                        textAlign: TextAlign.right,
                                        style: _th(theme))),
                                Expanded(
                                    flex: 2,
                                    child: Text('Your Earnings',
                                        textAlign: TextAlign.right,
                                        style: _th(theme))),
                                Expanded(
                                    flex: 2,
                                    child: Text('Status',
                                        textAlign: TextAlign.center,
                                        style: _th(theme))),
                                Expanded(
                                    flex: 2,
                                    child: Text('Date',
                                        textAlign: TextAlign.right,
                                        style: _th(theme))),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: msBorderColor(theme)),
                          for (var i = 0; i < items.length; i++) ...[
                            _giftRow(theme, items[i]),
                            if (i < items.length - 1)
                              Divider(height: 1, color: msBorderColor(theme)),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
              if (page != null && !_loading && _error == null) ...[
                Divider(height: 1, color: msBorderColor(theme)),
                MsPaginationBar(
                  page: page.page,
                  totalPages: page.effectiveTotalPages,
                  totalElements: page.effectiveTotalElements,
                  canNext: page.canGoNext,
                  onPageChanged: _load,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCards(ThemeData theme, MiniSeriesGiftSummary? s) {
    final cards = [
      MsSummaryCard(
        label: 'Total Gift Orders',
        value: _loading ? '...' : formatMiniSeriesInt(s?.totalGiftOrders),
        icon: Icons.card_giftcard_outlined,
      ),
      MsSummaryCard(
        label: 'Total Gift Units',
        value: _loading ? '...' : formatMiniSeriesInt(s?.totalGiftUnits),
        icon: Icons.inventory_2_outlined,
      ),
      MsSummaryCard(
        label: 'Redeemed Gifts',
        value: _loading ? '...' : formatMiniSeriesInt(s?.redeemedGifts),
        icon: Icons.check_circle_outline_rounded,
      ),
      MsSummaryCard(
        label: 'Unredeemed Gifts',
        value: _loading ? '...' : formatMiniSeriesInt(s?.unredeemedGifts),
        icon: Icons.hourglass_bottom_rounded,
      ),
      MsSummaryCard(
        label: 'Gift Revenue',
        value: _loading ? '...' : formatMiniSeriesInr(s?.giftRevenue),
        icon: Icons.account_balance_wallet_outlined,
        highlighted: true,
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

  Widget _giftRow(ThemeData theme, MiniSeriesGiftOrder g) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g.purchaserName ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: msTextPrimary(theme)),
                ),
                if (g.orderReference != null)
                  Text(
                    g.orderReference!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: 11, color: msTextSecondary(theme)),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g.giftType ?? 'Gift',
                  style: TextStyle(fontSize: 12.5, color: msTextPrimary(theme)),
                ),
                if (g.maskedCode != null)
                  Text(
                    g.maskedCode!,
                    style:
                        TextStyle(fontSize: 11, color: msTextSecondary(theme)),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              formatMiniSeriesInt(g.quantity),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInr(g.amount),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInr(g.productionHouseEarnings),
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
              child: MsStatusBadge.fromStatus(g.status, theme),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesDateTime(g.purchasedAt),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 11.5, color: msTextSecondary(theme)),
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

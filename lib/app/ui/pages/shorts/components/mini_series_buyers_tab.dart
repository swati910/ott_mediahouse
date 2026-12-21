import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../data/models/response/mini_series_analytics_models.dart';
import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../core/analytics/mini_series_detail_analytics_service.dart';
import 'mini_series_analytics_widgets.dart';

/// Buyers tab connected to `GET .../buyers` and `GET .../buyers/{customerId}/purchase-history`.
class MiniSeriesBuyersTab extends StatefulWidget {
  const MiniSeriesBuyersTab({
    super.key,
    required this.miniSeriesId,
    required this.service,
    required this.parts,
  });

  final int miniSeriesId;
  final MiniSeriesDetailAnalyticsService service;
  final List<ShortPartModel> parts;

  @override
  State<MiniSeriesBuyersTab> createState() => _MiniSeriesBuyersTabState();
}

class _MiniSeriesBuyersTabState extends State<MiniSeriesBuyersTab>
    with AutomaticKeepAliveClientMixin {
  final _searchCtrl = TextEditingController();
  MiniSeriesDateFilter _dateFilter = const MiniSeriesDateFilter();
  String _typeFilter = 'ALL';
  int? _episodeFilter;

  AnalyticsPage<MiniSeriesBuyerSummary>? _page;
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
      final res = await widget.service.fetchBuyers(
        widget.miniSeriesId,
        keyword: _searchCtrl.text.trim(),
        filter: _dateFilter,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _page = res;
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

  List<MiniSeriesBuyerSummary> _filteredItems() {
    final all = _page?.items ?? const [];
    return all.where((b) {
      if (_typeFilter == 'FULL' && !b.isFullSeries) return false;
      if (_typeFilter == 'EPISODE' &&
          (b.isFullSeries || (b.purchasedEpisodeCount ?? 0) <= 0)) {
        return false;
      }
      if (_episodeFilter != null &&
          !b.purchasedEpisodeNumbers.contains(_episodeFilter)) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  void _openBuyerHistory(MiniSeriesBuyerSummary buyer) {
    if (buyer.customerId == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => _BuyerHistoryDialog(
        miniSeriesId: widget.miniSeriesId,
        buyer: buyer,
        service: widget.service,
        dateFilter: _dateFilter,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final items = _filteredItems();
    final hasClientFilter = _typeFilter != 'ALL' || _episodeFilter != null;

    return Container(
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
                  'Buyers',
                  style: TextStyle(
                    fontSize: 18,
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
                        hint: 'Search buyer name or ID',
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
                    _dropdownBox(
                      theme,
                      DropdownButton<String>(
                        value: _typeFilter,
                        isDense: true,
                        dropdownColor: msCardBg(theme),
                        items: const [
                          DropdownMenuItem(
                              value: 'ALL', child: Text('All Purchase Types')),
                          DropdownMenuItem(
                              value: 'FULL', child: Text('Full Series Buyers')),
                          DropdownMenuItem(
                              value: 'EPISODE',
                              child: Text('Episode Buyers Only')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _typeFilter = v);
                        },
                      ),
                    ),
                    if (widget.parts.isNotEmpty)
                      _dropdownBox(
                        theme,
                        DropdownButton<int?>(
                          value: _episodeFilter,
                          isDense: true,
                          dropdownColor: msCardBg(theme),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('All Episodes'),
                            ),
                            for (final p in widget.parts)
                              if (p.partNumber != null)
                                DropdownMenuItem<int?>(
                                  value: p.partNumber,
                                  child: Text('Episode ${p.partNumber}'),
                                ),
                          ],
                          onChanged: (v) => setState(() => _episodeFilter = v),
                        ),
                      ),
                  ],
                ),
                if (hasClientFilter) ...[
                  const SizedBox(height: 10),
                  const MsInfoBanner(
                    message:
                        'Purchase type and episode filters apply to the currently loaded page because the buyers API supports keyword and date filters only.',
                  ),
                ],
              ],
            ),
          ),
          if (_loading)
            const MsTableSkeleton(rows: 5)
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: MsErrorBanner(message: _error!, onRetry: () => _load(0)),
            )
          else if (items.isEmpty)
            const MsEmptyState(
              icon: Icons.people_outline_rounded,
              title: 'No buyers found',
              subtitle:
                  'Try adjusting your search or date filter to view Mini Series buyers.',
            )
          else
            LayoutBuilder(builder: (context, constraints) {
              final tableW = math.max(constraints.maxWidth, 860.0);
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
                                flex: 3, child: Text('Buyer', style: _th(theme))),
                            Expanded(
                                flex: 2,
                                child: Text('Purchase Type', style: _th(theme))),
                            Expanded(
                                flex: 2,
                                child: Text('Episodes Bought',
                                    style: _th(theme))),
                            Expanded(
                                flex: 2,
                                child: Text('Total Paid',
                                    textAlign: TextAlign.right,
                                    style: _th(theme))),
                            Expanded(
                                flex: 2,
                                child: Text('Latest Purchase',
                                    textAlign: TextAlign.right,
                                    style: _th(theme))),
                            const SizedBox(width: 110),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: msBorderColor(theme)),
                      for (var i = 0; i < items.length; i++) ...[
                        _buyerRow(theme, items[i]),
                        if (i < items.length - 1)
                          Divider(height: 1, color: msBorderColor(theme)),
                      ],
                    ],
                  ),
                ),
              );
            }),
          if (_page != null && !_loading && _error == null) ...[
            Divider(height: 1, color: msBorderColor(theme)),
            MsPaginationBar(
              page: _page!.page,
              totalPages: _page!.effectiveTotalPages,
              totalElements: _page!.effectiveTotalElements,
              canNext: _page!.canGoNext,
              onPageChanged: _load,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buyerRow(ThemeData theme, MiniSeriesBuyerSummary b) {
    final epNums = b.purchasedEpisodeNumbers.isEmpty
        ? '—'
        : b.purchasedEpisodeNumbers.map((n) => 'EP$n').join(', ');
    final countText = b.purchasedEpisodeCount == null
        ? '—'
        : '${formatMiniSeriesInt(b.purchasedEpisodeCount)} ep${b.purchasedEpisodeCount == 1 ? '' : 's'}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.effectiveName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: msTextPrimary(theme),
                  ),
                ),
                if (b.buyerRef != null && b.buyerRef != b.effectiveName)
                  Text(
                    b.buyerRef!,
                    style:
                        TextStyle(fontSize: 11.5, color: msTextSecondary(theme)),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: MsStatusBadge(
                label: b.effectivePurchaseTypeLabel,
                color: b.isFullSeries
                    ? kMiniSeriesPrimaryRed
                    : (msIsDark(theme)
                        ? const Color(0xFF93C5FD)
                        : kMiniSeriesDarkNavy),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(countText,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: msTextPrimary(theme))),
                if (epNums != '—')
                  Text(
                    epNums,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.5, color: msTextSecondary(theme)),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInr(b.totalAmountPaid),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: msTextPrimary(theme),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesDateTime(b.latestPurchaseAt),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, color: msTextSecondary(theme)),
            ),
          ),
          SizedBox(
            width: 110,
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed:
                    b.customerId == null ? null : () => _openBuyerHistory(b),
                style: TextButton.styleFrom(
                  foregroundColor: msAccentText(theme),
                ),
                child: const Text('View Details'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dropdownBox(ThemeData theme, Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: msCardBg(theme),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: msBorderColor(theme)),
        ),
        child: DropdownButtonHideUnderline(child: child),
      );

  TextStyle _th(ThemeData theme) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: msTextSecondary(theme),
      );
}

class _BuyerHistoryDialog extends StatefulWidget {
  const _BuyerHistoryDialog({
    required this.miniSeriesId,
    required this.buyer,
    required this.service,
    required this.dateFilter,
  });

  final int miniSeriesId;
  final MiniSeriesBuyerSummary buyer;
  final MiniSeriesDetailAnalyticsService service;
  final MiniSeriesDateFilter dateFilter;

  @override
  State<_BuyerHistoryDialog> createState() => _BuyerHistoryDialogState();
}

class _BuyerHistoryDialogState extends State<_BuyerHistoryDialog> {
  AnalyticsPage<MiniSeriesPurchaseRecord>? _history;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int page) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.service.fetchBuyerPurchaseHistory(
        widget.miniSeriesId,
        widget.buyer.customerId!,
        filter: widget.dateFilter,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _history = res;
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
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: msCardBg(theme),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.buyer.effectiveName,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: msTextPrimary(theme),
                          ),
                        ),
                        Text(
                          'Customer Purchase History • ${widget.buyer.effectivePurchaseTypeLabel}',
                          style: TextStyle(
                              fontSize: 12.5, color: msTextSecondary(theme)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded,
                        color: msTextSecondary(theme)),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: msBorderColor(theme)),
            Expanded(
              child: _loading
                  ? const MsTableSkeleton(rows: 4)
                  : _error != null
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: MsErrorBanner(
                              message: _error!, onRetry: () => _load(0)),
                        )
                      : (_history?.items ?? const []).isEmpty
                          ? const MsEmptyState(
                              icon: Icons.receipt_long_outlined,
                              title: 'No purchase history found',
                            )
                          : ListView.separated(
                              itemCount: _history!.items.length,
                              separatorBuilder: (_, __) =>
                                  Divider(height: 1, color: msBorderColor(theme)),
                              itemBuilder: (_, i) {
                                final r = _history!.items[i];
                                final typeLabel = r.purchaseType == null
                                    ? 'Transaction'
                                    : formatPurchaseType(r.purchaseType!);
                                return ListTile(
                                  title: Wrap(
                                    spacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        r.transactionId ?? '—',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: msTextPrimary(theme),
                                        ),
                                      ),
                                      MsStatusBadge(
                                        label: typeLabel,
                                        color: r.isRedemption
                                            ? const Color(0xFF6B7280)
                                            : kMiniSeriesPrimaryRed,
                                      ),
                                      if (r.isRedemption)
                                        const MsStatusBadge(
                                          label: 'Non-paid grant',
                                          color: Color(0xFF6B7280),
                                        ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    [
                                      if (r.episodeNumber != null)
                                        'Episode ${r.episodeNumber}',
                                      formatMiniSeriesDateTime(r.purchasedAt),
                                    ].join(' • '),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: msTextSecondary(theme)),
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        r.isRedemption
                                            ? '₹0.0000'
                                            : formatMiniSeriesInr(
                                                r.finalAmount ??
                                                    r.purchaseAmount),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: msTextPrimary(theme),
                                        ),
                                      ),
                                      if (r.paymentStatus != null)
                                        Text(
                                          r.paymentStatus!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: msTextSecondary(theme),
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
            ),
            if (_history != null && !_loading && _error == null) ...[
              Divider(height: 1, color: msBorderColor(theme)),
              MsPaginationBar(
                page: _history!.page,
                totalPages: _history!.effectiveTotalPages,
                totalElements: _history!.effectiveTotalElements,
                canNext: _history!.canGoNext,
                onPageChanged: _load,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

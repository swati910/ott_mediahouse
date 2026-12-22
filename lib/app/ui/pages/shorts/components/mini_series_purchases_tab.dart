import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../data/models/response/mini_series_analytics_models.dart';
import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../core/analytics/mini_series_detail_analytics_service.dart';
import 'mini_series_analytics_widgets.dart';

/// Purchases tab: displays paid transaction history from
/// `GET .../episodes/{episodeId}/purchases` and clearly explains that
/// Swagger `mini-series-media-house-analytics-controller` currently exposes
/// full-series/gift orders per buyer (`Buyers -> View Details`) and in `Gifts`.
class MiniSeriesPurchasesTab extends StatefulWidget {
  const MiniSeriesPurchasesTab({
    super.key,
    required this.miniSeriesId,
    required this.service,
    required this.parts,
  });

  final int miniSeriesId;
  final MiniSeriesDetailAnalyticsService service;
  final List<ShortPartModel> parts;

  @override
  State<MiniSeriesPurchasesTab> createState() => _MiniSeriesPurchasesTabState();
}

class _MiniSeriesPurchasesTabState extends State<MiniSeriesPurchasesTab>
    with AutomaticKeepAliveClientMixin {
  final _searchCtrl = TextEditingController();
  MiniSeriesDateFilter _dateFilter = const MiniSeriesDateFilter();
  int? _selectedEpisodeId;
  String _statusFilter = 'ALL';

  AnalyticsPage<MiniSeriesPurchaseRecord>? _page;
  bool _loading = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final firstId = _firstValidEpisodeId(widget.parts);
    _selectedEpisodeId = firstId;
    if (firstId != null) _load(0);
  }

  @override
  void didUpdateWidget(covariant MiniSeriesPurchasesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedEpisodeId == null) {
      final firstId = _firstValidEpisodeId(widget.parts);
      if (firstId != null) {
        _selectedEpisodeId = firstId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _load(0);
        });
      }
    }
  }

  int? _firstValidEpisodeId(List<ShortPartModel> parts) {
    for (final p in parts) {
      final id = _episodeIdOf(p);
      if (id != null) return id;
    }
    return null;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  int? _episodeIdOf(ShortPartModel? part) => int.tryParse(part?.partId ?? '');

  Future<void> _load(int page) async {
    final epId = _selectedEpisodeId;
    if (epId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.service.fetchEpisodePurchases(
        widget.miniSeriesId,
        epId,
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

  List<MiniSeriesPurchaseRecord> _filtered() {
    final q = _searchCtrl.text.trim().toLowerCase();
    return (_page?.items ?? const []).where((r) {
      if (_statusFilter != 'ALL' &&
          !(r.paymentStatus ?? '').toUpperCase().contains(_statusFilter)) {
        return false;
      }
      if (q.isEmpty) return true;
      return (r.transactionId ?? '').toLowerCase().contains(q) ||
          (r.buyerName ?? '').toLowerCase().contains(q);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final validParts = [
      for (final p in widget.parts)
        if (_episodeIdOf(p) != null) p,
    ];
    final items = _filtered();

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
                  'Purchases',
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
                    if (validParts.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: msCardBg(theme),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: msBorderColor(theme)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: _selectedEpisodeId,
                            isDense: true,
                            dropdownColor: msCardBg(theme),
                            items: [
                              for (final p in validParts)
                                DropdownMenuItem<int>(
                                  value: _episodeIdOf(p)!,
                                  child: Text(
                                    'Episode ${p.partNumber ?? _episodeIdOf(p)}',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: msTextPrimary(theme)),
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() => _selectedEpisodeId = v);
                              _load(0);
                            },
                          ),
                        ),
                      ),
                    SizedBox(
                      width: 220,
                      child: MsSearchField(
                        controller: _searchCtrl,
                        hint: 'Filter by txn ID or buyer',
                        onSubmitted: (_) => setState(() {}),
                        onClear: () => setState(() {}),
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
                        child: DropdownButton<String>(
                          value: _statusFilter,
                          isDense: true,
                          dropdownColor: msCardBg(theme),
                          items: const [
                            DropdownMenuItem(
                                value: 'ALL', child: Text('All Statuses')),
                            DropdownMenuItem(
                                value: 'SUCCESS', child: Text('Success')),
                            DropdownMenuItem(
                                value: 'PAID', child: Text('Paid')),
                            DropdownMenuItem(
                                value: 'PENDING', child: Text('Pending')),
                            DropdownMenuItem(
                                value: 'FAILED', child: Text('Failed')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _statusFilter = v);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (validParts.isEmpty)
            const MsEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No episodes available',
              subtitle: 'Add episodes to view episode purchase transactions.',
            )
          else if (_loading)
            const MsTableSkeleton(rows: 5)
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: MsErrorBanner(message: _error!, onRetry: () => _load(0)),
            )
          else if (items.isEmpty)
            const MsEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No transactions found',
              subtitle:
                  'Try selecting another episode or widening the date range.',
            )
          else
            LayoutBuilder(builder: (context, constraints) {
              final tableW = math.max(constraints.maxWidth, 1020.0);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: tableW,
                  child: Column(
                    children: [
                      Container(
                        color: msTableHeaderBg(theme),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 11),
                        child: Row(
                          children: [
                            Expanded(
                                flex: 2,
                                child: Text('Transaction ID', style: _th(theme))),
                            Expanded(
                                flex: 2,
                                child: Text('Buyer', style: _th(theme))),
                            Expanded(
                                flex: 2,
                                child: Text('Type / Ep', style: _th(theme))),
                            Expanded(
                                flex: 1,
                                child: Text('Amount',
                                    textAlign: TextAlign.right,
                                    style: _th(theme))),
                            Expanded(
                                flex: 1,
                                child: Text('Discount',
                                    textAlign: TextAlign.right,
                                    style: _th(theme))),
                            Expanded(
                                flex: 1,
                                child: Text('Final',
                                    textAlign: TextAlign.right,
                                    style: _th(theme))),
                            Expanded(
                                flex: 2,
                                child: Text('Your Earnings',
                                    textAlign: TextAlign.right,
                                    style: _th(theme))),
                            Expanded(
                                flex: 1,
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
                        _row(theme, items[i]),
                        if (i < items.length - 1)
                          Divider(height: 1, color: msBorderColor(theme)),
                      ],
                    ],
                  ),
                ),
              );
            }),
          if (_page != null && !_loading && _error == null && validParts.isNotEmpty) ...[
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

  Widget _row(ThemeData theme, MiniSeriesPurchaseRecord r) {
    final typeLabel = r.purchaseType == null
        ? 'Single Episode'
        : formatPurchaseType(r.purchaseType!);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              r.transactionId ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              r.buyerName ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              r.episodeNumber == null
                  ? typeLabel
                  : '$typeLabel • EP${r.episodeNumber}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: msTextSecondary(theme)),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              formatMiniSeriesInr(r.purchaseAmount),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              formatMiniSeriesInr(r.discountAmount),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, color: msTextSecondary(theme)),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              formatMiniSeriesInr(r.finalAmount),
              textAlign: TextAlign.right,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: msTextPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesInr(r.yourEarnings),
              textAlign: TextAlign.right,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: msAccentText(theme)),
            ),
          ),
          Expanded(
            flex: 1,
            child: Center(
              child: MsStatusBadge.fromStatus(r.paymentStatus, theme),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMiniSeriesDateTime(r.purchasedAt),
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

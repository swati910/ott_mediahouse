import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/analytics/movie_purchase_activity_service.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/sharepreferences.dart';
import '../../../../../data/models/response/movie_purchase_activity.dart';
import '../../../../../domain/entities/content.dart';

const _notAvailable = 'Not Available';
final _dateTime = DateFormat('dd MMM yyyy, hh:mm a');
final _apiDate = DateFormat('yyyy-MM-dd');
final _shortDate = DateFormat('dd MMM yyyy');

String _text(String? v) => (v == null || v.trim().isEmpty) ? _notAvailable : v;
String _dt(DateTime? v) => v == null ? _notAvailable : _dateTime.format(v);
String _money(num? v) =>
    v == null ? _notAvailable : CurrencyFormatter.format(v);
String _count(num? v) => v == null ? _notAvailable : '$v';

/// Gift statuses the backend returns. SHARED/EXPIRED are deliberately absent:
/// they cannot be reconstructed from legacy data.
const giftPurchaseStatuses = [
  'PURCHASED',
  'PARTIALLY_CLAIMED',
  'CLAIMED',
  'INACTIVE',
];

/// Movie Purchase & Gift Activity for one movie of the logged-in production
/// house: Direct Purchases, Gift Purchases and Gift Claims, kept strictly
/// separate (purchasers are never mixed with recipients).
class PurchaseGiftActivityTab extends StatefulWidget {
  const PurchaseGiftActivityTab({
    super.key,
    required this.movie,
    required this.theme,
    this.service,
    this.productionHouseIdLoader,
  });

  final Content movie;
  final ThemeData theme;
  final MoviePurchaseActivityService? service;
  final Future<int?> Function()? productionHouseIdLoader;

  @override
  State<PurchaseGiftActivityTab> createState() =>
      _PurchaseGiftActivityTabState();
}

class _PurchaseGiftActivityTabState extends State<PurchaseGiftActivityTab> {
  late final MoviePurchaseActivityService _service =
      widget.service ?? MoviePurchaseActivityService();

  int? _productionHouseId;
  String? _sessionError;
  int _selected = 0;

  /// Unfiltered backend totals for the summary cards, per report.
  final Map<PurchaseActivityReport, ActivityPage<dynamic>> _totals = {};

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  Future<void> _loadSession() async {
    final loader = widget.productionHouseIdLoader;
    final id = loader != null
        ? await loader()
        : (await LocalSharePreferences().getMediaHouse())?.id;
    if (!mounted) return;
    setState(() {
      if (id == null || id <= 0) {
        _sessionError = 'Production house not found. Please sign in again.';
      } else {
        _productionHouseId = id;
      }
    });
  }

  void _onTotals(PurchaseActivityReport report, ActivityPage<dynamic> page) {
    if (!mounted) return;
    setState(() => _totals[report] = page);
  }

  bool get _anyAvailable =>
      PurchaseActivityReport.values.any(_service.isAvailable);

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final movieId = widget.movie.id;
    if (_sessionError != null || movieId == null) {
      return _InfoPanel(
        theme: theme,
        icon: Icons.error_outline,
        message: _sessionError ?? 'This movie has no ID.',
      );
    }
    final productionHouseId = _productionHouseId;
    if (productionHouseId == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Movie Purchase & Gift Activity',
          style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: theme.primaryColor),
        ),
        const SizedBox(height: 4),
        Text(
          'Who bought this movie directly, who bought it as a gift, and who claimed those gifts.',
          style: TextStyle(color: theme.canvasColor.withValues(alpha: 0.7)),
        ),
        const SizedBox(height: 14),
        if (!_anyAvailable) ...[
          _InfoPanel(
            key: const Key('purchaseActivityPendingApi'),
            theme: theme,
            icon: Icons.lock_clock_outlined,
            message:
                'Purchase and gift records will appear here once the backend '
                'provides Production House access to these reports. They are '
                'currently available to administrators only, so no records are '
                'loaded.',
          ),
          const SizedBox(height: 14),
        ],
        _summaryCards(theme),
        const SizedBox(height: 16),
        _reportSelector(theme),
        const SizedBox(height: 12),
        IndexedStack(
          index: _selected,
          sizing: StackFit.loose,
          children: [
            _ReportView<DirectPurchaseRecord>(
              key: const Key('report:direct'),
              theme: theme,
              report: PurchaseActivityReport.directPurchases,
              service: _service,
              productionHouseId: productionHouseId,
              movieId: movieId,
              onTotals: _onTotals,
              fetch: _service.directPurchases,
              emptyMessage: 'No direct purchases for this movie yet.',
              searchHint: 'Search buyer name, email, mobile or transaction ID',
              columns: const [
                'User',
                'User ID',
                'Email',
                'Mobile',
                'Movie',
                'Purchase Date',
                'Purchase Amount',
                'Payment Method',
                'Transaction ID',
                'Status',
              ],
              toRows: (items, _) => [
                for (final r in items)
                  [
                    _cell(_text(r.buyer.name)),
                    _cell(_text(r.buyer.userId)),
                    _cell(_text(r.buyer.email)),
                    _cell(_text(r.buyer.mobile)),
                    _cell(_text(r.movieTitle ?? widget.movie.title)),
                    _cell(_dt(r.purchaseDate)),
                    _cell(_money(r.amount)),
                    _cell(_text(r.paymentMethod)),
                    _cell(_text(r.transactionId)),
                    _StatusChip(status: r.status),
                  ],
              ],
            ),
            _ReportView<GiftPurchaseBatch>(
              key: const Key('report:giftPurchases'),
              theme: theme,
              report: PurchaseActivityReport.giftPurchases,
              service: _service,
              productionHouseId: productionHouseId,
              movieId: movieId,
              onTotals: _onTotals,
              fetch: _service.giftPurchases,
              statusOptions: giftPurchaseStatuses,
              showPurchaserFilter: true,
              emptyMessage: 'No gift purchases for this movie yet.',
              searchHint: 'Search purchaser, gift code or gift transaction ID',
              columns: const [
                'Purchaser',
                'User ID',
                'Email',
                'Mobile',
                'Movie',
                'Gift Transaction ID',
                'Gift Code',
                'Purchase Date',
                'Gift Count',
                'Price Per Gift',
                'Total Paid',
                'Current Movie Price',
                'Claimed Gifts',
                'Remaining Gifts',
                'Gift Status',
                'Recipients',
              ],
              toRows: (items, ctx) => [
                // One row per purchase batch, never per recipient.
                for (final b in items)
                  [
                    _cell(_text(b.purchaser.name)),
                    _cell(_text(b.purchaser.userId)),
                    _cell(_text(b.purchaser.email)),
                    _cell(_text(b.purchaser.mobile)),
                    _cell(_text(b.movieTitle ?? widget.movie.title)),
                    _cell(_text(b.giftTransactionId)),
                    _cell(_text(b.giftCode)),
                    _cell(_dt(b.purchaseDate)),
                    _cell(_count(b.giftCount)),
                    _cell(_money(b.pricePerGift)),
                    _cell(_money(b.totalPaid)),
                    _cell(_money(b.currentMoviePrice)),
                    _cell(_count(b.claimedGifts)),
                    _cell(_count(b.remainingGifts)),
                    _StatusChip(
                        status: b.giftStatus, secondary: b.paymentStatus),
                    TextButton(
                      onPressed: () => _showRecipients(ctx, b),
                      child: const Text('View Details'),
                    ),
                  ],
              ],
            ),
            _ReportView<GiftPurchaseBatch>(
              key: const Key('report:giftClaims'),
              theme: theme,
              report: PurchaseActivityReport.giftClaims,
              service: _service,
              productionHouseId: productionHouseId,
              movieId: movieId,
              onTotals: _onTotals,
              fetch: _service.giftClaims,
              showPurchaserFilter: true,
              emptyMessage: 'No gifts of this movie have been claimed yet.',
              searchHint:
                  'Search purchaser, recipient, gift code or gift transaction ID',
              columns: const [
                'Recipient',
                'Recipient ID',
                'Email',
                'Mobile',
                'Movie',
                'Gift Purchaser',
                'Gift Transaction ID',
                'Gift Code',
                'Gift Purchase Date',
                'Claim Date',
                'Gift Purchase Price',
                'Current Movie Price',
                'Claim Status',
              ],
              toRows: (items, _) => [
                for (final row in GiftClaimRow.flatten(items))
                  [
                    _cell(_text(row.recipient.user.name)),
                    _cell(_text(row.recipient.user.userId)),
                    _cell(_text(row.recipient.user.email)),
                    _cell(_text(row.recipient.user.mobile)),
                    _cell(_text(row.batch.movieTitle ?? widget.movie.title)),
                    _cell(_text(row.batch.purchaser.name)),
                    _cell(_text(row.batch.giftTransactionId)),
                    _cell(_text(row.batch.giftCode)),
                    _cell(_dt(row.batch.purchaseDate)),
                    _cell(_dt(row.recipient.claimDate)),
                    _cell(_money(row.batch.pricePerGift)),
                    _cell(_money(row.batch.currentMoviePrice)),
                    _StatusChip(status: row.recipient.claimStatus),
                  ],
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _summaryCards(ThemeData theme) {
    // Totals come only from the backend: a report's totalItems, or a total
    // the backend sends in `summary`. Nothing is summed from loaded pages.
    String total(PurchaseActivityReport r) {
      if (!_service.isAvailable(r)) return '—';
      final page = _totals[r];
      return page == null ? '…' : '${page.totalItems}';
    }

    String fromSummary(String key) {
      for (final page in _totals.values) {
        final v = page.summary[key];
        if (v != null) return '$v';
      }
      return _anyAvailable && _totals.isNotEmpty ? _notAvailable : '—';
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _SummaryCard(
            theme,
            'Total Direct Purchases',
            total(PurchaseActivityReport.directPurchases),
            Icons.shopping_bag_outlined),
        _SummaryCard(theme, 'Total Gift Purchases',
            total(PurchaseActivityReport.giftPurchases), Icons.card_giftcard),
        _SummaryCard(theme, 'Total Gifts Claimed',
            fromSummary('totalGiftsClaimed'), Icons.redeem),
        _SummaryCard(theme, 'Remaining Unclaimed Gifts',
            fromSummary('totalRemainingGifts'), Icons.hourglass_empty),
      ],
    );
  }

  Widget _reportSelector(ThemeData theme) {
    const labels = ['Direct Purchases', 'Gift Purchases', 'Gift Claims'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < labels.length; i++)
          ChoiceChip(
            key: Key('purchaseActivityTab:${labels[i]}'),
            label: Text(labels[i]),
            selected: _selected == i,
            onSelected: (_) => setState(() => _selected = i),
            selectedColor: theme.primaryColor,
            labelStyle: TextStyle(
              color: _selected == i ? Colors.white : theme.canvasColor,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }

  void _showRecipients(BuildContext context, GiftPurchaseBatch batch) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Gift recipients – ${_text(batch.giftCode)}'),
        content: SizedBox(
          width: 640,
          child: batch.recipients.isEmpty
              ? const Text('No gifts have been claimed yet.')
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Recipient')),
                      DataColumn(label: Text('User ID')),
                      DataColumn(label: Text('Email')),
                      DataColumn(label: Text('Mobile')),
                      DataColumn(label: Text('Claim Date')),
                      DataColumn(label: Text('Claim Status')),
                      DataColumn(label: Text('Claim ID')),
                    ],
                    rows: [
                      for (final r in batch.recipients)
                        DataRow(cells: [
                          DataCell(Text(_text(r.user.name))),
                          DataCell(Text(_text(r.user.userId))),
                          DataCell(Text(_text(r.user.email))),
                          DataCell(Text(_text(r.user.mobile))),
                          DataCell(Text(_dt(r.claimDate))),
                          DataCell(_StatusChip(status: r.claimStatus)),
                          DataCell(Text(_text(r.claimId))),
                        ]),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

Widget _cell(String text) => Text(text);

typedef _Fetch<T> = Future<ActivityResult<T>> Function(
    int productionHouseId, int movieId, ActivityQuery query);

/// One report: filters, table and server-side pagination.
class _ReportView<T> extends StatefulWidget {
  const _ReportView({
    super.key,
    required this.theme,
    required this.report,
    required this.service,
    required this.productionHouseId,
    required this.movieId,
    required this.onTotals,
    required this.fetch,
    required this.columns,
    required this.toRows,
    required this.emptyMessage,
    required this.searchHint,
    this.statusOptions,
    this.showPurchaserFilter = false,
  });

  final ThemeData theme;
  final PurchaseActivityReport report;
  final MoviePurchaseActivityService service;
  final int productionHouseId;
  final int movieId;
  final void Function(PurchaseActivityReport, ActivityPage<dynamic>) onTotals;
  final _Fetch<T> fetch;
  final List<String> columns;
  final List<List<Widget>> Function(List<T> items, BuildContext context) toRows;
  final String emptyMessage;
  final String searchHint;

  /// Known status values (dropdown); null = free-text status filter.
  final List<String>? statusOptions;
  final bool showPurchaserFilter;

  @override
  State<_ReportView<T>> createState() => _ReportViewState<T>();
}

class _ReportViewState<T> extends State<_ReportView<T>> {
  final _search = TextEditingController();
  final _statusText = TextEditingController();
  final _purchaserId = TextEditingController();
  String? _statusChoice;
  DateTime? _from;
  DateTime? _to;

  ActivityQuery _query = const ActivityQuery();
  ActivityResult<T>? _result;
  bool _loading = false;
  int _request = 0;
  String? _inFlightKey;

  bool get _available => widget.service.isAvailable(widget.report);

  @override
  void initState() {
    super.initState();
    if (_available) _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _statusText.dispose();
    _purchaserId.dispose();
    super.dispose();
  }

  bool get _isUnfiltered =>
      _query.search == null &&
      _query.status == null &&
      _query.purchaserId == null &&
      _query.fromDate == null &&
      _query.toDate == null;

  Future<void> _load() async {
    final key = _query.toParams(widget.report).toString();
    if (_loading && key == _inFlightKey) return; // same request running
    final request = ++_request;
    _inFlightKey = key;
    setState(() => _loading = true);
    final result =
        await widget.fetch(widget.productionHouseId, widget.movieId, _query);
    if (!mounted || request != _request) return;
    setState(() {
      _loading = false;
      _result = result;
    });
    final page = result.page;
    if (page != null && _isUnfiltered && _query.page == 0) {
      widget.onTotals(widget.report, page);
    }
  }

  void _applyFilters() {
    if (_from != null && _to != null && _from!.isAfter(_to!)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('"From" date must be on or before the "To" date.')));
      return;
    }
    String? v(String s) => s.trim().isEmpty ? null : s.trim();
    _query = ActivityQuery(
      page: 0, // filters always restart from the first page
      size: _query.size,
      search: v(_search.text),
      status:
          widget.statusOptions != null ? _statusChoice : v(_statusText.text),
      purchaserId: widget.showPurchaserFilter ? v(_purchaserId.text) : null,
      fromDate: _from == null ? null : _apiDate.format(_from!),
      toDate: _to == null ? null : _apiDate.format(_to!),
    );
    _load();
  }

  void _resetFilters() {
    _search.clear();
    _statusText.clear();
    _purchaserId.clear();
    setState(() {
      _statusChoice = null;
      _from = null;
      _to = null;
    });
    _query = ActivityQuery(size: _query.size);
    _load();
  }

  void _goToPage(int page) {
    _query = _query.copyWith(page: page);
    _load();
  }

  Future<void> _pickDate(bool isFrom) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _from : _to) ?? now,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() => isFrom ? _from = picked : _to = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    if (!_available) {
      return _InfoPanel(
        theme: theme,
        icon: Icons.lock_outline,
        message: 'This report needs a Production House-authorized API from the '
            'backend. No records are loaded until it is available.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _filters(theme),
        const SizedBox(height: 12),
        _body(theme),
      ],
    );
  }

  Widget _filters(ThemeData theme) {
    InputDecoration deco(String label) => InputDecoration(
        labelText: label, isDense: true, border: const OutlineInputBorder());
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 300,
          child: TextField(
            controller: _search,
            decoration: deco('Search').copyWith(hintText: widget.searchHint),
            onSubmitted: (_) => _applyFilters(),
          ),
        ),
        if (widget.statusOptions != null)
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<String?>(
              initialValue: _statusChoice,
              isExpanded: true,
              dropdownColor: theme.cardColor,
              decoration: deco('Status'),
              items: [
                const DropdownMenuItem<String?>(
                    value: null, child: Text('All')),
                for (final s in widget.statusOptions!)
                  DropdownMenuItem<String?>(
                      value: s, child: Text(_statusLabel(s))),
              ],
              onChanged: (v) => setState(() => _statusChoice = v),
            ),
          )
        else
          SizedBox(
            width: 160,
            child:
                TextField(controller: _statusText, decoration: deco('Status')),
          ),
        if (widget.showPurchaserFilter)
          SizedBox(
            width: 160,
            child: TextField(
                controller: _purchaserId, decoration: deco('Purchaser ID')),
          ),
        OutlinedButton.icon(
          onPressed: () => _pickDate(true),
          icon: const Icon(Icons.calendar_today_outlined, size: 16),
          label: Text(_from == null
              ? 'From date'
              : 'From: ${_shortDate.format(_from!)}'),
        ),
        OutlinedButton.icon(
          onPressed: () => _pickDate(false),
          icon: const Icon(Icons.calendar_today_outlined, size: 16),
          label:
              Text(_to == null ? 'To date' : 'To: ${_shortDate.format(_to!)}'),
        ),
        ElevatedButton(onPressed: _applyFilters, child: const Text('Apply')),
        TextButton(onPressed: _resetFilters, child: const Text('Reset')),
      ],
    );
  }

  Widget _body(ThemeData theme) {
    final result = _result;
    if (_loading || result == null) return _skeleton(theme);
    switch (result.kind) {
      case ActivityResultKind.unavailable:
        return _InfoPanel(
            theme: theme,
            icon: Icons.lock_outline,
            message: 'This report is not available yet.');
      case ActivityResultKind.failure:
        return _InfoPanel(
          theme: theme,
          icon: Icons.error_outline,
          message: result.error ?? 'Unable to load this report.',
          action: TextButton(onPressed: _load, child: const Text('Retry')),
        );
      case ActivityResultKind.success:
        break;
    }
    final page = result.page!;
    final rows = widget.toRows(page.items, context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rows.isEmpty)
          _InfoPanel(
              theme: theme,
              icon: Icons.inbox_outlined,
              message: _isUnfiltered
                  ? widget.emptyMessage
                  : 'No records match these filters.')
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingTextStyle: TextStyle(
                  fontWeight: FontWeight.w700, color: theme.primaryColor),
              columns: [
                for (final c in widget.columns) DataColumn(label: Text(c)),
              ],
              rows: [
                for (final cells in rows)
                  DataRow(cells: [for (final c in cells) DataCell(c)]),
              ],
            ),
          ),
        const SizedBox(height: 8),
        _pagination(theme, page),
      ],
    );
  }

  Widget _pagination(ThemeData theme, ActivityPage<T> page) {
    final totalPages = page.totalPages;
    final current = _query.page;
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('${page.totalItems} records'),
        IconButton(
          tooltip: 'Previous page',
          color: theme.canvasColor,
          onPressed: current > 0 ? () => _goToPage(current - 1) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Text('Page ${totalPages == 0 ? 0 : current + 1} of $totalPages'),
        IconButton(
          tooltip: 'Next page',
          color: theme.canvasColor,
          onPressed:
              current + 1 < totalPages ? () => _goToPage(current + 1) : null,
          icon: const Icon(Icons.chevron_right),
        ),
        DropdownButton<int>(
          value: _query.size,
          dropdownColor: theme.cardColor,
          items: const [20, 50, 100, 200]
              .map((s) => DropdownMenuItem(value: s, child: Text('$s / page')))
              .toList(),
          onChanged: (s) {
            if (s == null || s == _query.size) return;
            _query = _query.copyWith(size: s, page: 0);
            _load();
          },
        ),
      ],
    );
  }

  Widget _skeleton(ThemeData theme) {
    final color = theme.canvasColor.withValues(alpha: 0.08);
    return Column(
      key: const Key('purchaseActivitySkeleton'),
      children: [
        for (var i = 0; i < 5; i++)
          Container(
            height: 36,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(6)),
          ),
      ],
    );
  }
}

String _statusLabel(String s) => s
    .split('_')
    .map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase())
    .join(' ');

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, this.secondary});
  final String? status;

  /// e.g. the gift payment status (LEGACY_UNVERIFIED), shown as returned.
  final String? secondary;

  @override
  Widget build(BuildContext context) {
    final s = status;
    if (s == null || s.trim().isEmpty) return const Text(_notAvailable);
    final upper = s.toUpperCase();
    final color = switch (upper) {
      'CLAIMED' || 'SUCCESS' || 'COMPLETED' || 'PAID' => Colors.green,
      'PARTIALLY_CLAIMED' || 'PENDING' => Colors.orange,
      'INACTIVE' || 'FAILED' || 'REFUNDED' || 'CANCELLED' => Colors.red,
      _ => Colors.blueGrey,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(_statusLabel(upper),
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w600, fontSize: 12)),
        ),
        if (secondary != null && secondary!.trim().isNotEmpty)
          Text('Payment: $secondary',
              style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard(this.theme, this.label, this.value, this.icon);
  final ThemeData theme;
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('purchaseActivityCard:$label'),
      width: 210,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.primaryColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.primaryColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 18, color: theme.primaryColor),
            const SizedBox(width: 6),
            Flexible(
                child: Text(label,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: theme.primaryColor))),
          ]),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryColor)),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    super.key,
    required this.theme,
    required this.icon,
    required this.message,
    this.action,
  });
  final ThemeData theme;
  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.primaryColor.withValues(alpha: 0.15)),
      ),
      child: Row(children: [
        Icon(icon, color: theme.primaryColor.withValues(alpha: 0.7)),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
        if (action != null) action!,
      ]),
    );
  }
}

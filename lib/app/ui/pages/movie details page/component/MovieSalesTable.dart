import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/content/content_transactions_service.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/sharepreferences.dart';
import '../../../../../data/models/response/content_transaction.dart';
import '../../../widget/content_details_kit.dart';

const _dash = '—';
final _dateTime = DateFormat('dd MMM yyyy, hh:mm a');
final _shortDate = DateFormat('dd MMM yyyy');
final _apiDate = DateFormat('yyyy-MM-dd');

String _money(num? v) => v == null ? _dash : CurrencyFormatter.format(v);
String _dt(DateTime? v) => v == null ? _dash : _dateTime.format(v);
String _txt(String? v) => (v == null || v.trim().isEmpty) ? _dash : v.trim();

/// Real purchase transactions of one content (replaces the former static
/// sales table). Data: [ContentTransactionsService] → the Production House
/// endpoint `api/v2/user/movie-transactions-by-media-house/{id}`, filtered to
/// [contentId]. Pagination is client-side because the endpoint is not paged.
class MovieSalesTable extends StatefulWidget {
  const MovieSalesTable({
    super.key,
    required this.contentId,
    required this.theme,
    this.service,
    this.productionHouseIdLoader,
    this.pageSize = 10,
  });

  final int contentId;
  final ThemeData theme;
  final ContentTransactionsService? service;

  /// Defaults to the logged-in production house from local storage.
  final Future<int?> Function()? productionHouseIdLoader;
  final int pageSize;

  @override
  State<MovieSalesTable> createState() => _MovieSalesTableState();
}

class _MovieSalesTableState extends State<MovieSalesTable> {
  late final ContentTransactionsService _service =
      widget.service ?? ContentTransactionsService();
  final _search = TextEditingController();

  List<ContentTransaction> _items = const [];
  String? _error;
  bool _loading = true;
  int _page = 0;
  int _request = 0;
  DateTimeRange? _range;

  @override
  void initState() {
    super.initState();
    _load(initial: true);
  }

  @override
  void didUpdateWidget(covariant MovieSalesTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contentId != widget.contentId) {
      _search.clear();
      _range = null;
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _resetForLoad() {
    _loading = true;
    _error = null;
    _items = const [];
    _page = 0;
  }

  Future<void> _load({bool initial = false}) async {
    final request = ++_request;
    // setState is not allowed during initState; the first build follows.
    initial ? _resetForLoad() : setState(_resetForLoad);
    final loader = widget.productionHouseIdLoader;
    int? houseId;
    try {
      houseId = loader != null
          ? await loader()
          : (await LocalSharePreferences().getMediaHouse())?.id;
    } catch (_) {
      houseId = null;
    }
    if (!mounted || request != _request) return;
    if (houseId == null || houseId <= 0) {
      setState(() {
        _loading = false;
        _error = 'Production house not found. Please sign in again.';
      });
      return;
    }
    final result = await _service.fetchForContent(
      productionHouseId: houseId,
      contentId: widget.contentId,
      startDate: _range == null ? null : _apiDate.format(_range!.start),
      endDate: _range == null ? null : _apiDate.format(_range!.end),
    );
    if (!mounted || request != _request) return;
    setState(() {
      _loading = false;
      _error = result.error;
      _items = result.items;
    });
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    _range = picked;
    _load();
  }

  void _clearRange() {
    _range = null;
    _load();
  }

  List<ContentTransaction> get _filtered {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return _items.where((t) {
      return [
        t.transactionId,
        t.customerName,
        t.customerContact,
        t.status,
        t.customerId?.toString(),
      ].any((v) => (v ?? '').toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    return DetailsSection(
      theme: theme,
      title: 'Transactions',
      subtitle: 'Purchases of this title by customers',
      icon: Icons.receipt_long_outlined,
      trailing: IconButton(
        key: const Key('contentTransactionsRefresh'),
        tooltip: 'Refresh',
        color: theme.canvasColor,
        icon: const Icon(Icons.refresh),
        onPressed: _loading ? null : _load,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _filters(theme),
          const SizedBox(height: 14),
          _body(theme),
        ],
      ),
    );
  }

  Widget _filters(ThemeData theme) {
    final rangeLabel = _range == null
        ? 'All dates'
        : '${_shortDate.format(_range!.start)} – ${_shortDate.format(_range!.end)}';
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() => _page = 0),
            style: TextStyle(color: theme.canvasColor, fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search transaction ID, customer or status',
              hintStyle: TextStyle(
                  color: theme.canvasColor.withValues(alpha: 0.5),
                  fontSize: 12),
              prefixIcon: Icon(Icons.search,
                  size: 18, color: theme.canvasColor.withValues(alpha: 0.6)),
              filled: true,
              fillColor: theme.canvasColor.withValues(alpha: 0.04),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: _loading ? null : _pickRange,
          style: OutlinedButton.styleFrom(
            foregroundColor: theme.canvasColor,
            side: BorderSide(color: theme.canvasColor.withValues(alpha: 0.2)),
          ),
          icon: const Icon(Icons.date_range, size: 18),
          label: Text(rangeLabel, style: const TextStyle(fontSize: 12)),
        ),
        if (_range != null)
          TextButton(
            onPressed: _loading ? null : _clearRange,
            style: TextButton.styleFrom(foregroundColor: theme.primaryColor),
            child: const Text('Clear dates'),
          ),
      ],
    );
  }

  Widget _body(ThemeData theme) {
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: CircularProgressIndicator(color: theme.primaryColor),
        ),
      );
    }
    if (_error != null) {
      return _StatePanel(
        key: const Key('contentTransactionsError'),
        theme: theme,
        icon: Icons.error_outline,
        message: _error!,
        action: ElevatedButton.icon(
          onPressed: _load,
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.primaryColor,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Retry'),
        ),
      );
    }
    final list = _filtered;
    if (list.isEmpty) {
      return _StatePanel(
        key: const Key('contentTransactionsEmpty'),
        theme: theme,
        icon: Icons.receipt_outlined,
        message: _items.isEmpty
            ? (_range == null
                ? 'No transactions found for this title yet.'
                : 'No transactions for this title in the selected dates.')
            : 'No transactions match "${_search.text.trim()}".',
      );
    }

    final pageCount = (list.length / widget.pageSize).ceil();
    final page = _page.clamp(0, pageCount - 1);
    final start = page * widget.pageSize;
    final end = (start + widget.pageSize).clamp(0, list.length);
    final visible = list.sublist(start, end);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _summary(theme, list),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, constraints) {
          if (constraints.maxWidth >= 760) return _table(theme, visible);
          return Column(
            children: [
              for (final t in visible) ...[
                _card(theme, t),
                const SizedBox(height: 10),
              ],
            ],
          );
        }),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                'Showing ${start + 1}–$end of ${list.length}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.canvasColor.withValues(alpha: 0.65),
                ),
              ),
            ),
            IconButton(
              key: const Key('contentTransactionsPrev'),
              tooltip: 'Previous page',
              color: theme.canvasColor,
              disabledColor: theme.canvasColor.withValues(alpha: 0.25),
              icon: const Icon(Icons.chevron_left),
              onPressed:
                  page > 0 ? () => setState(() => _page = page - 1) : null,
            ),
            Text('${page + 1} / $pageCount',
                style: TextStyle(fontSize: 12, color: theme.canvasColor)),
            IconButton(
              key: const Key('contentTransactionsNext'),
              tooltip: 'Next page',
              color: theme.canvasColor,
              disabledColor: theme.canvasColor.withValues(alpha: 0.25),
              icon: const Icon(Icons.chevron_right),
              onPressed: page < pageCount - 1
                  ? () => setState(() => _page = page + 1)
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _summary(ThemeData theme, List<ContentTransaction> list) {
    double? sum(double? Function(ContentTransaction) pick) {
      final values = list.map(pick).whereType<double>();
      return values.isEmpty ? null : values.fold<double>(0, (a, b) => a + b);
    }

    return DetailsStatGrid(
      theme: theme,
      stats: [
        DetailsStat(Icons.receipt_long, 'Transactions', '${list.length}'),
        DetailsStat(Icons.payments_outlined, 'Customer Paid',
            _money(sum((t) => t.amount))),
        DetailsStat(Icons.account_balance_wallet_outlined, 'Your Share',
            _money(sum((t) => t.productionHouseShare))),
      ],
    );
  }

  Widget _table(ThemeData theme, List<ContentTransaction> rows) {
    final head = TextStyle(
        fontWeight: FontWeight.w700, color: theme.canvasColor, fontSize: 12);
    final cell = TextStyle(color: theme.canvasColor, fontSize: 12);
    DataColumn col(String l, {bool numeric = false}) =>
        DataColumn(label: Text(l, style: head), numeric: numeric);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor:
            WidgetStateProperty.all(theme.canvasColor.withValues(alpha: 0.05)),
        dataRowMinHeight: 44,
        dataRowMaxHeight: 60,
        columnSpacing: 22,
        columns: [
          col('Date'),
          col('Transaction ID'),
          col('Customer'),
          col('Amount Paid', numeric: true),
          col('Base (Excl. Tax)', numeric: true),
          col('GST', numeric: true),
          col('Gateway Fee', numeric: true),
          col('Your Share', numeric: true),
          col('Platform Share', numeric: true),
          col('Status'),
          col('Access Until'),
        ],
        rows: rows.map((t) {
          return DataRow(cells: [
            DataCell(Text(_dt(t.date), style: cell)),
            DataCell(SelectableText(_txt(t.transactionId),
                style: cell.copyWith(
                    fontFamily: 'monospace', fontWeight: FontWeight.w600))),
            DataCell(_customer(theme, t)),
            DataCell(Text(_money(t.amount),
                style: cell.copyWith(fontWeight: FontWeight.w700))),
            DataCell(Text(_money(t.baseAmount), style: cell)),
            DataCell(Text(_money(t.gstAmount), style: cell)),
            DataCell(Text(_money(t.gatewayFee), style: cell)),
            DataCell(Text(_money(t.productionHouseShare),
                style: cell.copyWith(fontWeight: FontWeight.w700))),
            DataCell(Text(_money(t.platformShare), style: cell)),
            DataCell(TransactionStatusChip(status: t.status)),
            DataCell(Text(
                t.accessUntil == null
                    ? _dash
                    : _shortDate.format(t.accessUntil!),
                style: cell)),
          ]);
        }).toList(),
      ),
    );
  }

  Widget _customer(ThemeData theme, ContentTransaction t) {
    final contact = t.customerContact;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_txt(t.customerLabel),
            style: TextStyle(
                color: theme.canvasColor,
                fontSize: 12,
                fontWeight: FontWeight.w600)),
        if (contact != null)
          Text(contact,
              style: TextStyle(
                  color: theme.canvasColor.withValues(alpha: 0.6),
                  fontSize: 11)),
      ],
    );
  }

  Widget _card(ThemeData theme, ContentTransaction t) {
    Widget line(String label, String value, {bool strong = false}) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: Text(label,
                    style: TextStyle(
                        fontSize: 12,
                        color: theme.canvasColor.withValues(alpha: 0.6))),
              ),
              Expanded(
                child: Text(value,
                    style: TextStyle(
                        fontSize: 12,
                        color: theme.canvasColor,
                        fontWeight:
                            strong ? FontWeight.w700 : FontWeight.w500)),
              ),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.canvasColor.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.canvasColor.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _money(t.amount),
                  style: TextStyle(
                      color: theme.canvasColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w800),
                ),
              ),
              TransactionStatusChip(status: t.status),
            ],
          ),
          line('Date', _dt(t.date)),
          line('Transaction ID', _txt(t.transactionId)),
          line('Customer', _txt(t.customerLabel)),
          if (t.customerContact != null) line('Contact', t.customerContact!),
          line('Your Share', _money(t.productionHouseShare), strong: true),
          line('Platform Share', _money(t.platformShare)),
          line(
              'Base / GST', '${_money(t.baseAmount)} / ${_money(t.gstAmount)}'),
          line('Gateway Fee', _money(t.gatewayFee)),
          if (t.accessUntil != null)
            line('Access Until', _shortDate.format(t.accessUntil!)),
        ],
      ),
    );
  }
}

/// Coloured status pill; unknown/missing statuses are shown neutrally.
class TransactionStatusChip extends StatelessWidget {
  const TransactionStatusChip({super.key, required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final s = (status ?? '').trim();
    final upper = s.toUpperCase();
    final Color color;
    if (const ['COMPLETED', 'SUCCESS', 'PAID', 'CAPTURED', 'SETTLED']
        .contains(upper)) {
      color = const Color(0xFF10B981);
    } else if (const ['FAILED', 'CANCELLED', 'REFUNDED', 'REJECTED']
        .contains(upper)) {
      color = const Color(0xFFE11D48);
    } else if (upper.isEmpty) {
      color = Colors.grey;
    } else {
      color = const Color(0xFFF59E0B);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        s.isEmpty ? _dash : upper,
        style:
            TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

class _StatePanel extends StatelessWidget {
  const _StatePanel({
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
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      decoration: BoxDecoration(
        color: theme.canvasColor.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon,
              size: 40, color: theme.canvasColor.withValues(alpha: 0.35)),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: theme.canvasColor.withValues(alpha: 0.7), fontSize: 13),
          ),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

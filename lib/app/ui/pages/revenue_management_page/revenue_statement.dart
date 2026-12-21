import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../data/models/response/production_house_revenue.dart';
import '../../../core/utils/currency_formatter.dart';
import '../analytics_page/analytics_colors.dart';

final _number =
    NumberFormat.decimalPatternDigits(locale: 'en_IN', decimalDigits: 4);
final _count = NumberFormat.decimalPattern('en_IN');

String _symbol(String? currency) {
  final c = currency?.trim().toUpperCase();
  if (c == null || c.isEmpty || c == 'INR') return '₹';
  return c;
}

/// Light/Dark-safe colours of the statement (same layout as the Admin
/// Portal's revenue statement).
class RevenueStatementColors {
  RevenueStatementColors(ThemeData theme) : dark = analyticsIsDark(theme) {
    text = theme.canvasColor;
    surface = theme.cardColor;
    border = theme.canvasColor.withValues(alpha: dark ? 0.18 : 0.14);
  }

  final bool dark;
  late final Color text;
  late final Color surface;
  late final Color border;

  Color get titleBar => const Color(0xFF0B1634);
  Color get header => dark ? const Color(0xFF2A3552) : const Color(0xFFB7C3DD);
  Color get section => dark ? const Color(0xFF1E2840) : const Color(0xFFD6DDEE);
  Color get band => dark ? const Color(0xFF1A2133) : const Color(0xFFE8ECF5);
  Color get stripe =>
      dark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF3F5FA);
  Color get revenue => dark
      ? const Color(0xFF4E7A3A).withValues(alpha: 0.45)
      : const Color(0xFFCFE0BE);
  Color get finalAmount => dark
      ? const Color(0xFF2E8B57).withValues(alpha: 0.45)
      : const Color(0xFFA9D8A3);
}

/// Revenue statement for one set of figures (a production house, a
/// content type or a single content). Every value and formula is shown
/// exactly as the server returned it; nothing is recalculated, and rows
/// the server did not return are left out. Platform / promoter figures are
/// never part of [PhRevenueFigures], so they cannot appear here.
class RevenueStatement extends StatelessWidget {
  const RevenueStatement({
    super.key,
    required this.theme,
    required this.title,
    required this.figures,
    this.currency,
    this.gstPercent,
    this.gatewayPercent,
    this.sharePercent,
    this.payoutPercent,
    this.tdsPercent,
  });

  final ThemeData theme;
  final String title;
  final PhRevenueFigures figures;
  final String? currency;

  /// Percentages for labels (fall back to the figures' own values).
  final double? gstPercent;
  final double? gatewayPercent;
  final double? sharePercent;
  final double? payoutPercent;
  final double? tdsPercent;

  static const double minWidth = 960;

  String _amount(double? v) => v == null ? '—' : _number.format(v);
  String _int(int? v) => v == null ? '—' : _count.format(v);
  String _pct(double? v) => v == null ? '' : formatPercentage(v);

  @override
  Widget build(BuildContext context) {
    final c = RevenueStatementColors(theme);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth < minWidth
          ? minWidth
          : constraints.maxWidth;
      final table = SizedBox(
        width: width,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titleBar(c),
              ..._salesBlock(c),
              Container(height: 28, color: c.surface),
              ..._step1(c),
              ..._step2(c),
            ],
          ),
        ),
      );
      if (width == constraints.maxWidth) return table;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: table,
      );
    });
  }

  // ------------------------------------------------------------- building

  Widget _titleBar(RevenueStatementColors c) => Container(
        key: const Key('revenueStatementTitle'),
        color: c.titleBar,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        alignment: Alignment.center,
        child: Text(
          title.toUpperCase(),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 15,
            letterSpacing: 0.2,
          ),
        ),
      );

  List<Widget> _salesBlock(RevenueStatementColors c) {
    final f = figures;
    final s = _symbol(currency);
    final gift = [
      if (f.giftedCountUnits != null) '${_int(f.giftedCountUnits)} units',
      if (f.giftOrdersCount != null) '(${_int(f.giftOrdersCount)} orders)',
    ].join(' ');

    final directBreakdown =
        f.directPurchasesCount != null && f.directPurchaseAmount != null
            ? 'Direct Breakdown: ${_int(f.directPurchasesCount)} direct '
                'purchases = $s${_amount(f.directPurchaseAmount)}'
            : '';
    final giftBreakdown = f.giftPurchaseAmount != null &&
            (f.giftedCountUnits != null || f.giftOrdersCount != null)
        ? 'Gift Breakdown: ${[
            if (f.giftedCountUnits != null)
              '${_int(f.giftedCountUnits)} gift units',
            if (f.giftOrdersCount != null) '(${_int(f.giftOrdersCount)} orders)',
          ].join(' ')} = $s${_amount(f.giftPurchaseAmount)}'
        : '';
    final totalText = f.totalCustomerRevenueFormula ??
        (f.totalCustomerRevenue != null &&
                f.directPurchaseAmount != null &&
                f.giftPurchaseAmount != null
            ? 'Total: $s${_amount(f.directPurchaseAmount)} (Direct) + '
                '$s${_amount(f.giftPurchaseAmount)} (Gift) = '
                '$s${_amount(f.totalCustomerRevenue)}'
            : '');

    return [
      _row(c, [
        _Cell('Direct Purchases Count', fill: c.header, bold: true, center: true),
        _Cell('Direct Purchase Amount ($s)',
            fill: c.header, bold: true, center: true),
        _Cell('Gift Count (Units & Orders)',
            fill: c.header, bold: true, center: true),
        _Cell('Gift Purchase Amount ($s)',
            fill: c.header, bold: true, center: true),
        _Cell('Total Customer Revenue ($s)',
            fill: c.header, bold: true, center: true),
      ]),
      _row(c, [
        _Cell(_int(f.directPurchasesCount),
            fill: c.stripe,
            bold: true,
            center: true,
            id: 'directPurchasesCount'),
        _Cell(_amount(f.directPurchaseAmount),
            fill: c.stripe, bold: true, right: true, id: 'directPurchaseAmount'),
        _Cell(gift.isEmpty ? '—' : gift,
            fill: c.stripe, bold: true, center: true, id: 'giftCount'),
        _Cell(_amount(f.giftPurchaseAmount),
            fill: c.stripe, bold: true, right: true, id: 'giftPurchaseAmount'),
        _Cell(_amount(f.totalCustomerRevenue),
            fill: c.revenue, bold: true, right: true, id: 'totalCustomerRevenue'),
      ]),
      _row(c, [
        _Cell(directBreakdown, fill: c.band, bold: true, flex: 2),
        _Cell(giftBreakdown, fill: c.band, bold: true, flex: 2),
        _Cell(totalText, fill: c.revenue, bold: true, right: true),
      ]),
    ];
  }

  List<Widget> _step1(RevenueStatementColors c) {
    final f = figures;
    final s = _symbol(currency);
    final gst = gstPercent ?? f.gstPercent;
    final gateway = gatewayPercent ?? f.gatewayFeePercent;
    final heading = f.totalCustomerRevenue != null && gst != null
        ? 'STEP 1: $s${_amount(f.totalCustomerRevenue)} PRICE INCLUDES '
            '${_pct(gst)} GST'
        : 'STEP 1: GST AND GATEWAY FEE';
    return _step(c, heading, [
      _Line('customerPayment', 'Customer Payment', f.totalCustomerRevenue, null, true),
      _Line('discountsCoupons', 'Discounts / Coupons', f.discountsCoupons),
      _Line('baseAmount', 'Base Amount', f.baseAmount, f.baseAmountFormula),
      _Line('includedGst18', 'Included GST', f.includedGst18,
          f.includedGst18Formula),
      _Line('gatewayFee2', 'Payment Gateway ${_pct(gateway)}'.trim(),
          f.gatewayFee2, f.gatewayFee2Formula),
      _Line('netRevenue', 'Net Revenue for Sharing', f.netRevenue,
          f.netRevenueFormula, true),
    ]);
  }

  List<Widget> _step2(RevenueStatementColors c) {
    final f = figures;
    final share = sharePercent ?? f.productionSharePercent;
    final payout = payoutPercent ?? f.productionPayoutPercent;
    final tds = tdsPercent ?? f.productionTdsPercent;
    final heading = [
      'STEP 2: PRODUCTION HOUSE',
      if (share != null) '(${_pct(share)})',
      if (tds != null) '+ ${_pct(tds)} TDS',
    ].join(' ');
    return _step(c, heading, [
      _Line('productionGross70', 'Production Gross', f.productionGross70,
          f.productionGross70Formula),
      _Line('productionPayout2', 'Payout Charge ${_pct(payout)}'.trim(),
          f.productionPayout2, f.productionPayout2Formula),
      _Line('productionAfterPayout', 'After Payout', f.productionAfterPayout,
          f.productionAfterPayoutFormula),
      _Line('productionTds10', 'TDS ${_pct(tds)}'.trim(), f.productionTds10,
          f.productionTds10Formula),
      _Line('productionHouseFinal', 'Production Final', f.productionHouseFinal,
          f.productionHouseFinalFormula, true, true),
    ]);
  }

  List<Widget> _step(RevenueStatementColors c, String heading, List<_Line> lines) {
    final shown = lines.where((l) => l.value != null).toList();
    if (shown.isEmpty) return const [];
    return [
      Container(
        color: c.section,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Text(
          heading,
          style: TextStyle(
            color: c.text,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      _row(c, [
        _Cell('Description', fill: c.header, bold: true, flex: 4),
        _Cell('Formula', fill: c.header, bold: true, flex: 4),
        _Cell('Amount (${_symbol(currency)})',
            fill: c.header, bold: true, flex: 3),
        _Cell('', fill: c.surface, flex: 5, borderless: true),
      ]),
      for (final l in shown)
        _row(c, [
          _Cell(l.label, bold: l.bold, flex: 4),
          _Cell(l.formula ?? '', flex: 4),
          _Cell(
            _amount(l.value),
            bold: l.bold,
            right: true,
            flex: 3,
            fill: l.isFinal ? c.finalAmount : null,
            id: 'line:${l.id}',
          ),
          _Cell('', fill: c.surface, flex: 5, borderless: true),
        ]),
    ];
  }

  Widget _row(RevenueStatementColors c, List<_Cell> cells) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final cell in cells)
              Expanded(
                flex: cell.flex,
                child: Container(
                  key: cell.id == null
                      ? null
                      : Key('revenueStatement:${cell.id}'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  alignment: cell.right
                      ? Alignment.centerRight
                      : cell.center
                          ? Alignment.center
                          : Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: cell.fill ?? c.surface,
                    border: cell.borderless
                        ? null
                        : Border(
                            right: BorderSide(color: c.border),
                            bottom: BorderSide(color: c.border),
                          ),
                  ),
                  child: Text(
                    cell.text,
                    textAlign: cell.right
                        ? TextAlign.right
                        : cell.center
                            ? TextAlign.center
                            : TextAlign.left,
                    style: TextStyle(
                      color: c.text,
                      fontSize: 14,
                      fontWeight: cell.bold ? FontWeight.w700 : FontWeight.w400,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

class _Cell {
  const _Cell(
    this.text, {
    this.fill,
    this.bold = false,
    this.center = false,
    this.right = false,
    this.flex = 1,
    this.id,
    this.borderless = false,
  });

  final String text;
  final Color? fill;
  final bool bold;
  final bool center;
  final bool right;
  final int flex;
  final String? id;
  final bool borderless;
}

class _Line {
  const _Line(this.id, this.label, this.value,
      [this.formula, this.bold = false, this.isFinal = false]);

  final String id;
  final String label;
  final double? value;
  final String? formula;
  final bool bold;
  final bool isFinal;
}

// ---------------------------------------------------------------------------
// Content-wise revenue table (same look as the statement)
// ---------------------------------------------------------------------------

class _ContentColumn {
  const _ContentColumn(this.label, this.width, this.value,
      {this.text = false, this.isFinal = false, this.money = true});

  final String label;
  final double width;
  final String Function(PhRevenueContentRow r) value;
  final bool text;
  final bool isFinal;

  /// Amount column: the header carries the currency symbol.
  final bool money;
}

String _amt(double? v) => v == null ? '—' : _number.format(v);
String _cnt(int? v) => v == null ? '—' : _count.format(v);

final List<_ContentColumn> _contentColumns = [
  _ContentColumn('Content Name', 220, (r) => r.displayTitle,
      text: true, money: false),
  _ContentColumn('Content Type', 120, (r) => r.contentTypeLabel,
      text: true, money: false),
  _ContentColumn(
      'Direct Purchases', 110, (r) => _cnt(r.figures.directPurchasesCount),
      money: false),
  _ContentColumn('Direct Amount', 130, (r) => _amt(r.figures.directPurchaseAmount)),
  _ContentColumn('Gift Count\n(Units & Orders)', 140, (r) {
    final f = r.figures;
    final parts = [
      if (f.giftedCountUnits != null) '${_cnt(f.giftedCountUnits)} units',
      if (f.giftOrdersCount != null) '(${_cnt(f.giftOrdersCount)} orders)',
    ];
    return parts.isEmpty ? '—' : parts.join(' ');
  }, money: false),
  _ContentColumn('Gift Amount', 120, (r) => _amt(r.figures.giftPurchaseAmount)),
  _ContentColumn(
      'Customer Revenue', 140, (r) => _amt(r.figures.totalCustomerRevenue)),
  _ContentColumn('Included GST', 120, (r) => _amt(r.figures.includedGst18)),
  _ContentColumn('Gateway Fee', 110, (r) => _amt(r.figures.gatewayFee2)),
  _ContentColumn('Net Revenue', 130, (r) => _amt(r.figures.netRevenue)),
  _ContentColumn(
      'Production Gross', 140, (r) => _amt(r.figures.productionGross70)),
  _ContentColumn('Payout Charge', 120, (r) => _amt(r.figures.productionPayout2)),
  _ContentColumn('TDS', 110, (r) => _amt(r.figures.productionTds10)),
  _ContentColumn(
      'Production Final', 140, (r) => _amt(r.figures.productionHouseFinal),
      isFinal: true),
];

const double _viewColumnWidth = 90;

/// One row per content title; tapping a row (or View) calls [onSelect].
class RevenueContentTable extends StatefulWidget {
  const RevenueContentTable({
    super.key,
    required this.theme,
    required this.rows,
    required this.title,
    this.currency,
    this.onSelect,
  });

  final ThemeData theme;
  final List<PhRevenueContentRow> rows;
  final String title;
  final String? currency;
  final ValueChanged<PhRevenueContentRow>? onSelect;

  @override
  State<RevenueContentTable> createState() => _RevenueContentTableState();
}

class _RevenueContentTableState extends State<RevenueContentTable> {
  final ScrollController _hScroll = ScrollController();

  @override
  void dispose() {
    _hScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = RevenueStatementColors(widget.theme);
    final s = _symbol(widget.currency);
    final natural =
        _contentColumns.fold<double>(0, (sum, col) => sum + col.width) +
            _viewColumnWidth;

    return LayoutBuilder(builder: (context, constraints) {
      final available = constraints.maxWidth;
      final scale = available > natural ? available / natural : 1.0;
      final width = natural * scale;

      Widget cell(String text, double w,
          {Color? fill,
          bool bold = false,
          bool right = false,
          bool center = false,
          Key? key,
          Widget? child}) {
        return Container(
          key: key,
          width: w * scale,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          alignment: right
              ? Alignment.centerRight
              : center
                  ? Alignment.center
                  : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: fill,
            border: Border(
              right: BorderSide(color: c.border),
              bottom: BorderSide(color: c.border),
            ),
          ),
          child: child ??
              Text(
                text,
                textAlign: right
                    ? TextAlign.right
                    : center
                        ? TextAlign.center
                        : TextAlign.left,
                style: TextStyle(
                  color: c.text,
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
        );
      }

      final header = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final col in _contentColumns)
              cell(
                col.money ? '${col.label} ($s)' : col.label,
                col.width,
                fill: c.header,
                bold: true,
                center: !col.text,
              ),
            cell('Action', _viewColumnWidth,
                fill: c.header, bold: true, center: true),
          ],
        ),
      );

      Widget row(PhRevenueContentRow r, int index) {
        final onSelect = widget.onSelect;
        final fill = index.isOdd ? c.stripe : c.surface;
        return Material(
          key: Key('revenueRow:${r.key}'),
          color: Colors.transparent,
          child: InkWell(
            onTap: onSelect == null ? null : () => onSelect(r),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final col in _contentColumns)
                    cell(
                      col.value(r),
                      col.width,
                      fill: col.isFinal ? c.finalAmount : fill,
                      bold: col.text || col.isFinal,
                      right: !col.text,
                    ),
                  cell(
                    '',
                    _viewColumnWidth,
                    fill: fill,
                    center: true,
                    child: Text(
                      'View',
                      key: Key('revenueView:${r.key}'),
                      style: TextStyle(
                        color: analyticsAccentText(widget.theme),
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.underline,
                        decorationColor: analyticsAccentText(widget.theme),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      final table = SizedBox(
        width: width,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const Key('revenueContentTableTitle'),
                color: c.titleBar,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                alignment: Alignment.center,
                child: Text(
                  widget.title.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              header,
              for (var i = 0; i < widget.rows.length; i++)
                row(widget.rows[i], i),
            ],
          ),
        ),
      );

      if (scale > 1.0) return table;
      return Scrollbar(
        controller: _hScroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _hScroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12),
          child: table,
        ),
      );
    });
  }
}

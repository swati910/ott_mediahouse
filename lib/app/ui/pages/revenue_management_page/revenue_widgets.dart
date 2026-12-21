import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../data/models/response/production_house_revenue.dart';
import '../../../core/utils/currency_formatter.dart';
import '../analytics_page/analytics_colors.dart';
import 'revenue_report_controller.dart';

// ---------------------------------------------------------------------------
// Formatting
// ---------------------------------------------------------------------------

final _amountFormat =
    NumberFormat.decimalPatternDigits(locale: 'en_IN', decimalDigits: 4);
final _countFormat = NumberFormat.decimalPattern('en_IN');
final revenueDisplayDate = DateFormat('dd MMM yyyy');

String _currencySymbol(String? currency) {
  final c = currency?.trim().toUpperCase();
  if (c == null || c.isEmpty || c == 'INR') return '₹';
  return '$c ';
}

/// Amount with 4 decimal places and en_IN grouping, e.g. `₹1,234.5678`.
/// The value itself is never recalculated; null shows as "—".
String formatRevenueAmount(double? value, {String? currency}) {
  if (value == null) return '—';
  final symbol = _currencySymbol(currency);
  final text = _amountFormat.format(value.abs());
  return value < 0 ? '-$symbol$text' : '$symbol$text';
}

/// Integer count with en_IN grouping; null shows as "—".
String formatRevenueCount(int? value) =>
    value == null ? '—' : _countFormat.format(value);

/// Percentage as returned (no forced rounding); null shows as "—".
String formatRevenuePercent(double? value) =>
    value == null ? '—' : formatPercentage(value);

/// "Label (18%)" when a percentage was returned, otherwise just "Label".
String labelWithPercent(String label, double? percent) =>
    percent == null ? label : '$label (${formatPercentage(percent)})';

/// The value shared by every row that carries it (null if rows disagree or
/// none carries it). Used only to label summary lines with the backend's
/// percentages when the summary itself omits them.
double? commonValue(Iterable<double?> values) {
  double? found;
  for (final v in values) {
    if (v == null) continue;
    if (found != null && found != v) return null;
    found = v;
  }
  return found;
}

// ---------------------------------------------------------------------------
// Financial breakdown lines
// ---------------------------------------------------------------------------

class RevenueLine {
  const RevenueLine({
    required this.id,
    required this.label,
    required this.value,
    this.formula,
    this.highlight = false,
  });

  final String id;
  final String label;
  final String value;
  final String? formula;
  final bool highlight;
}

class RevenueSection {
  const RevenueSection(this.title, this.lines);
  final String title;
  final List<RevenueLine> lines;
}

/// Percentages used for labels; each falls back to the value common to all
/// content rows when the figures themselves do not carry it.
class RevenuePercents {
  const RevenuePercents({
    this.gst,
    this.gateway,
    this.share,
    this.payout,
    this.tds,
  });

  final double? gst;
  final double? gateway;
  final double? share;
  final double? payout;
  final double? tds;

  factory RevenuePercents.of(
    PhRevenueFigures f, [
    List<PhRevenueContentRow> rows = const [],
  ]) {
    double? pick(double? own, double? Function(PhRevenueFigures) read) =>
        own ?? commonValue(rows.map((r) => read(r.figures)));
    return RevenuePercents(
      gst: pick(f.gstPercent, (x) => x.gstPercent),
      gateway: pick(f.gatewayFeePercent, (x) => x.gatewayFeePercent),
      share: pick(f.productionSharePercent, (x) => x.productionSharePercent),
      payout: pick(f.productionPayoutPercent, (x) => x.productionPayoutPercent),
      tds: pick(f.productionTdsPercent, (x) => x.productionTdsPercent),
    );
  }
}

/// Builds the Production House breakdown. Only fields present in the
/// response are included; values are shown exactly as returned.
List<RevenueSection> buildRevenueSections(
  PhRevenueFigures f, {
  String? currency,
  ({double value, bool fromRows})? discounts,
  RevenuePercents? percents,
}) {
  final pct = percents ?? RevenuePercents.of(f);
  String amount(double? v) => formatRevenueAmount(v, currency: currency);

  List<RevenueLine> lines(List<RevenueLine?> items) =>
      items.whereType<RevenueLine>().toList();
  RevenueLine? money(String id, String label, double? v, [String? formula]) =>
      v == null
          ? null
          : RevenueLine(
              id: id, label: label, value: amount(v), formula: formula);
  RevenueLine? count(String id, String label, int? v, [String? formula]) =>
      v == null
          ? null
          : RevenueLine(
              id: id,
              label: label,
              value: formatRevenueCount(v),
              formula: formula);
  RevenueLine? percent(String id, String label, double? v) => v == null
      ? null
      : RevenueLine(id: id, label: label, value: formatRevenuePercent(v));

  final discountValue = discounts?.value ?? f.discountsCoupons;
  final discountLabel = discounts?.fromRows == true
      ? 'Discounts / Coupons (sum of content rows)'
      : 'Discounts / Coupons';

  final sections = [
    RevenueSection(
        'Sales',
        lines([
          money('totalCustomerRevenue', 'Total Customer Revenue',
              f.totalCustomerRevenue, f.totalCustomerRevenueFormula),
          count('directPurchasesCount', 'Direct Purchase Count',
              f.directPurchasesCount),
          money('directPurchaseAmount', 'Direct Purchase Amount',
              f.directPurchaseAmount),
          count('giftOrdersCount', 'Gift Orders Count', f.giftOrdersCount),
          money('giftPurchaseAmount', 'Gift Purchase Amount',
              f.giftPurchaseAmount),
          count('giftsRedeemed', 'Gifts Redeemed', f.giftsRedeemed),
          count('totalPurchaseCountTxs', 'Total Purchase Transactions',
              f.totalPurchaseCountTxs, f.totalPurchaseCountTxsFormula),
          money('discountsCoupons', discountLabel, discountValue),
        ])),
    RevenueSection(
        'Taxes & Charges',
        lines([
          money('baseAmount', 'Base Amount', f.baseAmount, f.baseAmountFormula),
          money('includedGst18', labelWithPercent('Included GST', pct.gst),
              f.includedGst18, f.includedGst18Formula),
          money('gatewayFee2', labelWithPercent('Gateway Fee', pct.gateway),
              f.gatewayFee2, f.gatewayFee2Formula),
          money('netRevenue', 'Net Revenue', f.netRevenue, f.netRevenueFormula),
        ])),
    RevenueSection(
        'Production House Share',
        lines([
          percent('productionSharePercent', 'Production Share %',
              f.productionSharePercent),
          money(
              'productionGross70',
              labelWithPercent('Production Gross', pct.share),
              f.productionGross70,
              f.productionGross70Formula),
          percent('productionPayoutPercent', 'Production Payout %',
              f.productionPayoutPercent),
          money(
              'productionPayout2',
              labelWithPercent('Production Payout', pct.payout),
              f.productionPayout2,
              f.productionPayout2Formula),
          money('productionAfterPayout', 'Production After Payout',
              f.productionAfterPayout, f.productionAfterPayoutFormula),
          percent('productionTdsPercent', 'Production TDS %',
              f.productionTdsPercent),
          money('productionTds10', labelWithPercent('Production TDS', pct.tds),
              f.productionTds10, f.productionTds10Formula),
          if (f.productionHouseFinal != null)
            RevenueLine(
              id: 'productionHouseFinal',
              label: 'Production House Final Amount',
              value: amount(f.productionHouseFinal),
              formula: f.productionHouseFinalFormula,
              highlight: true,
            ),
        ])),
  ];
  return sections.where((s) => s.lines.isNotEmpty).toList();
}

// ---------------------------------------------------------------------------
// Widgets
// ---------------------------------------------------------------------------

/// Light/Dark-safe tint behind the highlighted final amount.
Color revenueHighlightFill(ThemeData theme) =>
    theme.primaryColor.withValues(alpha: analyticsIsDark(theme) ? 0.22 : 0.08);

class RevenueCard extends StatelessWidget {
  const RevenueCard({
    super.key,
    required this.theme,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final ThemeData theme;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.canvasColor.withValues(alpha: 0.08)),
      ),
      child: child,
    );
  }
}

String describeRange(RevenueFilterValues f) {
  final from =
      f.fromDate == null ? null : revenueDisplayDate.format(f.fromDate!);
  final to = f.toDate == null ? null : revenueDisplayDate.format(f.toDate!);
  final range = (from == null && to == null)
      ? 'All time'
      : '${from ?? 'Start'} – ${to ?? 'Today'}';
  final type = f.contentType == null
      ? 'All content types'
      : RevenueContentType.labelOf(f.contentType);
  final content = f.content;
  return content == null
      ? '$range · $type'
      : '$range · ${content.displayTitle} (${content.contentTypeLabel})';
}

InputDecoration revenueInputDecoration(ThemeData theme, String label) =>
    InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: analyticsSecondaryText(theme)),
      isDense: true,
      border: const OutlineInputBorder(),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: theme.canvasColor.withValues(alpha: 0.3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: analyticsAccentText(theme)),
      ),
    );

/// Loading / error / empty message block.
class RevenueMessage extends StatelessWidget {
  const RevenueMessage({
    super.key,
    required this.theme,
    required this.icon,
    required this.message,
    this.isError = false,
    this.onRetry,
  });

  final ThemeData theme;
  final IconData icon;
  final String message;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final color = isError
        ? analyticsDataColor(Colors.red, theme)
        : analyticsSecondaryText(theme);
    return RevenueCard(
      theme: theme,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      child: Column(
        children: [
          Icon(icon, size: 36, color: color),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: isError ? color : theme.canvasColor),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                  foregroundColor: analyticsAccentText(theme)),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }
}

class RevenueLoading extends StatelessWidget {
  const RevenueLoading({super.key, required this.theme});
  final ThemeData theme;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: CircularProgressIndicator(color: analyticsAccentText(theme)),
        ),
      );
}

/// Label / right-aligned value table for a set of [RevenueSection]s. The
/// highlighted line (Production House Final Amount) gets a tinted row.
class RevenueBreakdownTable extends StatelessWidget {
  const RevenueBreakdownTable({
    super.key,
    required this.theme,
    required this.sections,
    this.keyPrefix = 'revenueLine',
  });

  final ThemeData theme;
  final List<RevenueSection> sections;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final divider = theme.canvasColor.withValues(alpha: 0.08);
    final children = <Widget>[];
    for (final section in sections) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
        child: Text(
          section.title.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: analyticsAccentText(theme),
          ),
        ),
      ));
      for (final line in section.lines) {
        children.add(_row(line, divider));
      }
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  Widget _row(RevenueLine line, Color divider) {
    final highlight = line.highlight;
    final textColor =
        highlight ? analyticsAccentText(theme) : theme.canvasColor;
    final label = Row(
      children: [
        Flexible(
          child: Text(
            line.label,
            style: TextStyle(
              color: textColor,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
              fontSize: highlight ? 15 : 14,
            ),
          ),
        ),
        if (line.formula != null) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: line.formula!,
            child: Icon(Icons.info_outline,
                size: 15, color: analyticsSecondaryText(theme)),
          ),
        ],
      ],
    );
    return Container(
      key: Key('$keyPrefix:${line.id}'),
      decoration: BoxDecoration(
        color: highlight ? revenueHighlightFill(theme) : null,
        border: highlight
            ? Border.all(color: analyticsAccentText(theme), width: 1.2)
            : Border(bottom: BorderSide(color: divider)),
        borderRadius: highlight ? BorderRadius.circular(8) : null,
      ),
      margin: highlight ? const EdgeInsets.only(top: 6) : EdgeInsets.zero,
      padding:
          EdgeInsets.symmetric(horizontal: 12, vertical: highlight ? 14 : 10),
      child: Row(
        children: [
          Expanded(flex: 3, child: label),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              line.value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: textColor,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                fontSize: highlight ? 17 : 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small KPI tile (label + value).
class RevenueKpiTile extends StatelessWidget {
  const RevenueKpiTile({
    super.key,
    required this.theme,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final ThemeData theme;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final accent = analyticsAccentText(theme);
    return Container(
      width: 260,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: highlight ? revenueHighlightFill(theme) : theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight ? accent : theme.canvasColor.withValues(alpha: 0.08),
          width: highlight ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  color: highlight ? accent : analyticsSecondaryText(theme),
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: highlight ? accent : theme.canvasColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

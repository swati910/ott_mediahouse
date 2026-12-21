import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:intl/intl.dart';

import '../../../../data/models/response/production_house_revenue.dart';

const revenueExcelMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// One statement line of the export (same lines as the on-screen
/// statement). Values are written as numbers exactly as returned.
class _ExportLine {
  const _ExportLine(this.label, this.value, [this.formula]);
  final String label;
  final num? value;
  final String? formula;
}

List<_ExportLine> _summaryLines(PhRevenueFigures f) => [
      _ExportLine('Direct Purchases Count', f.directPurchasesCount),
      _ExportLine('Direct Purchase Amount', f.directPurchaseAmount),
      _ExportLine('Gift Units', f.giftedCountUnits),
      _ExportLine('Gift Orders', f.giftOrdersCount),
      _ExportLine('Gift Purchase Amount', f.giftPurchaseAmount),
      _ExportLine('Gifts Redeemed', f.giftsRedeemed),
      _ExportLine('Total Purchase Transactions', f.totalPurchaseCountTxs,
          f.totalPurchaseCountTxsFormula),
      _ExportLine('Total Customer Revenue', f.totalCustomerRevenue,
          f.totalCustomerRevenueFormula),
      _ExportLine('Discounts / Coupons', f.discountsCoupons),
      _ExportLine('GST %', f.gstPercent),
      _ExportLine('Base Amount', f.baseAmount, f.baseAmountFormula),
      _ExportLine('Included GST', f.includedGst18, f.includedGst18Formula),
      _ExportLine('Payment Gateway %', f.gatewayFeePercent),
      _ExportLine('Payment Gateway Fee', f.gatewayFee2, f.gatewayFee2Formula),
      _ExportLine(
          'Net Revenue for Sharing', f.netRevenue, f.netRevenueFormula),
      _ExportLine('Production Share %', f.productionSharePercent),
      _ExportLine('Production Gross', f.productionGross70,
          f.productionGross70Formula),
      _ExportLine('Payout Charge %', f.productionPayoutPercent),
      _ExportLine('Payout Charge', f.productionPayout2,
          f.productionPayout2Formula),
      _ExportLine('After Payout', f.productionAfterPayout,
          f.productionAfterPayoutFormula),
      _ExportLine('TDS %', f.productionTdsPercent),
      _ExportLine('TDS', f.productionTds10, f.productionTds10Formula),
      _ExportLine('Production Final', f.productionHouseFinal,
          f.productionHouseFinalFormula),
    ].where((l) => l.value != null).toList();

/// Columns of the Content-wise sheet.
final List<(String, num? Function(PhRevenueFigures))> _contentColumns = [
  ('Direct Purchases', (f) => f.directPurchasesCount),
  ('Direct Purchase Amount', (f) => f.directPurchaseAmount),
  ('Gift Units', (f) => f.giftedCountUnits),
  ('Gift Orders', (f) => f.giftOrdersCount),
  ('Gift Purchase Amount', (f) => f.giftPurchaseAmount),
  ('Total Purchase Txs', (f) => f.totalPurchaseCountTxs),
  ('Total Customer Revenue', (f) => f.totalCustomerRevenue),
  ('Discounts / Coupons', (f) => f.discountsCoupons),
  ('Base Amount', (f) => f.baseAmount),
  ('Included GST', (f) => f.includedGst18),
  ('Payment Gateway Fee', (f) => f.gatewayFee2),
  ('Net Revenue', (f) => f.netRevenue),
  ('Production Gross', (f) => f.productionGross70),
  ('Payout Charge', (f) => f.productionPayout2),
  ('After Payout', (f) => f.productionAfterPayout),
  ('TDS', (f) => f.productionTds10),
  ('Production Final', (f) => f.productionHouseFinal),
];

CellValue? _num(num? v) => v == null
    ? null
    : v is int
        ? IntCellValue(v)
        : DoubleCellValue(v.toDouble());

/// Builds the .xlsx with a "Revenue Summary" sheet (the statement lines)
/// and a "Content-wise Revenue" sheet (one row per content title).
Uint8List buildRevenueWorkbook({
  required String title,
  required String filters,
  required PhRevenueFigures summary,
  required List<PhRevenueContentRow> rows,
  String? currency,
}) {
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
  excel.rename(defaultSheet, 'Revenue Summary');
  final s = excel['Revenue Summary'];
  final bold = CellStyle(bold: true);
  final header = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.fromHexString('#B7C3DD'),
  );
  final cur = (currency == null || currency.isEmpty) ? 'INR' : currency;

  void styleRow(Sheet sheet, int row, int columns, CellStyle style) {
    for (var c = 0; c < columns; c++) {
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: row))
          .cellStyle = style;
    }
  }

  s.appendRow([TextCellValue(title.toUpperCase())]);
  styleRow(s, 0, 1, bold);
  s.appendRow([TextCellValue(filters)]);
  s.appendRow([TextCellValue('Currency: $cur')]);
  s.appendRow([]);
  s.appendRow([
    TextCellValue('Description'),
    TextCellValue('Formula'),
    TextCellValue('Amount / Value'),
  ]);
  styleRow(s, 4, 3, header);
  for (final l in _summaryLines(summary)) {
    s.appendRow([
      TextCellValue(l.label),
      l.formula == null ? null : TextCellValue(l.formula!),
      _num(l.value),
    ]);
  }
  s.setColumnWidth(0, 32);
  s.setColumnWidth(1, 40);
  s.setColumnWidth(2, 20);

  final c = excel['Content-wise Revenue'];
  final heads = [
    'Content ID',
    'Content Code',
    'Content Name',
    'Content Type',
    for (final col in _contentColumns) col.$1,
  ];
  c.appendRow([for (final h in heads) TextCellValue(h)]);
  styleRow(c, 0, heads.length, header);
  for (final r in rows) {
    c.appendRow([
      r.contentId == null ? null : IntCellValue(r.contentId!),
      r.contentCode == null ? null : TextCellValue(r.contentCode!),
      TextCellValue(r.displayTitle),
      TextCellValue(r.contentTypeLabel),
      for (final col in _contentColumns) _num(col.$2(r.figures)),
    ]);
  }
  c.setColumnWidth(2, 30);
  for (var i = 4; i < heads.length; i++) {
    c.setColumnWidth(i, 20);
  }

  excel.setDefaultSheet('Revenue Summary');
  final bytes = excel.encode();
  if (bytes == null) {
    throw StateError('Unable to create the Excel file.');
  }
  return Uint8List.fromList(bytes);
}

/// e.g. `revenue_short_film_2026-11-01_to_2026-11-27.xlsx`.
String revenueExcelFileName({
  required String scope,
  DateTime? from,
  DateTime? to,
}) {
  final d = DateFormat('yyyy-MM-dd');
  final slug = scope
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final range = from == null && to == null
      ? 'all_time'
      : '${from == null ? 'start' : d.format(from)}_to_'
          '${to == null ? 'today' : d.format(to)}';
  return 'revenue_${slug.isEmpty ? 'report' : slug}_$range.xlsx';
}

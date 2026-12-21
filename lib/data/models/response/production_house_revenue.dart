/// Production House-only models for the revenue report endpoints:
///   GET api/admin/revenue/by-production-house
///   GET api/admin/revenue/by-content/{contentId}
///
/// These models deliberately read ONLY the production house's own figures.
/// Platform share, platform final, promoter levels / commissions, stored
/// settlement figures and audit notes that the backend may also send are
/// never parsed, so they cannot be stored or displayed by this portal.
///
/// Every value is taken from the backend as-is. A field the response does not
/// carry stays `null` (the UI hides it) — nothing here recalculates money.
library;

double? _num(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.isFinite ? v.toDouble() : null;
  final parsed = double.tryParse(v.toString().trim().replaceAll(',', ''));
  return (parsed == null || !parsed.isFinite) ? null : parsed;
}

int? _int(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.isFinite ? v.toInt() : null;
  final s = v.toString().trim();
  return int.tryParse(s) ?? double.tryParse(s)?.toInt();
}

String? _str(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return (s.isEmpty || s.toLowerCase() == 'null') ? null : s;
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const <Map<String, dynamic>>[];

/// Backend content types accepted by the `contentType` query parameter.
class RevenueContentType {
  RevenueContentType._();

  static const values = [
    'MOVIE',
    'SHORT_FILM',
    'SERIES',
    'MINI_SERIES',
    'SHORTS',
  ];

  static const labels = {
    'MOVIE': 'Movie',
    'SHORT_FILM': 'Short Film',
    'SERIES': 'Series',
    'MINI_SERIES': 'Mini Series',
    'SHORTS': 'Shorts',
  };

  static String labelOf(String? type) =>
      type == null ? '—' : (labels[type] ?? type);

  /// Maps a row's display category (e.g. "Movie", "Short Film") to the API
  /// enum needed by the by-content endpoint. "Vertical Drama" is the
  /// backend workbook's name for SHORTS content.
  static String? fromCategory(String? category) {
    if (category == null) return null;
    final key =
        category.trim().toUpperCase().replaceAll(RegExp(r'[\s-]+'), '_');
    if (values.contains(key)) return key;
    const aliases = {
      'MINISERIES': 'MINI_SERIES',
      'SHORTFILM': 'SHORT_FILM',
      'SHORT': 'SHORTS',
      'VERTICAL_DRAMA': 'SHORTS',
    };
    return aliases[key];
  }
}

/// Production House figures shared by a group summary and a content row.
/// Group summaries usually carry only a subset, so everything is nullable.
class PhRevenueFigures {
  final String? currency;
  final int? directPurchasesCount;
  final double? directPurchaseAmount;
  final int? giftOrdersCount;
  final int? giftedCountUnits;
  final double? giftPurchaseAmount;
  final int? giftsRedeemed;
  final int? totalPurchaseCountTxs;
  final String? totalPurchaseCountTxsFormula;
  final double? totalCustomerRevenue;
  final String? totalCustomerRevenueFormula;
  final double? discountsCoupons;
  final double? gstPercent;
  final double? baseAmount;
  final String? baseAmountFormula;
  final double? includedGst18;
  final String? includedGst18Formula;
  final double? gatewayFeePercent;
  final double? gatewayFee2;
  final String? gatewayFee2Formula;
  final double? netRevenue;
  final String? netRevenueFormula;
  final double? productionSharePercent;
  final double? productionGross70;
  final String? productionGross70Formula;
  final double? productionPayoutPercent;
  final double? productionPayout2;
  final String? productionPayout2Formula;
  final double? productionAfterPayout;
  final String? productionAfterPayoutFormula;
  final double? productionTdsPercent;
  final double? productionTds10;
  final String? productionTds10Formula;
  final double? productionHouseFinal;
  final String? productionHouseFinalFormula;

  const PhRevenueFigures({
    this.currency,
    this.directPurchasesCount,
    this.directPurchaseAmount,
    this.giftOrdersCount,
    this.giftedCountUnits,
    this.giftPurchaseAmount,
    this.giftsRedeemed,
    this.totalPurchaseCountTxs,
    this.totalPurchaseCountTxsFormula,
    this.totalCustomerRevenue,
    this.totalCustomerRevenueFormula,
    this.discountsCoupons,
    this.gstPercent,
    this.baseAmount,
    this.baseAmountFormula,
    this.includedGst18,
    this.includedGst18Formula,
    this.gatewayFeePercent,
    this.gatewayFee2,
    this.gatewayFee2Formula,
    this.netRevenue,
    this.netRevenueFormula,
    this.productionSharePercent,
    this.productionGross70,
    this.productionGross70Formula,
    this.productionPayoutPercent,
    this.productionPayout2,
    this.productionPayout2Formula,
    this.productionAfterPayout,
    this.productionAfterPayoutFormula,
    this.productionTdsPercent,
    this.productionTds10,
    this.productionTds10Formula,
    this.productionHouseFinal,
    this.productionHouseFinalFormula,
  });

  /// Reads only the Production House keys listed above. Any platform /
  /// promoter keys in [j] are ignored on purpose.
  factory PhRevenueFigures.fromJson(Map<String, dynamic> j) => PhRevenueFigures(
        currency: _str(j['currency']),
        directPurchasesCount: _int(j['directPurchasesCount']),
        directPurchaseAmount: _num(j['directPurchaseAmount']),
        giftOrdersCount: _int(j['giftOrdersCount']),
        giftedCountUnits: _int(j['giftedCountUnits']),
        giftPurchaseAmount: _num(j['giftPurchaseAmount']),
        giftsRedeemed: _int(j['giftsRedeemed']),
        totalPurchaseCountTxs: _int(j['totalPurchaseCountTxs']),
        totalPurchaseCountTxsFormula: _str(j['totalPurchaseCountTxsFormula']),
        totalCustomerRevenue: _num(j['totalCustomerRevenue']),
        totalCustomerRevenueFormula: _str(j['totalCustomerRevenueFormula']),
        discountsCoupons: _num(j['discountsCoupons']),
        gstPercent: _num(j['gstPercent']),
        baseAmount: _num(j['baseAmount']),
        baseAmountFormula: _str(j['baseAmountFormula']),
        includedGst18: _num(j['includedGst18']),
        includedGst18Formula: _str(j['includedGst18Formula']),
        gatewayFeePercent: _num(j['gatewayFeePercent']),
        gatewayFee2: _num(j['gatewayFee2']),
        gatewayFee2Formula: _str(j['gatewayFee2Formula']),
        netRevenue: _num(j['netRevenue']),
        netRevenueFormula: _str(j['netRevenueFormula']),
        productionSharePercent: _num(j['productionSharePercent']),
        productionGross70: _num(j['productionGross70']),
        productionGross70Formula: _str(j['productionGross70Formula']),
        productionPayoutPercent: _num(j['productionPayoutPercent']),
        productionPayout2: _num(j['productionPayout2']),
        productionPayout2Formula: _str(j['productionPayout2Formula']),
        productionAfterPayout: _num(j['productionAfterPayout']),
        productionAfterPayoutFormula: _str(j['productionAfterPayoutFormula']),
        productionTdsPercent: _num(j['productionTdsPercent']),
        productionTds10: _num(j['productionTds10']),
        productionTds10Formula: _str(j['productionTds10Formula']),
        productionHouseFinal: _num(j['productionHouseFinal']),
        productionHouseFinalFormula: _str(j['productionHouseFinalFormula']),
      );

  /// True when at least one monetary or count value was returned.
  bool get hasAnyValue => [
        directPurchasesCount,
        directPurchaseAmount,
        giftOrdersCount,
        giftPurchaseAmount,
        giftsRedeemed,
        totalPurchaseCountTxs,
        totalCustomerRevenue,
        discountsCoupons,
        baseAmount,
        includedGst18,
        gatewayFee2,
        netRevenue,
        productionGross70,
        productionPayout2,
        productionAfterPayout,
        productionTds10,
        productionHouseFinal,
      ].any((v) => v != null);
}

/// One content row of this production house.
class PhRevenueContentRow {
  final PhRevenueFigures figures;
  final int? contentId;
  final String? contentCode;
  final String? contentTitle;
  final String? contentCategory;
  final int? productionHouseId;
  final String? productionHouse;
  final double? catalogPrice;

  /// Content type of the by-content-type group the row was listed under
  /// (the API enum, e.g. MINI_SERIES). Preferred over [contentCategory] for
  /// the by-content/{contentId}?contentType=… call.
  final String? groupContentType;

  const PhRevenueContentRow({
    required this.figures,
    this.contentId,
    this.contentCode,
    this.contentTitle,
    this.contentCategory,
    this.productionHouseId,
    this.productionHouse,
    this.catalogPrice,
    this.groupContentType,
  });

  PhRevenueContentRow withGroupContentType(String? type) => PhRevenueContentRow(
        figures: figures,
        contentId: contentId,
        contentCode: contentCode,
        contentTitle: contentTitle,
        contentCategory: contentCategory,
        productionHouseId: productionHouseId,
        productionHouse: productionHouse,
        catalogPrice: catalogPrice,
        groupContentType: type,
      );

  factory PhRevenueContentRow.fromJson(Map<String, dynamic> j) =>
      PhRevenueContentRow(
        figures: PhRevenueFigures.fromJson(j),
        contentId: _int(j['contentId']),
        contentCode: _str(j['contentCode']),
        contentTitle: _str(j['contentTitle']),
        contentCategory: _str(j['contentCategory']),
        productionHouseId: _int(j['productionHouseId']),
        productionHouse: _str(j['productionHouse']),
        catalogPrice: _num(j['catalogPrice']),
      );

  /// API enum for the by-content endpoint: the by-content-type group's type
  /// when known, else derived from the row category.
  String? get apiContentType =>
      RevenueContentType.fromCategory(groupContentType) ??
      RevenueContentType.fromCategory(contentCategory);

  String get contentTypeLabel {
    final type = apiContentType;
    if (type != null) return RevenueContentType.labelOf(type);
    return contentCategory ?? '—';
  }

  String get displayTitle =>
      contentTitle ?? contentCode ?? 'Content ${contentId ?? ''}'.trim();

  /// Stable identity: content IDs are unique only within a content type.
  String get key => '${apiContentType ?? contentCategory ?? '?'}|'
      '${contentId ?? contentCode ?? contentTitle ?? ''}';
}

/// One production house group of the by-production-house response.
class PhRevenueGroup {
  final int? productionHouseId;
  final String? productionHouse;
  final PhRevenueFigures summary;
  final List<PhRevenueContentRow> content;

  const PhRevenueGroup({
    this.productionHouseId,
    this.productionHouse,
    required this.summary,
    this.content = const [],
  });

  factory PhRevenueGroup.fromJson(Map<String, dynamic> j) => PhRevenueGroup(
        productionHouseId: _int(j['productionHouseId']),
        productionHouse: _str(j['productionHouse']),
        summary: PhRevenueFigures.fromJson(_map(j['summary'])),
        content: _maps(j['content']).map(PhRevenueContentRow.fromJson).toList(),
      );
}

/// Raw (unverified) by-production-house response. Use
/// [ProductionHouseRevenueReport] — produced by the service after the
/// ownership checks — for anything shown on screen.
class PhRevenueRawReport {
  final String? fromDate;
  final String? toDate;
  final String? currency;
  final List<PhRevenueGroup> groups;

  const PhRevenueRawReport({
    this.fromDate,
    this.toDate,
    this.currency,
    this.groups = const [],
  });

  factory PhRevenueRawReport.fromJson(Map<String, dynamic> raw) {
    final j = unwrapRevenuePayload(raw);
    return PhRevenueRawReport(
      fromDate: _str(j['fromDate']),
      toDate: _str(j['toDate']),
      currency: _str(j['currency']),
      groups:
          _maps(j['productionHouses']).map(PhRevenueGroup.fromJson).toList(),
    );
  }
}

/// One content-type group of the by-content-type response:
/// `{contentType, contentTypeFormula, summary, productionHouses[], content[]}`.
class PhRevenueTypeGroup {
  final String? contentType;
  final String? contentTypeFormula;
  final PhRevenueFigures summary;
  final List<PhRevenueGroup> productionHouses;

  /// Rows placed directly on the type group (accepted in case the backend
  /// omits the production-house level).
  final List<PhRevenueContentRow> content;

  const PhRevenueTypeGroup({
    this.contentType,
    this.contentTypeFormula,
    required this.summary,
    this.productionHouses = const [],
    this.content = const [],
  });

  factory PhRevenueTypeGroup.fromJson(Map<String, dynamic> j) =>
      PhRevenueTypeGroup(
        contentType: _str(j['contentType']),
        contentTypeFormula: _str(j['contentTypeFormula']),
        summary: PhRevenueFigures.fromJson(_map(j['summary'])),
        productionHouses:
            _maps(j['productionHouses']).map(PhRevenueGroup.fromJson).toList(),
        content: _maps(j['content']).map(PhRevenueContentRow.fromJson).toList(),
      );
}

/// Raw (unverified) by-content-type response `{fromDate, toDate, currency,
/// groups[]}`. Verified by the service before anything is shown.
class PhRevenueTypeRawReport {
  final String? fromDate;
  final String? toDate;
  final String? currency;
  final List<PhRevenueTypeGroup> groups;

  const PhRevenueTypeRawReport({
    this.fromDate,
    this.toDate,
    this.currency,
    this.groups = const [],
  });

  factory PhRevenueTypeRawReport.fromJson(Map<String, dynamic> raw) {
    final j = unwrapRevenuePayload(raw);
    return PhRevenueTypeRawReport(
      fromDate: _str(j['fromDate']),
      toDate: _str(j['toDate']),
      currency: _str(j['currency']),
      groups: _maps(j['groups']).map(PhRevenueTypeGroup.fromJson).toList(),
    );
  }
}

/// The logged-in production house's figures for one content type, as
/// returned by by-content-type.
class PhRevenueTypeSummary {
  final String contentType;
  final PhRevenueFigures figures;
  const PhRevenueTypeSummary({required this.contentType, required this.figures});
}

/// Which backend API produced a report.
enum RevenueReportSource { byProductionHouse, byContentType }

/// The logged-in production house's verified revenue report.
class ProductionHouseRevenueReport {
  final int productionHouseId;
  final String? productionHouseName;
  final String? fromDate;
  final String? toDate;
  final String? currency;
  final PhRevenueFigures summary;
  final List<PhRevenueContentRow> content;

  /// by-content-type only: this production house's figures per content type.
  final List<PhRevenueTypeSummary> typeSummaries;

  final RevenueReportSource source;

  const ProductionHouseRevenueReport({
    required this.productionHouseId,
    this.productionHouseName,
    this.fromDate,
    this.toDate,
    this.currency,
    required this.summary,
    this.content = const [],
    this.typeSummaries = const [],
    this.source = RevenueReportSource.byProductionHouse,
  });

  bool get isEmpty =>
      !summary.hasAnyValue &&
      content.isEmpty &&
      typeSummaries.every((t) => !t.figures.hasAnyValue);

  /// Summary discounts/coupons when the backend sends it, otherwise the sum
  /// of the content rows' values (null when no row carries the field).
  ({double value, bool fromRows})? get discountsCoupons {
    final own = summary.discountsCoupons;
    if (own != null) return (value: own, fromRows: false);
    final values = content
        .map((r) => r.figures.discountsCoupons)
        .whereType<double>()
        .toList();
    if (values.isEmpty) return null;
    return (value: values.fold<double>(0, (a, b) => a + b), fromRows: true);
  }
}

/// Some backends wrap payloads in `{ "data": ... }`; accept both.
Map<String, dynamic> unwrapRevenuePayload(Map<String, dynamic> body) {
  final data = body['data'];
  if (data is Map &&
      (data.containsKey('summary') ||
          data.containsKey('content') ||
          data.containsKey('productionHouses') ||
          data.containsKey('groups') ||
          data.containsKey('contentId'))) {
    return Map<String, dynamic>.from(data);
  }
  return body;
}

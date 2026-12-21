/// Revenue summary for one content item, from
/// `GET api/v1/analytics/production-house/{productionHouseId}/content-revenue`.
///
/// Values are shown exactly as the backend returns them; nothing is derived
/// or recalculated on the client. A value the response does not carry stays
/// null (shown as "not provided") instead of defaulting to 0.
///
/// PENDING BACKEND CONFIRMATION: the response field names below come from
/// the labels in the API improvement notes ("Customer Payment", "Gross
/// Revenue", "Net Revenue"). Confirm them against the backend contract and
/// change only [MovieRevenueSummaryKeys] if they differ.
class MovieRevenueSummaryKeys {
  static const customerPayment = 'customerPayment';
  static const grossRevenue = 'grossRevenue';
  static const netRevenue = 'netRevenue';
}

class MovieRevenueSummary {
  final int? contentId;
  final String? contentName;
  final num? customerPayment;
  final num? grossRevenue;
  final num? netRevenue;

  const MovieRevenueSummary({
    this.contentId,
    this.contentName,
    this.customerPayment,
    this.grossRevenue,
    this.netRevenue,
  });

  /// Parses the response body; the summary is read from `data` when the
  /// response is wrapped, otherwise from the body itself.
  factory MovieRevenueSummary.fromResponseBody(Map<String, dynamic> body) {
    final raw = body['data'];
    final data = raw is Map ? Map<String, dynamic>.from(raw) : body;
    return MovieRevenueSummary(
      contentId: _readNum(data['contentId'])?.toInt(),
      contentName: data['contentName']?.toString(),
      customerPayment: _readNum(data[MovieRevenueSummaryKeys.customerPayment]),
      grossRevenue: _readNum(data[MovieRevenueSummaryKeys.grossRevenue]),
      netRevenue: _readNum(data[MovieRevenueSummaryKeys.netRevenue]),
    );
  }

  bool get hasAnyValue =>
      customerPayment != null || grossRevenue != null || netRevenue != null;

  static num? _readNum(dynamic value) {
    if (value == null) return null;
    if (value is num) return value;
    return num.tryParse(value.toString().trim());
  }
}

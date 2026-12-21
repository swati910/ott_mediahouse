import 'movie_transaction.dart';

/// One purchase transaction of a single content, as shown on the Content
/// Detail page.
///
/// The financial fields come from the existing [MovieTransaction] model
/// (`GET api/v2/user/movie-transactions-by-media-house/{mediaHouseId}`).
/// That endpoint has no documented response DTO, so the content ID and the
/// customer fields are read tolerantly from several candidate keys; any key
/// that is absent simply leaves the value null (it is never invented).
class ContentTransaction {
  const ContentTransaction({
    required this.transaction,
    this.contentId,
    this.customerName,
    this.customerContact,
    this.customerId,
    this.date,
  });

  /// The underlying record parsed by the app's existing model.
  final MovieTransaction transaction;

  /// `movieId`, else `contentId` / `contentListId` / `contentListid`.
  final int? contentId;

  /// `userName` / `customerName` / `username` / `name` / `fullName`.
  final String? customerName;

  /// `email` / `emailId` / `mobileNumber` / `mobile` / `phone`.
  final String? customerContact;

  /// `userId` / `customerId`.
  final int? customerId;

  /// Purchase date: `dateFrom`, else `createdAt` / `transactionDate` /
  /// `purchaseDate` (epoch seconds, epoch milliseconds or ISO-8601).
  final DateTime? date;

  String? get transactionId => _blankToNull(transaction.transactionId);
  String? get title => _blankToNull(transaction.movieTitle);
  String? get status => _blankToNull(transaction.status);
  double? get amount => transaction.customerPayment;
  double? get baseAmount => transaction.baseAmount;
  double? get gstAmount => transaction.gstAmount;
  double? get gatewayFee => transaction.gatewayFee;
  double? get netRevenue => transaction.netRevenue;
  double? get productionHouseShare => transaction.mediaHouseRevenueShare;
  double? get platformShare => transaction.adminRevenueShare;
  DateTime? get accessUntil => transaction.toDateTime;

  /// Customer label: name, else `User #id`, else null.
  String? get customerLabel =>
      _blankToNull(customerName) ??
      (customerId == null ? null : 'User #$customerId');

  factory ContentTransaction.fromJson(Map<String, dynamic> json) {
    final base = MovieTransaction.fromJson(json);
    return ContentTransaction(
      transaction: base,
      contentId: base.movieId ??
          _int(json['contentId'] ??
              json['contentListId'] ??
              json['contentListid']),
      customerName: _firstString(json, const [
        'userName',
        'customerName',
        'username',
        'name',
        'fullName',
      ]),
      customerContact: _firstString(json, const [
        'email',
        'emailId',
        'mobileNumber',
        'mobile',
        'phone',
      ]),
      customerId: _int(json['userId'] ?? json['customerId']),
      date: base.fromDateTime ??
          parseFlexibleDate(json['createdAt'] ??
              json['transactionDate'] ??
              json['purchaseDate']),
    );
  }

  /// Extracts the transaction list from a response body. Accepts
  /// `{data: [...]}` (current shape, see [MovieTransactionResponse]) and the
  /// paged variants `{data: {content|transactions|items: [...]}}`.
  static List<ContentTransaction> listFromBody(dynamic body) {
    dynamic raw = body is Map ? body['data'] : body;
    if (raw is Map) {
      raw = raw['content'] ?? raw['transactions'] ?? raw['items'];
    }
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => ContentTransaction.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }
}

/// Parses epoch seconds, epoch milliseconds, numeric strings and ISO-8601
/// strings. Returns null for anything else.
DateTime? parseFlexibleDate(dynamic value) {
  if (value == null) return null;
  if (value is num || (value is String && int.tryParse(value.trim()) != null)) {
    final n =
        value is num ? value.toInt() : int.parse((value as String).trim());
    if (n <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(n > 9999999999 ? n : n * 1000);
  }
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text)?.toLocal();
}

String? _firstString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final v = _blankToNull(json[key]?.toString());
    if (v != null) return v;
  }
  return null;
}

String? _blankToNull(String? v) {
  if (v == null) return null;
  final t = v.trim();
  return (t.isEmpty || t.toLowerCase() == 'null') ? null : t;
}

int? _int(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

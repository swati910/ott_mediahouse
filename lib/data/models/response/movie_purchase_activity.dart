/// Models for the Movie Purchase & Gift Activity reports (direct buyers,
/// gift purchasers, gift claims) of one movie.
///
/// PENDING BACKEND CONTRACT: no Production House-authorized endpoint for
/// these reports exists yet, and the deployed API documentation does not
/// type their responses. The JSON keys read below follow the field names in
/// the 4 November 2026 API improvement notes and must be confirmed against
/// the real Production House responses; all key names live in this file.
///
/// Values are displayed exactly as returned (no recalculation, no derived
/// statuses). Missing values stay null and are shown as "Not Available".
library;

String? _str(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty || s.toLowerCase() == 'null' ? null : s;
}

num? _num(dynamic v) {
  if (v == null) return null;
  if (v is num) return v;
  return num.tryParse(v.toString().trim());
}

int? _int(dynamic v) => _num(v)?.toInt();

DateTime? _date(dynamic v) {
  final s = _str(v);
  return s == null ? null : DateTime.tryParse(s)?.toLocal();
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

/// One server page of a report.
class ActivityPage<T> {
  final List<T> items;
  final int page;
  final int size;
  final int totalItems;
  final int totalPages;

  /// Optional backend-calculated totals for the summary cards (e.g.
  /// `totalGiftsClaimed`); empty when the backend sends none.
  final Map<String, num> summary;

  const ActivityPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalItems,
    required this.totalPages,
    this.summary = const {},
  });

  /// Reads `data` (or the body itself) as a Spring-style page:
  /// `content`/`items`/`records`, `totalElements`/`totalItems`,
  /// `totalPages`, `number`/`page`/`currentPage`, `size`.
  factory ActivityPage.fromResponseBody(
    Map<String, dynamic> body,
    T Function(Map<String, dynamic>) parseItem, {
    required int requestedPage,
    required int requestedSize,
  }) {
    final rawData = body['data'];
    final data = rawData is Map ? Map<String, dynamic>.from(rawData) : body;
    final rawItems = rawData is List
        ? rawData
        : (data['content'] ?? data['items'] ?? data['records'] ?? const []);
    final items = [
      for (final e in (rawItems is List ? rawItems : const []))
        if (e is Map) parseItem(Map<String, dynamic>.from(e)),
    ];
    final summary = <String, num>{};
    _map(data['summary']).forEach((k, v) {
      final n = _num(v);
      if (n != null) summary[k] = n;
    });
    final totalItems =
        _int(data['totalElements'] ?? data['totalItems']) ?? items.length;
    return ActivityPage(
      items: items,
      page: _int(data['number'] ?? data['page'] ?? data['currentPage']) ??
          requestedPage,
      size: _int(data['size'] ?? data['pageSize']) ?? requestedSize,
      totalItems: totalItems,
      totalPages: _int(data['totalPages']) ??
          (totalItems == 0 ? 0 : (totalItems / requestedSize).ceil()),
      summary: summary,
    );
  }
}

/// A person on a report row (buyer, gift purchaser or recipient).
class ActivityUser {
  final String? userId;
  final String? name;
  final String? email;
  final String? mobile;

  const ActivityUser({this.userId, this.name, this.email, this.mobile});

  factory ActivityUser.fromJson(Map<String, dynamic> j) => ActivityUser(
        userId: _str(j['userId'] ?? j['id']),
        name: _str(j['userName'] ?? j['name'] ?? j['fullName']),
        email: _str(j['email'] ?? j['emailId']),
        mobile: _str(j['mobile'] ?? j['mobileNumber'] ?? j['contactNumber']),
      );

  /// Reads the person from a nested object under [key] when present,
  /// otherwise from prefixed flat keys (e.g. `purchaserName`).
  factory ActivityUser.fromRow(Map<String, dynamic> row, String key) {
    final nested = row[key];
    if (nested is Map) {
      return ActivityUser.fromJson(Map<String, dynamic>.from(nested));
    }
    return ActivityUser(
      userId: _str(row['${key}Id'] ?? row['${key}UserId']),
      name: _str(row['${key}Name']),
      email: _str(row['${key}Email']),
      mobile: _str(row['${key}Mobile'] ?? row['${key}MobileNumber']),
    );
  }
}

/// Direct Purchases: one row per direct purchase (never a gift recipient).
class DirectPurchaseRecord {
  final ActivityUser buyer;
  final String? movieTitle;
  final DateTime? purchaseDate;
  final num? amount;
  final String? paymentMethod;

  /// Application purchase identifier, not necessarily a gateway transaction.
  final String? transactionId;
  final String? status;

  const DirectPurchaseRecord({
    required this.buyer,
    this.movieTitle,
    this.purchaseDate,
    this.amount,
    this.paymentMethod,
    this.transactionId,
    this.status,
  });

  factory DirectPurchaseRecord.fromJson(Map<String, dynamic> j) {
    final buyer = j['buyer'] is Map || j['user'] is Map
        ? ActivityUser.fromJson(_map(j['buyer'] ?? j['user']))
        : ActivityUser.fromJson(j);
    return DirectPurchaseRecord(
      buyer: buyer,
      movieTitle: _str(j['movieTitle'] ?? j['movieName'] ?? j['contentTitle']),
      purchaseDate: _date(j['purchaseDate'] ?? j['purchasedAt']),
      amount: _num(j['purchaseAmount'] ?? j['amount']),
      paymentMethod: _str(j['paymentMethod']),
      transactionId: _str(j['transactionId'] ?? j['purchaseId']),
      status: _str(j['status'] ?? j['purchaseStatus']),
    );
  }
}

/// A recipient who claimed (part of) a gift batch.
class GiftRecipient {
  final ActivityUser user;
  final DateTime? claimDate;
  final String? claimStatus;
  final String? claimId;

  const GiftRecipient({
    required this.user,
    this.claimDate,
    this.claimStatus,
    this.claimId,
  });

  factory GiftRecipient.fromJson(Map<String, dynamic> j) => GiftRecipient(
        user: j['recipient'] is Map || j['user'] is Map
            ? ActivityUser.fromJson(_map(j['recipient'] ?? j['user']))
            : ActivityUser.fromJson(j),
        claimDate: _date(j['claimDate'] ?? j['claimedAt']),
        claimStatus: _str(j['claimStatus'] ?? j['status']),
        claimId: _str(j['claimId'] ?? j['giftUsageId']),
      );
}

/// One original gift purchase batch (one row in Gift Purchases; the parent
/// of the recipients in Gift Claims).
class GiftPurchaseBatch {
  final ActivityUser purchaser;
  final String? movieTitle;
  final String? giftTransactionId;
  final String? giftCode;
  final DateTime? purchaseDate;
  final int? giftCount;

  /// Historical price per gift at purchase time.
  final num? pricePerGift;
  final num? totalPaid;

  /// Latest selling price of the movie (separate from the historical price).
  final num? currentMoviePrice;
  final int? claimedGifts;
  final int? remainingGifts;

  /// PURCHASED, PARTIALLY_CLAIMED, CLAIMED or INACTIVE, as returned.
  final String? giftStatus;

  /// e.g. LEGACY_UNVERIFIED, as returned; never upgraded to "paid".
  final String? paymentStatus;
  final List<GiftRecipient> recipients;

  const GiftPurchaseBatch({
    required this.purchaser,
    this.movieTitle,
    this.giftTransactionId,
    this.giftCode,
    this.purchaseDate,
    this.giftCount,
    this.pricePerGift,
    this.totalPaid,
    this.currentMoviePrice,
    this.claimedGifts,
    this.remainingGifts,
    this.giftStatus,
    this.paymentStatus,
    this.recipients = const [],
  });

  factory GiftPurchaseBatch.fromJson(Map<String, dynamic> j) {
    final rawRecipients = j['recipients'] ?? j['claims'] ?? const [];
    return GiftPurchaseBatch(
      purchaser: ActivityUser.fromRow(j, 'purchaser'),
      movieTitle: _str(j['movieTitle'] ?? j['movieName'] ?? j['contentTitle']),
      giftTransactionId: _str(j['giftTransactionId'] ?? j['giftMasterId']),
      giftCode: _str(j['giftCode'] ?? j['couponCode']),
      purchaseDate: _date(j['giftPurchaseDate'] ?? j['purchaseDate']),
      giftCount: _int(j['giftCount'] ?? j['totalGifts']),
      pricePerGift: _num(j['giftPurchasePrice'] ?? j['pricePerGift']),
      totalPaid: _num(j['totalPaid'] ?? j['totalAmount']),
      currentMoviePrice: _num(j['currentMoviePrice']),
      claimedGifts: _int(j['claimedGifts'] ?? j['claimedCount']),
      remainingGifts: _int(j['remainingGifts'] ?? j['remainingCount']),
      giftStatus: _str(j['giftStatus'] ?? j['status']),
      paymentStatus: _str(j['paymentStatus']),
      recipients: [
        for (final r in (rawRecipients is List ? rawRecipients : const []))
          if (r is Map) GiftRecipient.fromJson(Map<String, dynamic>.from(r)),
      ],
    );
  }
}

/// One row of the Gift Claims table: a recipient's claim with its batch.
class GiftClaimRow {
  final GiftPurchaseBatch batch;
  final GiftRecipient recipient;
  const GiftClaimRow(this.batch, this.recipient);

  /// The claims report returns purchase batches with nested recipients;
  /// this flattens them to one row per claim, dropping duplicates (same
  /// claim ID, or same batch + recipient when no claim ID is returned).
  static List<GiftClaimRow> flatten(List<GiftPurchaseBatch> batches) {
    final seen = <String>{};
    final rows = <GiftClaimRow>[];
    for (final batch in batches) {
      for (final recipient in batch.recipients) {
        final key = recipient.claimId != null
            ? 'claim:${recipient.claimId}'
            : 'batch:${batch.giftTransactionId}|user:${recipient.user.userId}'
                '|${recipient.user.email}|${recipient.claimDate}';
        if (seen.add(key)) rows.add(GiftClaimRow(batch, recipient));
      }
    }
    return rows;
  }
}

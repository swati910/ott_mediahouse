import '../json_numbers.dart';
import 'content_transaction.dart' show parseFlexibleDate;

/// Null-safe parsing helpers for regular `SERIES` buyers & analytics.
/// Missing backend fields ALWAYS stay `null` (never fabricated as `0`).

num? _firstNum(Map<String, dynamic> map, List<String> keys) {
  for (final k in keys) {
    if (map.containsKey(k) && map[k] != null) {
      final n = jsonNum(map[k]);
      if (n != null) return n;
    }
  }
  return null;
}

int? _firstInt(Map<String, dynamic> map, List<String> keys) {
  for (final k in keys) {
    if (map.containsKey(k) && map[k] != null) {
      final n = jsonInt(map[k]);
      if (n != null) return n;
    }
  }
  return null;
}

String? _firstString(Map<String, dynamic> map, List<String> keys) {
  for (final k in keys) {
    final v = map[k];
    if (v == null) continue;
    final s = v.toString().trim();
    if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
  }
  return null;
}

bool? _firstBool(Map<String, dynamic> map, List<String> keys) {
  for (final k in keys) {
    final v = map[k];
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final l = v.trim().toLowerCase();
      if (l == 'true' || l == '1' || l == 'yes') return true;
      if (l == 'false' || l == '0' || l == 'no') return false;
    }
  }
  return null;
}

DateTime? _firstDate(Map<String, dynamic> map, List<String> keys) {
  for (final k in keys) {
    final v = map[k];
    if (v == null) continue;
    if (v is List && v.length >= 3 && v.every((e) => e is int)) {
      final vals = v.cast<int>();
      int at(int i) => i < vals.length ? vals[i] : 0;
      return DateTime(at(0), at(1), at(2), at(3), at(4), at(5));
    }
    final parsed = parseFlexibleDate(v);
    if (parsed != null) return parsed;
  }
  return null;
}

Map<String, dynamic> _asMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Map<String, dynamic>> _asMapList(dynamic value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

/// Filter options for the Series Buyers List.
///
/// Maps directly onto `GET /api/contentList/getUsersByContentId` Swagger
/// parameters (`contentId`, `keyword`, `startDate`, `endDate`, `country`,
/// `state`, `district`, `taluka`, `city`, `pincode`, `gender`, `page`, `size`).
/// `seasonId`, `episodeId`, `purchaseType`, and `paymentStatus` are held in
/// the UI filter model for forward-compatibility and client-side filtering
/// when the backend returns those fields.
class SeriesBuyersFilter {
  const SeriesBuyersFilter({
    this.keyword = '',
    this.startDate,
    this.endDate,
    this.country = '',
    this.state = '',
    this.district = '',
    this.taluka = '',
    this.city = '',
    this.pincode = '',
    this.gender,
    this.seasonId,
    this.episodeId,
    this.purchaseType = 'ALL',
    this.paymentStatus = 'ALL',
    this.page = 0,
    this.size = 10,
  });

  final String keyword;
  final String? startDate; // yyyy-MM-dd
  final String? endDate; // yyyy-MM-dd
  final String country;
  final String state;
  final String district;
  final String taluka;
  final String city;
  final String pincode;
  final String? gender;
  final int? seasonId;
  final int? episodeId;
  final String purchaseType; // ALL | FULL_SERIES | SEASON | EPISODE | GIFT
  final String paymentStatus; // ALL | SUCCESS | COMPLETED | PENDING | FAILED
  final int page;
  final int size;

  bool get hasAnyFilter =>
      keyword.trim().isNotEmpty ||
      (startDate?.trim().isNotEmpty ?? false) ||
      (endDate?.trim().isNotEmpty ?? false) ||
      country.trim().isNotEmpty ||
      state.trim().isNotEmpty ||
      district.trim().isNotEmpty ||
      taluka.trim().isNotEmpty ||
      city.trim().isNotEmpty ||
      pincode.trim().isNotEmpty ||
      (gender?.trim().isNotEmpty ?? false) ||
      seasonId != null ||
      episodeId != null ||
      purchaseType != 'ALL' ||
      paymentStatus != 'ALL';

  bool get hasClientOnlyFilter =>
      purchaseType != 'ALL' || paymentStatus != 'ALL';

  SeriesBuyersFilter copyWith({
    String? keyword,
    String? startDate,
    bool clearStartDate = false,
    String? endDate,
    bool clearEndDate = false,
    String? country,
    String? state,
    String? district,
    String? taluka,
    String? city,
    String? pincode,
    String? gender,
    bool clearGender = false,
    int? seasonId,
    bool clearSeasonId = false,
    int? episodeId,
    bool clearEpisodeId = false,
    String? purchaseType,
    String? paymentStatus,
    int? page,
    int? size,
  }) =>
      SeriesBuyersFilter(
        keyword: keyword ?? this.keyword,
        startDate: clearStartDate ? null : (startDate ?? this.startDate),
        endDate: clearEndDate ? null : (endDate ?? this.endDate),
        country: country ?? this.country,
        state: state ?? this.state,
        district: district ?? this.district,
        taluka: taluka ?? this.taluka,
        city: city ?? this.city,
        pincode: pincode ?? this.pincode,
        gender: clearGender ? null : (gender ?? this.gender),
        seasonId: clearSeasonId ? null : (seasonId ?? this.seasonId),
        episodeId: clearEpisodeId ? null : (episodeId ?? this.episodeId),
        purchaseType: purchaseType ?? this.purchaseType,
        paymentStatus: paymentStatus ?? this.paymentStatus,
        page: page ?? this.page,
        size: size ?? this.size,
      );

  /// Updates the selected season and clears [episodeId] if it does not belong
  /// to the newly selected season.
  SeriesBuyersFilter withSeason(
    int? newSeasonId, {
    required Set<int> validEpisodeIdsForSeason,
  }) {
    final keepEpisode =
        episodeId != null && validEpisodeIdsForSeason.contains(episodeId);
    return copyWith(
      seasonId: newSeasonId,
      clearSeasonId: newSeasonId == null,
      clearEpisodeId: !keepEpisode,
      page: 0,
    );
  }

  /// Query params accepted by `GET /api/contentList/getUsersByContentId`.
  Map<String, String> toContentBuyersQuery(int contentId) {
    final params = <String, String>{
      'contentId': '$contentId',
      'page': '$page',
      'size': '$size',
    };
    void put(String key, String? value) {
      final v = value?.trim();
      if (v != null && v.isNotEmpty) params[key] = v;
    }

    put('keyword', keyword);
    put('startDate', startDate);
    put('endDate', endDate);
    put('country', country);
    put('state', state);
    put('district', district);
    put('taluka', taluka);
    put('city', city);
    put('pincode', pincode);
    put('gender', gender);
    return params;
  }
}

/// One buyer/purchase row returned for a regular `SERIES`.
class SeriesBuyerItem {
  const SeriesBuyerItem({
    this.id,
    this.userId,
    this.customerRef,
    this.userName,
    this.profileImage,
    this.purchaseType,
    this.fullSeriesPurchased,
    this.seasonId,
    this.seasonNumber,
    this.seasonTitle,
    this.seasonsPurchasedCount,
    this.episodeId,
    this.episodeNumber,
    this.episodeTitle,
    this.episodesPurchasedCount,
    this.transactionCount,
    this.amountPaid,
    this.productionHouseEarnings,
    this.purchaseDate,
    this.firstPurchaseDate,
    this.validTill,
    this.paymentStatus,
    this.transactionId,
    this.country,
    this.state,
    this.district,
    this.taluka,
    this.city,
    this.pincode,
    this.gender,
  });

  final int? id;
  final int? userId;
  final String? customerRef;
  final String? userName;
  final String? profileImage;

  /// Raw backend classification (e.g. `FULL_SERIES`, `SEASON`, `EPISODE`,
  /// `GIFT`, `GIFT_REDEMPTION`). Remains `null` if the API does not send one.
  final String? purchaseType;
  final bool? fullSeriesPurchased;
  final int? seasonId;
  final int? seasonNumber;
  final String? seasonTitle;
  final int? seasonsPurchasedCount;
  final int? episodeId;
  final int? episodeNumber;
  final String? episodeTitle;
  final int? episodesPurchasedCount;
  final int? transactionCount;
  final num? amountPaid;
  final num? productionHouseEarnings;
  final DateTime? purchaseDate;
  final DateTime? firstPurchaseDate;
  final DateTime? validTill;
  final String? paymentStatus;
  final String? transactionId;
  final String? country;
  final String? state;
  final String? district;
  final String? taluka;
  final String? city;
  final String? pincode;
  final String? gender;

  String get displayName =>
      userName ??
      customerRef ??
      (userId != null ? 'User #$userId' : 'Authorized Buyer');

  String get authorizedIdentifier =>
      customerRef ?? (userId != null ? 'ID #$userId' : (id != null ? 'Ref #$id' : '—'));

  String get locationLabel {
    final parts = [city, taluka, district, state, country]
        .where((e) => e != null && e.trim().isNotEmpty)
        .map((e) => e!.trim())
        .toList();
    if (parts.isEmpty && (pincode ?? '').trim().isEmpty) return '—';
    final base = parts.join(', ');
    if ((pincode ?? '').trim().isNotEmpty) {
      return base.isEmpty ? pincode!.trim() : '$base (${pincode!.trim()})';
    }
    return base;
  }

  String get purchaseTypeLabel {
    if (purchaseType != null) return formatSeriesPurchaseType(purchaseType!);
    if (fullSeriesPurchased == true) return 'Full Series';
    if (seasonId != null || seasonNumber != null) return 'Season Purchase';
    if (episodeId != null || episodeNumber != null) return 'Episode Purchase';
    return 'Not classified';
  }

  bool get isFullSeries =>
      fullSeriesPurchased == true ||
      (purchaseType?.toUpperCase().contains('FULL') ?? false);

  factory SeriesBuyerItem.fromJson(Map<String, dynamic> map) {
    return SeriesBuyerItem(
      id: _firstInt(map, ['id']),
      userId: _firstInt(map, ['userId', 'user_id', 'customerId']),
      customerRef: _firstString(
        map,
        ['buyerRef', 'userRef', 'customerRef', 'maskedId'],
      ),
      userName: _firstString(map, [
        'userName',
        'username',
        'buyerDisplayName',
        'displayName',
        'customerName',
        'name',
        'fullName',
      ]),
      profileImage: _firstString(
        map,
        ['profileImage', 'profileImageUrl', 'avatarUrl', 'avatar', 'photoUrl'],
      ),
      purchaseType: _firstString(
        map,
        ['purchaseType', 'transactionType', 'accessType', 'type'],
      ),
      fullSeriesPurchased: _firstBool(
        map,
        ['fullSeriesPurchased', 'hasFullSeries', 'isFullSeries'],
      ),
      seasonId: _firstInt(map, ['seasonId']),
      seasonNumber: _firstInt(map, ['seasonNumber']),
      seasonTitle: _firstString(map, ['seasonTitle', 'seasonName']),
      seasonsPurchasedCount: _firstInt(
        map,
        ['seasonsPurchasedCount', 'seasonsPurchased', 'totalSeasonsPurchased'],
      ),
      episodeId: _firstInt(map, ['episodeId']),
      episodeNumber: _firstInt(map, ['episodeNumber']),
      episodeTitle: _firstString(map, ['episodeTitle', 'episodeName']),
      episodesPurchasedCount: _firstInt(
        map,
        [
          'episodesPurchasedCount',
          'episodesPurchased',
          'totalEpisodesPurchased',
        ],
      ),
      transactionCount: _firstInt(
        map,
        ['transactionCount', 'totalTransactions', 'purchaseCount'],
      ),
      amountPaid: _firstNum(map, [
        'amountPaid',
        'totalAmountPaid',
        'finalAmount',
        'paidAmount',
        'amount',
        'price',
      ]),
      productionHouseEarnings: _firstNum(map, [
        'productionHouseEarnings',
        'productionHouseRevenue',
        'mediaHouseRevenue',
        'yourEarnings',
      ]),
      purchaseDate: _firstDate(map, [
        'purchaseDate',
        'purchaseDateTime',
        'purchasedAt',
        'latestPurchaseAt',
        'createdAt',
        'createdDate',
        'date',
      ]),
      firstPurchaseDate: _firstDate(
        map,
        ['firstPurchaseAt', 'firstPurchaseDate'],
      ),
      validTill: _firstDate(
        map,
        ['validTill', 'expiryDate', 'expiresAt', 'accessExpiresAt', 'endDate'],
      ),
      paymentStatus: _firstString(map, ['paymentStatus', 'status']),
      transactionId: _firstString(
        map,
        ['transactionId', 'txnId', 'transactionReference', 'orderId'],
      ),
      country: _firstString(map, ['country']),
      state: _firstString(map, ['state']),
      district: _firstString(map, ['district']),
      taluka: _firstString(map, ['taluka']),
      city: _firstString(map, ['city']),
      pincode: _firstString(map, ['pincode', 'pinCode', 'zipCode']),
      gender: _firstString(map, ['gender']),
    );
  }
}

/// Paginated buyers response plus any optional summary totals returned by the
/// backend envelope (never inventing missing totals).
class SeriesBuyersPage {
  const SeriesBuyersPage({
    required this.items,
    this.page = 0,
    this.size = 10,
    this.totalElements,
    this.totalPages,
    this.summary,
  });

  final List<SeriesBuyerItem> items;
  final int page;
  final int size;
  final int? totalElements;
  final int? totalPages;
  final SeriesBuyersSummary? summary;

  int get effectiveTotalElements => totalElements ?? items.length;
  int get effectiveTotalPages {
    if (totalPages != null && totalPages! > 0) return totalPages!;
    if (totalElements != null && size > 0) {
      return (totalElements! / size).ceil().clamp(1, 1 << 20);
    }
    return 1;
  }

  bool get hasNext => page + 1 < effectiveTotalPages;

  /// True if any item carries backend purchase classification.
  bool get hasPurchaseClassification =>
      items.any((e) => e.purchaseType != null || e.fullSeriesPurchased != null);

  factory SeriesBuyersPage.fromResponseBody(
    Map<String, dynamic> root, {
    int fallbackPage = 0,
    int fallbackSize = 10,
  }) {
    final data = root['data'];
    if (data is List) {
      final list =
          _asMapList(data).map(SeriesBuyerItem.fromJson).toList(growable: false);
      return SeriesBuyersPage(
        items: list,
        page: fallbackPage,
        size: fallbackSize,
        totalElements: list.length,
        totalPages: 1,
      );
    }
    final map = data is Map ? _asMap(data) : root;
    List<Map<String, dynamic>> rawList = const [];
    for (final k in const ['content', 'users', 'userList', 'buyers', 'items']) {
      if (map[k] is List) {
        rawList = _asMapList(map[k]);
        break;
      }
    }
    final items = rawList.map(SeriesBuyerItem.fromJson).toList(growable: false);
    final summaryMap =
        map['summary'] is Map ? _asMap(map['summary']) : map;
    return SeriesBuyersPage(
      items: items,
      page: _firstInt(map, ['number', 'currentPage', 'page']) ?? fallbackPage,
      size: _firstInt(map, ['size', 'pageSize']) ?? fallbackSize,
      totalElements:
          _firstInt(map, ['totalElements', 'totalCount', 'total']),
      totalPages: _firstInt(map, ['totalPages', 'pages']),
      summary: SeriesBuyersSummary.fromJson(summaryMap),
    );
  }
}

/// Optional summary counts/amounts returned by backend analytics endpoints.
/// Every missing field remains `null`.
class SeriesBuyersSummary {
  const SeriesBuyersSummary({
    this.totalUniqueBuyers,
    this.fullSeriesPurchases,
    this.totalSeasonPurchases,
    this.totalEpisodePurchases,
    this.totalTransactions,
    this.totalPurchaseAmount,
    this.productionHouseRevenue,
    this.totalEpisodes,
    this.views,
  });

  final int? totalUniqueBuyers;
  final int? fullSeriesPurchases;
  final int? totalSeasonPurchases;
  final int? totalEpisodePurchases;
  final int? totalTransactions;
  final num? totalPurchaseAmount;
  final num? productionHouseRevenue;
  final int? totalEpisodes;
  final int? views;

  factory SeriesBuyersSummary.fromJson(Map<String, dynamic> map) {
    final s = map['summary'] is Map
        ? _asMap(map['summary'])
        : (map['overview'] is Map
            ? _asMap(map['overview'])
            : (map['metrics'] is Map ? _asMap(map['metrics']) : map));
    final rev = map['revenue'] is Map ? _asMap(map['revenue']) : s;
    final aud = map['audience'] is Map ? _asMap(map['audience']) : s;
    return SeriesBuyersSummary(
      totalUniqueBuyers: _firstInt(s, [
            'totalUniqueBuyers',
            'uniqueBuyers',
            'uniqueBuyersCount',
            'totalBuyers',
            'buyerCount',
            'buyersCount',
            'totalUsers',
            'uniqueUsers',
          ]) ??
          _firstInt(aud, [
            'totalUniqueBuyers',
            'uniqueBuyers',
            'totalBuyers',
            'totalUsers',
          ]),
      fullSeriesPurchases: _firstInt(s, [
        'fullSeriesPurchases',
        'fullSeriesPurchasesCount',
        'fullSeriesPurchaseCount',
        'seriesPurchases',
      ]),
      totalSeasonPurchases: _firstInt(s, [
        'totalSeasonPurchases',
        'seasonPurchases',
        'seasonPurchasesCount',
        'directSeasonPurchases',
      ]),
      totalEpisodePurchases: _firstInt(s, [
        'totalEpisodePurchases',
        'episodePurchases',
        'episodePurchasesCount',
        'directEpisodePurchases',
        'directPurchasesCount',
        'individualPurchasesCount',
      ]),
      totalTransactions: _firstInt(s, [
        'totalTransactions',
        'totalPurchaseCount',
        'totalPurchases',
        'purchaseCount',
        'paidTransactions',
        'totalOrders',
      ]),
      totalPurchaseAmount: _firstNum(s, [
            'totalPurchaseAmount',
            'totalRevenue',
            'purchaseAmount',
            'grossRevenue',
            'totalCustomerPayment',
            'revenue',
          ]) ??
          _firstNum(rev, [
            'totalPurchaseAmount',
            'totalRevenue',
            'grossRevenue',
            'revenue',
          ]),
      productionHouseRevenue: _firstNum(s, [
            'productionHouseRevenue',
            'productionHouseEarnings',
            'mediaHouseRevenue',
            'netRevenue',
            'productionHouseNet',
          ]) ??
          _firstNum(rev, [
            'productionHouseRevenue',
            'productionHouseEarnings',
            'mediaHouseRevenue',
            'netRevenue',
          ]),
      totalEpisodes: _firstInt(s, ['totalEpisodes', 'episodeCount']),
      views: _firstInt(s, ['totalViews', 'views', 'viewCount']),
    );
  }
}

/// Human-friendly label for purchase classification strings returned by API.
String formatSeriesPurchaseType(String raw) {
  final u = raw.trim().toUpperCase();
  if (u.isEmpty) return 'Not classified';
  if (u.contains('REDEMP') || u.contains('CLAIM')) return 'Gift Redemption';
  if (u.contains('FULL') || u == 'SERIES') return 'Full Series';
  if (u.contains('SEASON')) return 'Season Purchase';
  if (u.contains('EPISODE') || u.contains('PART')) return 'Episode Purchase';
  if (u.contains('GIFT')) return 'Gift Purchase';
  if (u.contains('ACCESS') || u.contains('GRANT')) return 'Access Grant';
  return raw
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');
}

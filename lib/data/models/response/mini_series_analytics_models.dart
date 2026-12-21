import '../json_numbers.dart';
import 'content_transaction.dart' show parseFlexibleDate;

/// Parsing helpers that tolerate multiple backend field names without ever
/// fabricating numbers (missing values stay `null`) or exposing Admin-only
/// fields or raw gift redemption codes.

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

/// Masks any redemption code so the full secret code is never shown in UI.
String? maskGiftCode(String? raw) {
  if (raw == null) return null;
  final s = raw.trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  if (s.contains('•') || s.contains('*')) return s;
  if (s.length <= 4) return '••••';
  return '${'•' * (s.length - 4)}${s.substring(s.length - 4)}';
}

/// Unwraps `{ success, message, data }` envelope and returns `data` (or the
/// root map when no envelope is present).
dynamic unwrapAnalyticsData(Map<String, dynamic> root) {
  if (root.containsKey('data')) return root['data'];
  return root;
}

/// Generic paginated response container for all list endpoints.
class AnalyticsPage<T> {
  const AnalyticsPage({
    required this.items,
    this.page = 0,
    this.size = 20,
    this.totalElements,
    this.totalPages,
    this.hasNext,
    this.rawMeta = const {},
  });

  final List<T> items;
  final int page;
  final int size;
  final int? totalElements;
  final int? totalPages;
  final bool? hasNext;
  final Map<String, dynamic> rawMeta;

  int get effectiveTotalElements => totalElements ?? items.length;

  int get effectiveTotalPages {
    if (totalPages != null && totalPages! > 0) return totalPages!;
    if (totalElements != null && size > 0) {
      return (totalElements! / size).ceil().clamp(1, 1 << 20);
    }
    return 1;
  }

  bool get canGoNext {
    if (hasNext != null) return hasNext!;
    if (totalPages != null) return page + 1 < totalPages!;
    return items.length >= size;
  }

  factory AnalyticsPage.fromDynamic(
    dynamic data,
    T Function(Map<String, dynamic> item) parse, {
    List<String> listKeys = const [
      'content',
      'items',
      'records',
      'rows',
      'results',
      'buyers',
      'purchases',
      'transactions',
      'episodes',
      'gifts',
      'giftPurchases',
      'likedUsers',
      'users',
      'likes',
      'settlements',
      'list',
    ],
    int fallbackPage = 0,
    int fallbackSize = 20,
  }) {
    if (data == null) {
      return AnalyticsPage(
        items: const [],
        page: fallbackPage,
        size: fallbackSize,
        totalElements: 0,
        totalPages: 1,
        hasNext: false,
      );
    }
    if (data is List) {
      final parsed = _asMapList(data).map(parse).toList(growable: false);
      return AnalyticsPage(
        items: parsed,
        page: fallbackPage,
        size: fallbackSize,
        totalElements: parsed.length,
        totalPages: 1,
        hasNext: false,
      );
    }
    final map = _asMap(data);
    List<Map<String, dynamic>> rawItems = const [];
    for (final k in listKeys) {
      if (map[k] is List) {
        rawItems = _asMapList(map[k]);
        break;
      }
    }
    final page = _firstInt(map, ['page', 'currentPage', 'pageNumber', 'number']) ??
        fallbackPage;
    final size = _firstInt(map, ['size', 'pageSize']) ?? fallbackSize;
    final totalElements = _firstInt(
      map,
      ['totalElements', 'totalItems', 'totalCount', 'total'],
    );
    final totalPages = _firstInt(map, ['totalPages', 'pages']);
    final hasNext = _firstBool(map, ['hasNext', 'hasMore']);
    final last = _firstBool(map, ['last', 'isLast']);
    return AnalyticsPage(
      items: rawItems.map(parse).toList(growable: false),
      page: page,
      size: size,
      totalElements: totalElements,
      totalPages: totalPages,
      hasNext: hasNext ?? (last == null ? null : !last),
      rawMeta: map,
    );
  }
}

// ===========================================================================
// 1. Revenue Summary (`GET .../revenue-summary`)
// ===========================================================================

class MiniSeriesRevenueSummary {
  const MiniSeriesRevenueSummary({
    this.miniSeriesId,
    this.title,
    this.currency,
    this.fullSeriesPrice,
    this.productionHouseEarnings,
    this.customerPayments,
    this.transactionsCount,
    this.uniqueBuyers,
    this.fullSeriesPurchasesCount,
    this.singleEpisodePurchasesCount,
    this.giftOrdersCount,
    this.fullSeriesPurchaseAmount,
    this.singleEpisodePurchaseAmount,
    this.giftPurchaseAmount,
    this.giftUnitsCount,
    this.giftsRedeemedCount,
    this.missingFields = const [],
  });

  final int? miniSeriesId;
  final String? title;
  final String? currency;
  final num? fullSeriesPrice;

  /// Production House net/final earnings (never Admin share).
  final num? productionHouseEarnings;
  final num? customerPayments;
  final int? transactionsCount;
  final int? uniqueBuyers;

  /// Mutually exclusive purchase breakdown counts.
  final int? fullSeriesPurchasesCount;
  final int? singleEpisodePurchasesCount;
  final int? giftOrdersCount;

  final num? fullSeriesPurchaseAmount;
  final num? singleEpisodePurchaseAmount;
  final num? giftPurchaseAmount;
  final int? giftUnitsCount;
  final int? giftsRedeemedCount;

  final List<String> missingFields;

  /// True only when at least one mutually exclusive purchase count is provided.
  bool get hasReliableBreakdown =>
      fullSeriesPurchasesCount != null ||
      singleEpisodePurchasesCount != null ||
      giftOrdersCount != null;

  /// Total of mutually exclusive purchase categories only (never double-counts
  /// gift redemptions or full-series episode grants).
  int get breakdownTotal =>
      (fullSeriesPurchasesCount ?? 0) +
      (singleEpisodePurchasesCount ?? 0) +
      (giftOrdersCount ?? 0);

  factory MiniSeriesRevenueSummary.fromJson(Map<String, dynamic> map) {
    final summaryMap = map['summary'] is Map ? _asMap(map['summary']) : map;
    final breakdownMap = map['purchaseBreakdown'] is Map
        ? _asMap(map['purchaseBreakdown'])
        : (map['breakdown'] is Map ? _asMap(map['breakdown']) : summaryMap);

    final earnings = _firstNum(summaryMap, [
      'productionHouseNet',
      'productionHouseEarnings',
      'productionHouseFinal',
      'productionHouseRevenue',
      'mediaHouseRevenue',
      'mediaHouseEarnings',
      'yourEarnings',
      'netEarnings',
      'netPayableAmount',
      'productionHouseShare',
      'productionHouseGross',
    ]);
    final customerPayments = _firstNum(summaryMap, [
      'totalCustomerPayment',
      'totalCustomerRevenue',
      'customerPayments',
      'customerPayment',
      'totalCustomerPayments',
      'grossCustomerPayment',
      'totalAmountPaid',
      'totalRevenue',
    ]);
    final transactions = _firstInt(summaryMap, [
      'totalTransactions',
      'totalPurchaseCountTxs',
      'transactionCount',
      'transactionsCount',
      'totalSuccessfulTransactions',
      'totalPurchases',
      'totalOrders',
    ]);
    final uniqueBuyers = _firstInt(summaryMap, [
      'uniqueBuyers',
      'uniqueBuyersCount',
      'totalUniqueBuyers',
      'uniqueCustomers',
    ]);

    final fullSeriesCount = _firstInt(breakdownMap, [
      'fullSeriesPurchasesCount',
      'fullSeriesPurchaseCount',
      'fullSeriesCount',
      'fullSeriesPurchases',
      'fullSeriesOrders',
    ]) ??
        _firstInt(summaryMap, [
          'fullSeriesPurchasesCount',
          'fullSeriesPurchaseCount',
          'fullSeriesCount',
          'fullSeriesPurchases',
        ]);

    final singleEpCount = _firstInt(breakdownMap, [
      'directPurchasesCount',
      'directPurchaseCount',
      'directEpisodePurchasesCount',
      'singleEpisodePurchasesCount',
      'singleEpisodeCount',
      'episodePurchasesCount',
      'individualPurchasesCount',
      'individualEpisodePurchasesCount',
    ]) ??
        _firstInt(summaryMap, [
          'directPurchasesCount',
          'directEpisodePurchasesCount',
          'singleEpisodePurchasesCount',
          'episodePurchasesCount',
          'individualPurchasesCount',
        ]);

    final giftOrdersCount = _firstInt(breakdownMap, [
      'giftOrdersCount',
      'giftOrderCount',
      'giftPurchasesCount',
      'giftPurchaseCount',
      'giftOrders',
      'giftsCount',
    ]) ??
        _firstInt(summaryMap, [
          'giftOrdersCount',
          'giftOrderCount',
          'giftPurchasesCount',
          'giftPurchaseCount',
        ]);

    final missing = <String>[];
    if (earnings == null) missing.add('productionHouseEarnings');
    if (customerPayments == null) missing.add('totalCustomerPayment');
    if (transactions == null) missing.add('totalTransactions');
    if (uniqueBuyers == null) missing.add('uniqueBuyers');
    if (fullSeriesCount == null &&
        singleEpCount == null &&
        giftOrdersCount == null) {
      missing.add('purchaseBreakdown');
    }

    return MiniSeriesRevenueSummary(
      miniSeriesId: _firstInt(summaryMap, ['miniSeriesId', 'shortMasterId', 'id']),
      title: _firstString(summaryMap, ['title', 'miniSeriesTitle', 'name']),
      currency: _firstString(summaryMap, ['currency']) ?? 'INR',
      fullSeriesPrice: _firstNum(summaryMap, [
        'fullSeriesPrice',
        'fullPurchasePrice',
        'seriesPrice',
        'fullSeriesAmount',
      ]),
      productionHouseEarnings: earnings,
      customerPayments: customerPayments,
      transactionsCount: transactions,
      uniqueBuyers: uniqueBuyers,
      fullSeriesPurchasesCount: fullSeriesCount,
      singleEpisodePurchasesCount: singleEpCount,
      giftOrdersCount: giftOrdersCount,
      fullSeriesPurchaseAmount: _firstNum(summaryMap, [
        'fullSeriesPurchaseAmount',
        'fullSeriesRevenue',
        'fullSeriesAmount',
      ]),
      singleEpisodePurchaseAmount: _firstNum(summaryMap, [
        'directEpisodePurchaseAmount',
        'directPurchaseAmount',
        'episodePurchaseAmount',
        'individualPurchaseAmount',
      ]),
      giftPurchaseAmount: _firstNum(summaryMap, [
        'giftPurchaseAmount',
        'giftRevenue',
        'giftAmount',
      ]),
      giftUnitsCount: _firstInt(summaryMap, [
        'giftedCountUnits',
        'giftUnitsCount',
        'totalGiftUnits',
        'giftUnits',
      ]),
      giftsRedeemedCount: _firstInt(summaryMap, [
        'giftsRedeemed',
        'redeemedGifts',
        'redeemedCount',
      ]),
      missingFields: missing,
    );
  }
}

// ===========================================================================
// 2. Revenue Chart (`GET .../revenue-chart`)
// ===========================================================================

enum MiniSeriesChartGroupBy {
  day('DAY', 'Daily'),
  month('MONTH', 'Monthly'),
  year('YEAR', 'Yearly');

  const MiniSeriesChartGroupBy(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

class MiniSeriesChartPoint {
  const MiniSeriesChartPoint({
    required this.label,
    this.earnings,
    this.customerRevenue,
    this.purchaseCount,
  });

  final String label;
  final num? earnings;
  final num? customerRevenue;
  final int? purchaseCount;

  factory MiniSeriesChartPoint.fromJson(Map<String, dynamic> map) {
    final label = _firstString(map, [
          'label',
          'period',
          'date',
          'bucket',
          'bucketDate',
          'day',
          'month',
          'year',
          'x',
        ]) ??
        '';
    final earnings = _firstNum(map, [
      'productionHouseRevenue',
      'productionHouseEarnings',
      'productionHouseNet',
      'mediaHouseRevenue',
      'yourEarnings',
      'earnings',
      'netEarnings',
      'revenue',
      'amount',
      'value',
      'y',
    ]);
    final customerRevenue = _firstNum(map, [
      'customerRevenue',
      'totalCustomerPayment',
      'customerPayments',
      'grossAmount',
    ]);
    final purchaseCount = _firstInt(map, [
      'purchaseCount',
      'transactionsCount',
      'totalTransactions',
      'count',
    ]);
    return MiniSeriesChartPoint(
      label: label,
      earnings: earnings,
      customerRevenue: customerRevenue,
      purchaseCount: purchaseCount,
    );
  }
}

class MiniSeriesRevenueChartData {
  const MiniSeriesRevenueChartData({
    required this.points,
    this.groupBy,
    this.currency,
  });

  final List<MiniSeriesChartPoint> points;
  final String? groupBy;
  final String? currency;

  factory MiniSeriesRevenueChartData.fromDynamic(dynamic data) {
    if (data == null) return const MiniSeriesRevenueChartData(points: []);
    if (data is List) {
      return MiniSeriesRevenueChartData(
        points: _asMapList(data)
            .map(MiniSeriesChartPoint.fromJson)
            .toList(growable: false),
      );
    }
    final map = _asMap(data);
    List<Map<String, dynamic>> rawPoints = const [];
    for (final k in const [
      'points',
      'chartData',
      'dataPoints',
      'series',
      'buckets',
      'items',
      'content',
      'records',
      'rows',
      'data',
    ]) {
      if (map[k] is List) {
        rawPoints = _asMapList(map[k]);
        break;
      }
    }
    return MiniSeriesRevenueChartData(
      points: rawPoints
          .map(MiniSeriesChartPoint.fromJson)
          .toList(growable: false),
      groupBy: _firstString(map, ['groupBy', 'interval', 'granularity']),
      currency: _firstString(map, ['currency']),
    );
  }
}

// ===========================================================================
// 3. Episode Analytics (`GET .../episodes/analytics`)
// ===========================================================================

class MiniSeriesEpisodeAnalyticsItem {
  const MiniSeriesEpisodeAnalyticsItem({
    this.episodeId,
    this.partNumber,
    this.title,
    this.thumbnail,
    this.durationSec,
    this.isFreePreview,
    this.price,
    this.views,
    this.likes,
    this.directPurchasesCount,
    this.uniqueBuyers,
    this.directPurchaseAmount,
    this.productionHouseEarnings,
    this.fullSeriesAccessGrants,
    this.giftUnlocks,
  });

  final int? episodeId;
  final int? partNumber;
  final String? title;
  final String? thumbnail;
  final int? durationSec;
  final bool? isFreePreview;
  final num? price;
  final int? views;
  final int? likes;
  final int? directPurchasesCount;
  final int? uniqueBuyers;
  final num? directPurchaseAmount;
  final num? productionHouseEarnings;

  /// Kept separate from individual episode purchases!
  final int? fullSeriesAccessGrants;
  final int? giftUnlocks;

  factory MiniSeriesEpisodeAnalyticsItem.fromJson(Map<String, dynamic> map) {
    return MiniSeriesEpisodeAnalyticsItem(
      episodeId: _firstInt(map, ['episodeId', 'partId', 'shortPartId', 'id']),
      partNumber: _firstInt(map, ['partNumber', 'episodeNumber', 'number']),
      title: _firstString(map, ['title', 'episodeTitle', 'name']),
      thumbnail: _firstString(map, ['thumbnail', 'thumbnailUrl', 'poster']),
      durationSec: _firstInt(map, ['durationSec', 'duration']),
      isFreePreview:
          _firstBool(map, ['isFreePreview', 'freePreview', 'isFree']),
      price: _firstNum(map, ['price', 'coins', 'episodePrice', 'amount']),
      views: _firstInt(map, ['views', 'viewCount', 'totalViews']),
      likes: _firstInt(map, ['likes', 'likeCount', 'totalLikes']),
      directPurchasesCount: _firstInt(map, [
        'individualPurchasesCount',
        'directPurchasesCount',
        'directPurchaseCount',
        'individualPurchaseCount',
        'purchaseCount',
        'purchasesCount',
      ]),
      uniqueBuyers: _firstInt(map, [
        'uniqueBuyers',
        'uniqueBuyersCount',
        'totalUniqueBuyers',
        'buyerCount',
      ]),
      directPurchaseAmount: _firstNum(map, [
        'individualPurchaseAmount',
        'directPurchaseAmount',
        'purchaseAmount',
        'totalCustomerPayment',
      ]),
      productionHouseEarnings: _firstNum(map, [
        'productionHouseRevenue',
        'productionHouseEarnings',
        'productionHouseNet',
        'mediaHouseRevenue',
        'yourEarnings',
        'earnings',
      ]),
      fullSeriesAccessGrants: _firstInt(map, [
        'fullSeriesAccessGrants',
        'fullSeriesAccessCount',
        'fullSeriesGrants',
        'fullSeriesEntitlements',
      ]),
      giftUnlocks: _firstInt(map, [
        'giftUnlocks',
        'giftUnlockCount',
        'giftAccessGrants',
      ]),
    );
  }
}

// ===========================================================================
// 4. Buyers (`GET .../buyers` & `GET .../episodes/{id}/buyers`)
// ===========================================================================

class MiniSeriesBuyerSummary {
  const MiniSeriesBuyerSummary({
    this.customerId,
    this.buyerRef,
    this.displayName,
    this.purchaseType,
    this.fullSeriesPurchased,
    this.purchasedEpisodeCount,
    this.purchasedEpisodeNumbers = const [],
    this.totalAmountPaid,
    this.productionHouseEarnings,
    this.transactionCount,
    this.firstPurchaseAt,
    this.latestPurchaseAt,
  });

  final int? customerId;
  final String? buyerRef;
  final String? displayName;
  final String? purchaseType;
  final bool? fullSeriesPurchased;
  final int? purchasedEpisodeCount;
  final List<int> purchasedEpisodeNumbers;
  final num? totalAmountPaid;
  final num? productionHouseEarnings;
  final int? transactionCount;
  final DateTime? firstPurchaseAt;
  final DateTime? latestPurchaseAt;

  String get effectiveName =>
      displayName ??
      buyerRef ??
      (customerId != null ? 'Buyer #$customerId' : 'Unknown Buyer');

  String get effectivePurchaseTypeLabel {
    if (purchaseType != null) {
      return formatPurchaseType(purchaseType!);
    }
    if (fullSeriesPurchased == true && (purchasedEpisodeCount ?? 0) > 0) {
      return 'Full Series & Episodes';
    }
    if (fullSeriesPurchased == true) return 'Full Series';
    if ((purchasedEpisodeCount ?? 0) > 0) return 'Single Episodes';
    return '—';
  }

  bool get isFullSeries =>
      fullSeriesPurchased == true ||
      (purchaseType?.toUpperCase().contains('FULL') ?? false);

  factory MiniSeriesBuyerSummary.fromJson(Map<String, dynamic> map) {
    final epNumbers = <int>[];
    for (final k in const [
      'purchasedEpisodeNumbers',
      'episodeNumbers',
      'partNumbers',
      'purchasedEpisodes',
      'episodes',
    ]) {
      final raw = map[k];
      if (raw is List) {
        for (final item in raw) {
          if (item is num) {
            epNumbers.add(item.toInt());
          } else if (item is String) {
            final p = int.tryParse(item.trim());
            if (p != null) epNumbers.add(p);
          } else if (item is Map) {
            final m = Map<String, dynamic>.from(item);
            final p = _firstInt(m, ['partNumber', 'episodeNumber', 'number']);
            if (p != null) epNumbers.add(p);
          }
        }
        if (epNumbers.isNotEmpty) break;
      }
    }
    epNumbers.sort();

    return MiniSeriesBuyerSummary(
      customerId: _firstInt(map, ['customerId', 'userId', 'buyerId', 'id']),
      buyerRef: _firstString(map, ['buyerRef', 'userRef', 'customerRef', 'maskedId']),
      displayName: _firstString(map, [
        'buyerDisplayName',
        'displayName',
        'customerName',
        'userName',
        'name',
        'fullName',
      ]),
      purchaseType:
          _firstString(map, ['purchaseType', 'accessType', 'transactionType']),
      fullSeriesPurchased: _firstBool(
        map,
        ['fullSeriesPurchased', 'hasFullSeries', 'isFullSeries'],
      ),
      purchasedEpisodeCount: _firstInt(map, [
        'purchasedEpisodeCount',
        'episodesPurchasedCount',
        'episodeCount',
        'individualPurchaseCount',
        'purchaseCount',
      ]),
      purchasedEpisodeNumbers: epNumbers,
      totalAmountPaid: _firstNum(map, [
        'totalAmountPaid',
        'totalPaid',
        'amountPaid',
        'totalAmount',
        'finalAmount',
        'totalSpent',
      ]),
      productionHouseEarnings: _firstNum(map, [
        'productionHouseEarnings',
        'productionHouseRevenue',
        'mediaHouseRevenue',
        'yourEarnings',
      ]),
      transactionCount: _firstInt(map, [
        'transactionCount',
        'purchaseCount',
        'totalTransactions',
        'purchasesCount',
      ]),
      firstPurchaseAt: _firstDate(
        map,
        ['firstPurchaseAt', 'firstPurchasedAt', 'firstPurchaseDate'],
      ),
      latestPurchaseAt: _firstDate(map, [
        'latestPurchaseAt',
        'lastPurchaseAt',
        'latestPurchaseDate',
        'lastPurchaseDate',
        'purchaseDateTime',
        'purchasedAt',
      ]),
    );
  }
}

// ===========================================================================
// 5. Purchase Records (`.../episodes/{id}/purchases` & `.../purchase-history`)
// ===========================================================================

class MiniSeriesPurchaseRecord {
  const MiniSeriesPurchaseRecord({
    this.transactionId,
    this.customerId,
    this.buyerName,
    this.purchaseType,
    this.episodeId,
    this.episodeNumber,
    this.episodeTitle,
    this.episodesCount,
    this.purchaseAmount,
    this.discountAmount,
    this.finalAmount,
    this.yourEarnings,
    this.paymentStatus,
    this.purchasedAt,
    this.isGift,
  });

  final String? transactionId;
  final int? customerId;
  final String? buyerName;
  final String? purchaseType;
  final int? episodeId;
  final int? episodeNumber;
  final String? episodeTitle;
  final int? episodesCount;
  final num? purchaseAmount;
  final num? discountAmount;
  final num? finalAmount;
  final num? yourEarnings;
  final String? paymentStatus;
  final DateTime? purchasedAt;
  final bool? isGift;

  /// True when this row is a gift redemption (non-paid entitlement).
  bool get isRedemption {
    final t = (purchaseType ?? '').toUpperCase();
    return t.contains('REDEMP') || t.contains('CLAIM');
  }

  factory MiniSeriesPurchaseRecord.fromJson(Map<String, dynamic> map) {
    return MiniSeriesPurchaseRecord(
      transactionId: _firstString(map, [
        'transactionId',
        'transactionReference',
        'orderReference',
        'referenceId',
        'orderId',
        'paymentId',
        'id',
      ]),
      customerId: _firstInt(map, ['customerId', 'userId', 'buyerId']),
      buyerName: _firstString(map, [
        'buyerDisplayName',
        'buyerName',
        'customerName',
        'userName',
        'displayName',
        'buyerRef',
        'name',
      ]),
      purchaseType: _firstString(
        map,
        ['purchaseType', 'transactionType', 'type', 'entryType'],
      ),
      episodeId: _firstInt(map, ['episodeId', 'partId', 'shortPartId']),
      episodeNumber: _firstInt(map, ['episodeNumber', 'partNumber']),
      episodeTitle: _firstString(map, ['episodeTitle', 'partTitle', 'title']),
      episodesCount: _firstInt(map, ['episodesCount', 'quantity', 'partCount']),
      purchaseAmount: _firstNum(map, [
        'purchaseAmount',
        'originalAmount',
        'grossAmount',
        'baseAmount',
        'amount',
      ]),
      discountAmount: _firstNum(map, ['discountAmount', 'discount']),
      finalAmount: _firstNum(map, [
        'finalAmount',
        'paidAmount',
        'totalPaid',
        'amountPaid',
        'customerPayment',
        'totalAmount',
      ]),
      yourEarnings: _firstNum(map, [
        'productionHouseEarnings',
        'productionHouseRevenue',
        'productionHouseNet',
        'mediaHouseRevenue',
        'yourEarnings',
        'earnings',
      ]),
      paymentStatus: _firstString(map, ['paymentStatus', 'status']),
      purchasedAt: _firstDate(map, [
        'purchaseDateTime',
        'purchasedAt',
        'transactionDate',
        'purchaseDate',
        'createdAt',
        'date',
      ]),
      isGift: _firstBool(map, ['isGift', 'gift']),
    );
  }
}

// ===========================================================================
// 6. Gift Purchases (`GET .../gift-purchases`)
// ===========================================================================

class MiniSeriesGiftSummary {
  const MiniSeriesGiftSummary({
    this.totalGiftOrders,
    this.totalGiftUnits,
    this.redeemedGifts,
    this.unredeemedGifts,
    this.expiredGifts,
    this.giftRevenue,
    this.productionHouseEarnings,
  });

  final int? totalGiftOrders;
  final int? totalGiftUnits;
  final int? redeemedGifts;
  final int? unredeemedGifts;
  final int? expiredGifts;
  final num? giftRevenue;
  final num? productionHouseEarnings;

  factory MiniSeriesGiftSummary.fromJson(Map<String, dynamic> map) {
    final s = map['summary'] is Map ? _asMap(map['summary']) : map;
    return MiniSeriesGiftSummary(
      totalGiftOrders: _firstInt(s, [
        'totalGiftOrders',
        'giftOrdersCount',
        'giftOrders',
        'orderCount',
      ]),
      totalGiftUnits: _firstInt(s, [
        'totalGiftUnits',
        'giftedCountUnits',
        'giftUnits',
        'totalUnits',
      ]),
      redeemedGifts: _firstInt(s, [
        'redeemedGifts',
        'giftsRedeemed',
        'redeemedCount',
        'claimedCount',
        'redeemed',
      ]),
      unredeemedGifts: _firstInt(s, [
        'unredeemedGifts',
        'giftsUnredeemed',
        'unredeemedCount',
        'unclaimedCount',
        'unredeemed',
      ]),
      expiredGifts: _firstInt(s, ['expiredGifts', 'expiredCount', 'expired']),
      giftRevenue: _firstNum(s, [
        'giftRevenue',
        'giftPurchaseAmount',
        'totalGiftAmount',
        'giftAmount',
      ]),
      productionHouseEarnings: _firstNum(s, [
        'giftRevenueProductionHouse',
        'productionHouseEarnings',
        'productionHouseRevenue',
        'mediaHouseRevenue',
        'yourEarnings',
      ]),
    );
  }
}

class MiniSeriesGiftOrder {
  const MiniSeriesGiftOrder({
    this.orderReference,
    this.purchaserName,
    this.giftType,
    this.quantity,
    this.unitPrice,
    this.amount,
    this.productionHouseEarnings,
    this.purchasedAt,
    this.redeemedCount,
    this.unredeemedCount,
    this.status,
    this.maskedCode,
  });

  final String? orderReference;
  final String? purchaserName;
  final String? giftType;
  final int? quantity;
  final num? unitPrice;
  final num? amount;
  final num? productionHouseEarnings;
  final DateTime? purchasedAt;
  final int? redeemedCount;
  final int? unredeemedCount;
  final String? status;
  final String? maskedCode;

  factory MiniSeriesGiftOrder.fromJson(Map<String, dynamic> map) {
    final qty = _firstInt(map, ['giftQuantity', 'quantity', 'units', 'count']);
    final redeemed = _firstInt(map, ['redeemedCount', 'claimedCount', 'redeemed']);
    final unredeemed = _firstInt(map, ['unredeemedCount', 'unclaimedCount', 'unredeemed']) ??
        ((qty != null && redeemed != null) ? (qty - redeemed).clamp(0, qty) : null);
    final rawCode = _firstString(map, [
      'maskedCode',
      'maskedGiftCode',
      'redemptionCodeMasked',
      'giftCode',
      'redemptionCode',
      'code',
    ]);
    return MiniSeriesGiftOrder(
      orderReference: _firstString(map, [
        'orderReference',
        'transactionReference',
        'transactionId',
        'orderId',
        'id',
      ]),
      purchaserName: _firstString(map, [
        'purchaserDisplayName',
        'purchaserName',
        'buyerDisplayName',
        'buyerName',
        'customerName',
        'purchaserRef',
        'buyerRef',
        'userName',
      ]),
      giftType: _firstString(map, ['giftType', 'type', 'purchaseType']) ?? 'Gift',
      quantity: qty,
      unitPrice: _firstNum(map, ['unitPrice', 'pricePerUnit']),
      amount: _firstNum(map, [
        'amount',
        'totalAmount',
        'finalAmount',
        'purchaseAmount',
        'giftAmount',
      ]),
      productionHouseEarnings: _firstNum(map, [
        'productionHouseEarnings',
        'productionHouseRevenue',
        'mediaHouseRevenue',
        'yourEarnings',
        'earnings',
      ]),
      purchasedAt: _firstDate(map, [
        'purchaseDateTime',
        'purchasedAt',
        'purchaseDate',
        'createdAt',
        'date',
      ]),
      redeemedCount: redeemed,
      unredeemedCount: unredeemed,
      status: _firstString(map, ['redemptionStatus', 'status']),
      maskedCode: maskGiftCode(rawCode),
    );
  }
}

class MiniSeriesGiftPurchasesData {
  const MiniSeriesGiftPurchasesData({
    required this.summary,
    required this.page,
  });

  final MiniSeriesGiftSummary summary;
  final AnalyticsPage<MiniSeriesGiftOrder> page;

  factory MiniSeriesGiftPurchasesData.fromDynamic(
    dynamic data, {
    int fallbackPage = 0,
    int fallbackSize = 20,
  }) {
    final map = _asMap(data);
    final summary = MiniSeriesGiftSummary.fromJson(map);
    final page = AnalyticsPage.fromDynamic(
      data,
      MiniSeriesGiftOrder.fromJson,
      listKeys: const [
        'content',
        'items',
        'giftPurchases',
        'gifts',
        'orders',
        'records',
        'rows',
        'transactions',
      ],
      fallbackPage: fallbackPage,
      fallbackSize: fallbackSize,
    );
    return MiniSeriesGiftPurchasesData(summary: summary, page: page);
  }
}

// ===========================================================================
// 7. Liked Users (`GET .../liked-users`)
// ===========================================================================

class MiniSeriesLikedUser {
  const MiniSeriesLikedUser({
    this.userId,
    this.userRef,
    this.displayName,
    this.profileImage,
    this.episodeId,
    this.episodeNumber,
    this.episodeTitle,
    this.likedAt,
  });

  final int? userId;
  final String? userRef;
  final String? displayName;
  final String? profileImage;
  final int? episodeId;
  final int? episodeNumber;
  final String? episodeTitle;
  final DateTime? likedAt;

  String get effectiveName =>
      displayName ??
      userRef ??
      (userId != null ? 'User #$userId' : 'Viewer');

  factory MiniSeriesLikedUser.fromJson(Map<String, dynamic> map) {
    return MiniSeriesLikedUser(
      userId: _firstInt(map, ['userId', 'customerId', 'id']),
      userRef: _firstString(map, ['userRef', 'customerRef', 'maskedId']),
      displayName: _firstString(map, [
        'displayName',
        'userDisplayName',
        'userName',
        'customerName',
        'name',
        'fullName',
      ]),
      profileImage: _firstString(map, [
        'profileImage',
        'profileImageUrl',
        'avatar',
        'avatarUrl',
        'photoUrl',
        'imageUrl',
      ]),
      episodeId: _firstInt(map, ['episodeId', 'partId', 'shortPartId']),
      episodeNumber: _firstInt(map, ['episodeNumber', 'partNumber']),
      episodeTitle: _firstString(map, ['episodeTitle', 'partTitle']),
      likedAt: _firstDate(map, ['likedAt', 'likeDate', 'createdAt', 'date']),
    );
  }
}

// ===========================================================================
// 8. Settlement Details (`GET .../settlement-details`)
// ===========================================================================

class MiniSeriesSettlementRow {
  const MiniSeriesSettlementRow({
    this.reference,
    this.settlementDate,
    this.revenueAmount,
    this.tds,
    this.otherDeductions,
    this.finalSettlementAmount,
    this.status,
  });

  final String? reference;
  final DateTime? settlementDate;
  final num? revenueAmount;
  final num? tds;
  final num? otherDeductions;
  final num? finalSettlementAmount;
  final String? status;

  factory MiniSeriesSettlementRow.fromJson(Map<String, dynamic> map) {
    return MiniSeriesSettlementRow(
      reference: _firstString(map, [
        'settlementReference',
        'reference',
        'referenceId',
        'settlementId',
        'id',
      ]),
      settlementDate: _firstDate(
        map,
        ['settlementDate', 'settledAt', 'paidAt', 'createdAt', 'date'],
      ),
      revenueAmount: _firstNum(map, [
        'revenueAmount',
        'grossAmount',
        'productionHouseEarnings',
        'productionHouseGross',
        'earnings',
      ]),
      tds: _firstNum(map, ['tds', 'tdsAmount', 'taxDeducted']),
      otherDeductions: _firstNum(map, [
        'otherDeductions',
        'deductions',
        'payoutFee',
        'totalDeductions',
        'mediatorCommission',
      ]),
      finalSettlementAmount: _firstNum(map, [
        'finalSettlementAmount',
        'finalPayableAmount',
        'netPayableAmount',
        'settledAmount',
        'netAmount',
      ]),
      status: _firstString(map, ['settlementStatus', 'status']),
    );
  }
}

class MiniSeriesSettlementDetails {
  const MiniSeriesSettlementDetails({
    this.totalEarnings,
    this.settledAmount,
    this.pendingAmount,
    this.totalDeductions,
    this.netPayableAmount,
    this.tdsTotal,
    this.otherDeductionsTotal,
    this.attributionGapNote,
    this.hasLegacyAttributionGap = false,
    this.rows = const [],
  });

  final num? totalEarnings;
  final num? settledAmount;
  final num? pendingAmount;
  final num? totalDeductions;
  final num? netPayableAmount;
  final num? tdsTotal;
  final num? otherDeductionsTotal;
  final String? attributionGapNote;
  final bool hasLegacyAttributionGap;
  final List<MiniSeriesSettlementRow> rows;

  factory MiniSeriesSettlementDetails.fromJson(Map<String, dynamic> map) {
    final s = map['summary'] is Map ? _asMap(map['summary']) : map;
    final rowsList = <Map<String, dynamic>>[];
    for (final k in const [
      'settlements',
      'settlementHistory',
      'history',
      'rows',
      'records',
      'items',
      'content',
    ]) {
      if (map[k] is List) {
        rowsList.addAll(_asMapList(map[k]));
        break;
      }
    }
    final gapNote = _firstString(map, [
          'attributionGapNote',
          'attributionNote',
          'note',
          'gapMessage',
          'limitation',
          'message',
          'reason',
        ]) ??
        _firstString(s, [
          'attributionGapNote',
          'attributionNote',
          'note',
          'gapMessage',
        ]);
    final gapFlag = _firstBool(map, [
          'hasLegacyAttributionGap',
          'legacyAttributionGap',
          'attributionGap',
          'contentTagged',
        ]);
    final hasGap = gapNote != null &&
            (gapNote.toLowerCase().contains('legacy') ||
                gapNote.toLowerCase().contains('tag') ||
                gapNote.toLowerCase().contains('gap') ||
                gapNote.toLowerCase().contains('attribut')) ||
        (gapFlag == true);

    return MiniSeriesSettlementDetails(
      totalEarnings: _firstNum(s, [
        'totalEarnings',
        'productionHouseEarnings',
        'productionHouseGross',
        'productionHouseNet',
        'totalRevenue',
        'earnings',
      ]),
      settledAmount: _firstNum(s, ['settledAmount', 'totalSettled']),
      pendingAmount: _firstNum(s, [
        'pendingAmount',
        'pendingSettlementAmount',
        'totalPending',
      ]),
      totalDeductions: _firstNum(s, [
        'totalDeductions',
        'deductions',
      ]),
      netPayableAmount: _firstNum(s, [
        'netPayableAmount',
        'finalPayableAmount',
        'finalSettlementAmount',
        'netPayable',
      ]),
      tdsTotal: _firstNum(s, ['tds', 'tdsAmount', 'totalTds']),
      otherDeductionsTotal: _firstNum(
        s,
        ['otherDeductions', 'payoutFee', 'otherDeductionsTotal'],
      ),
      attributionGapNote: gapNote,
      hasLegacyAttributionGap: hasGap,
      rows: rowsList
          .map(MiniSeriesSettlementRow.fromJson)
          .toList(growable: false),
    );
  }
}

/// Human-friendly label for a purchase/transaction type returned by the API.
String formatPurchaseType(String raw) {
  final upper = raw.trim().toUpperCase();
  if (upper.isEmpty) return '—';
  if (upper.contains('REDEMP') || upper.contains('CLAIM')) {
    return 'Gift Redemption';
  }
  if (upper.contains('FULL')) return 'Full Series';
  if (upper.contains('GIFT')) return 'Gift';
  if (upper.contains('EPISODE') ||
      upper.contains('PART') ||
      upper.contains('SINGLE') ||
      upper.contains('DIRECT')) {
    return 'Single Episode';
  }
  return raw
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');
}

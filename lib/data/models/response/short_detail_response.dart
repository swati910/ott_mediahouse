import '../json_numbers.dart';
import '../../../domain/entities/content.dart';

class ShortDetailResponse {
  String? message;
  ShortDetailModel? data;
  bool? success;

  ShortDetailResponse({
    this.message,
    this.data,
    this.success,
  });

  factory ShortDetailResponse.fromJson(Map<String, dynamic> json) =>
      ShortDetailResponse(
        message: json["message"],
        data: json["data"] == null
            ? null
            : ShortDetailModel.fromJson(json["data"]),
        success: json["success"],
      );

  Map<String, dynamic> toJson() => {
        "message": message,
        "data": data?.toJson(),
        "success": success,
      };
}

class ShortDetailModel {
  int? id;
  String? title;
  String? description;
  String? poster;
  int? totalParts;

  /// Price per episode; may be a decimal (e.g. 1.5).
  num? coinsPerPart;
  String? creatorName;
  int? viewCount;
  int? likeCount;
  bool? isTrending;
  String? category;
  String? rentlDuration;
  List<LanguageList>? languageList;
  List<dynamic>? tags;
  List<ShortPartModel>? parts;
  bool? trending;

  /// Optional fields of the Short Master record. Parsed only when the API
  /// returns them, so an edit can send them back unchanged (never defaulted).
  List<String>? crewList;

  /// Cast names saved on the series itself (null when not returned).
  List<String>? castList;
  String? approvalStatus;
  String? approvedDateTime;
  String? uploadDateTime;
  int? mediaHouseId;

  /// A date-time from the API as an ISO-8601 string the Update API parses,
  /// whatever form it came in (ISO / "yyyy-MM-dd HH:mm:ss" string, Jackson
  /// `[y, M, d, h, m, s, nanos]` array, or epoch milliseconds). Null when it
  /// is missing or unreadable, so it is left out instead of sent back broken.
  static String? isoDateTime(dynamic value) {
    if (value == null) return null;
    if (value is List) {
      if (value.length < 3 || value.any((e) => e is! int)) return null;
      final v = value.cast<int>();
      int at(int i) => i < v.length ? v[i] : 0;
      return DateTime(at(0), at(1), at(2), at(3), at(4), at(5), 0,
              v.length > 6 ? v[6] ~/ 1000 : 0)
          .toIso8601String();
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
          .toIso8601String();
    }
    final text = value.toString().trim();
    if (text.isEmpty) return null;
    final iso = RegExp(r'^\d{4}-\d{2}-\d{2} \d').hasMatch(text)
        ? text.replaceFirst(' ', 'T')
        : text;
    return DateTime.tryParse(iso) == null ? null : iso;
  }

  /// Trending flag whichever key the API uses (`isTrending` or `trending`).
  bool get trendingFlag => isTrending ?? trending ?? false;

  ShortDetailModel({
    this.id,
    this.title,
    this.description,
    this.poster,
    this.totalParts,
    this.coinsPerPart,
    this.creatorName,
    this.viewCount,
    this.likeCount,
    this.isTrending,
    this.category,
    this.rentlDuration,
    this.languageList,
    this.tags,
    this.parts,
    this.trending,
    this.crewList,
    this.castList,
    this.approvalStatus,
    this.approvedDateTime,
    this.uploadDateTime,
    this.mediaHouseId,
  });

  factory ShortDetailModel.fromJson(Map<String, dynamic> json) =>
      ShortDetailModel(
        id: jsonInt(json["id"]),
        title: json["title"],
        description: json["description"],
        poster: json["poster"],
        totalParts: jsonInt(json["totalParts"]),
        coinsPerPart: jsonNum(json["coinsPerPart"]),
        creatorName: json["creatorName"],
        viewCount: jsonInt(json["viewCount"]),
        likeCount: jsonInt(json["likeCount"]),
        isTrending: json["isTrending"],
        category: json["category"],
        rentlDuration: json["rentlDuration"],
        languageList: json["languageList"] == null
            ? []
            : List<LanguageList>.from(
                json["languageList"]!.map((x) => LanguageList.fromJson(x)),
              ),
        tags: json["tags"] == null
            ? []
            : List<dynamic>.from(json["tags"]!.map((x) => x)),
        parts: json["parts"] == null
            ? []
            : List<ShortPartModel>.from(
                json["parts"]!.map((x) => ShortPartModel.fromJson(x))),
        trending: json["trending"],
        crewList: json["crewList"] is List
            ? [
                for (final x in json["crewList"] as List)
                  if (x != null && '$x'.trim().isNotEmpty) '$x'.trim()
              ]
            : null,
        castList: json["castList"] is List
        ? [
            for (final x in json["castList"] as List)
              if (x != null && '$x'.trim().isNotEmpty) '$x'.trim()
          ]
        : null,
    approvalStatus: json["approvalStatus"]?.toString(),
        approvedDateTime: isoDateTime(json["approvedDateTime"]),
        uploadDateTime: isoDateTime(json["uploadDateTime"]),
        mediaHouseId: json["mediaHouseId"] is int
            ? json["mediaHouseId"]
            : int.tryParse('${json["mediaHouseId"] ?? ''}'),
      );

  Map<String, dynamic> toJson() => {
        "id": id,
        "title": title,
        "description": description,
        "poster": poster,
        "totalParts": totalParts,
        "coinsPerPart": coinsPerPart,
        "creatorName": creatorName,
        "viewCount": viewCount,
        "likeCount": likeCount,
        "isTrending": isTrending,
        "category": category,
        "rentlDuration": rentlDuration,
        "languageList": languageList == null
            ? []
            : List<dynamic>.from(languageList!.map((x) => x.toJson())),
        "tags": tags == null ? [] : List<dynamic>.from(tags!.map((x) => x)),
        "parts": parts == null
            ? []
            : List<dynamic>.from(parts!.map((x) => x.toJson())),
        "trending": trending,
      };
}

class ShortPartModel {
  String? partId;
  int? partNumber;
  String? title;
  /// Price of this part in coins; may be a decimal (e.g. 0.1).
  num? coins;
  bool? isLocked;
  bool? isPurchased;
  String? videoUrl;
  String? thumbnail;
  int? durationSec;
  int? views;
  int? likes;
  String? nextPartId;
  bool? autoPlayNext;
  bool? isFreePreview;
  bool? isLiked;
  bool? freePreview;
  bool? purchased;
  bool? liked;
  bool? locked;

  /// Fields only the full part record (GET /api/short-parts/{id}) carries;
  /// null when not loaded.
  String? description;
  String? audioFileUrl;
  String? subtitleFileUrl;
  int? shortId;

  /// Free-preview flag whichever key the API uses.
  bool get freePreviewFlag => isFreePreview ?? freePreview ?? false;

  ShortPartModel({
    this.partId,
    this.partNumber,
    this.title,
    this.coins,
    this.isLocked,
    this.isPurchased,
    this.videoUrl,
    this.thumbnail,
    this.durationSec,
    this.views,
    this.likes,
    this.nextPartId,
    this.autoPlayNext,
    this.isFreePreview,
    this.isLiked,
    this.freePreview,
    this.purchased,
    this.liked,
    this.locked,
    this.description,
    this.audioFileUrl,
    this.subtitleFileUrl,
    this.shortId,
  });

  factory ShortPartModel.fromJson(Map<String, dynamic> json) => ShortPartModel(
        // Tolerate numeric or string IDs/numbers from the API; the full part
        // record (GET /api/short-parts/{id}) names its ID `id`.
        partId: (json["partId"] ?? json["id"])?.toString(),
        partNumber: json["partNumber"] is int
            ? json["partNumber"]
            : int.tryParse('${json["partNumber"] ?? ''}'),
        title: json["title"],
        coins: jsonNum(json["coins"]),
        isLocked: json["isLocked"],
        isPurchased: json["isPurchased"],
        videoUrl: json["videoUrl"],
        thumbnail: json["thumbnail"],
        durationSec: jsonInt(json["durationSec"]),
        views: jsonInt(json["views"]),
        likes: jsonInt(json["likes"]),
        nextPartId: json["nextPartId"],
        autoPlayNext: json["autoPlayNext"],
        isFreePreview: json["isFreePreview"],
        isLiked: json["isLiked"],
        freePreview: json["freePreview"],
        purchased: json["purchased"],
        liked: json["liked"],
        locked: json["locked"],
        description: json["description"]?.toString(),
        audioFileUrl: json["audioFileUrl"]?.toString(),
        subtitleFileUrl: json["subtitleFileUrl"]?.toString(),
        shortId: json["shortId"] is int
            ? json["shortId"]
            : int.tryParse('${json["shortId"] ?? ''}'),
      );

  Map<String, dynamic> toJson() => {
        "partId": partId,
        "partNumber": partNumber,
        "title": title,
        "coins": coins,
        "isLocked": isLocked,
        "isPurchased": isPurchased,
        "videoUrl": videoUrl,
        "thumbnail": thumbnail,
        "durationSec": durationSec,
        "views": views,
        "likes": likes,
        "nextPartId": nextPartId,
        "autoPlayNext": autoPlayNext,
        "isFreePreview": isFreePreview,
        "isLiked": isLiked,
        "freePreview": freePreview,
        "purchased": purchased,
        "liked": liked,
        "locked": locked,
      };
}

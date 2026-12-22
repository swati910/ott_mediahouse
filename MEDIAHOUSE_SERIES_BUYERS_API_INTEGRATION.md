# MediaHouse Series Content Purchase Buyers — Backend API Integration & Specification

> **Status:** Backend specification & integration contract (**NOT yet implemented in backend**).  
> The Filmytell OTT Spring Boot backend source repository is not present in `/Users/swatinavale/workspace/OTT/` (only the Flutter client portals and the separate `FilmytellHelpSupportBackend` service are present). Live Swagger (`http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott/v2/api-docs`, checked on 2026-12-22) does **not** currently expose any `/api/media-house/content-purchases/**` endpoints.

**Scope:** Regular Web Series (`SERIES`), Seasons (`SEASON`), and Episodes (`EPISODE`).  
**Excluded:** `MINI_SERIES`, `SHORTS`, Short Master, and Short Parts (already served by `mini-series-media-house-analytics-controller`).

---

## 1. Existing Swagger Endpoint Findings (Verified 2026-12-22)

| Existing Endpoint | Tag | Why It Is Insufficient for Series/Season/Episode Buyers |
| --- | --- | --- |
| `GET /api/contentList/getUsersByContentId` | `content-list-controler` | Keyed only by `contentId` (`ContentList` ID). No `contentType`, `seasonId`, `episodeId`, `purchaseType`, `paymentStatus`, or grouped unique-buyer summary. Never pass a `seriesId`, `seasonId`, or `episodeId` here. |
| `GET /ott/series/{seriesId}/analytics/summary` | `series-analytics-controller` | Untyped `Map<String, Object>` summary; no buyer list. |
| `GET /ott/series/{seriesId}/season/{seasonId}/analytics` | `series-analytics-controller` | Untyped `Map<String, Object>` summary; no buyer list. |
| `GET /ott/series/{seriesId}/episode/{episodeId}/analytics` | `series-analytics-controller` | Untyped `Map<String, Object>` summary; no buyer list. |
| `GET /api/userSeries/{seriesId}/user-details?userId={id}` | `user-series-purchase-controller` | Single-user viewer entitlement check (User app); not a Production House transaction/buyer report. |
| `PUT /series/purchase/season` / `PUT /series/purchase/episode` | `series-controller` | Purchase mutations only. |

**Reference pattern already live for Mini Series:** `mini-series-media-house-analytics-controller` (`/api/media-house/mini-series/{miniSeriesId}/...`) follows the exact owner-authorized Production House pattern required here.

---

## 2. Common Requirements (All 4 APIs)

- **Base URL:** `http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott`
- **Authentication:** Mandatory `Authorization: Bearer <JWT>`.
- **Authorization & ID Validation:**
  - Derive the authenticated Production House / MediaHouse ID from the JWT (never trust client-supplied `mediaHouseId`).
  - Verify `seriesId` belongs to the logged-in MediaHouse (`403` if owned by another house, `404` if not found).
  - Verify `seasonId` belongs to `seriesId` (`400` or `404` if mismatched).
  - Verify `episodeId` belongs to `seasonId` (and `seriesId`) (`400` or `404` if mismatched).
- **Privacy:** Return only authorized masked/display fields (`userId`, `displayName`, `profileImage`, location). Never expose passwords, tokens, full phone/email (unless explicitly authorized by existing policy), or payment instrument secrets.
- **Numbers & Dates:**
  - Use `BigDecimal` (scale 4) serialized as JSON numbers for all monetary values (`250.0000`, `25.5000`, `0.1000`).
  - Missing/unavailable fields must be `null` (never invented `0`).
  - Date filter format: `yyyy-MM-dd` using **IST (`+05:30`)** inclusive boundaries (`startDate 00:00:00+05:30` to `endDate 23:59:59.999+05:30`).
  - Response timestamps: ISO-8601 with offset (e.g. `2026-12-15T10:30:00+05:30`).
- **Delete Purchase History Compatibility:** Soft-hidden/deleted rows from a customer's personal purchase history API **MUST remain included** in all 4 MediaHouse endpoints, revenue reports, settlements, and reconciliation.
- **Empty valid content:** Return HTTP `200` with empty list and `0` / `0.0000` totals (never `404`).
- **Error HTTP Status Codes:** `400` (invalid params/mismatched IDs), `401` (missing/expired JWT), `403` (unauthorized MediaHouse), `404` (series/season/episode not found), `500` (unexpected server error).

Standard Error Envelope:
```json
{
  "success": false,
  "message": "The selected season does not belong to this series.",
  "statusCode": 400,
  "data": null
}
```

---

## 3. API 1 — Common Content Purchase Buyers List

**Endpoint:** `GET /api/media-house/content-purchases/buyers`

### Query Parameters

| Parameter | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `contentType` | `string` | Yes | — | `SERIES`, `SEASON`, or `EPISODE` |
| `seriesId` | `long` | Yes | — | Database ID of the regular Series |
| `seasonId` | `long` | Conditional | — | Required for `SEASON` and `EPISODE` |
| `episodeId` | `long` | Conditional | — | Required for `EPISODE` |
| `purchaseType` | `string` | No | `ALL` | `ALL`, `FULL_SERIES`, `SEASON`, `EPISODE`, `GIFT` |
| `includeInheritedAccess` | `boolean` | No | `false` | For `SEASON`/`EPISODE`: include inherited full-series/season access separately without counting it as a direct purchase |
| `keyword` | `string` | No | — | Search buyer display name / transaction reference |
| `startDate` | `string` | No | — | `yyyy-MM-dd` (IST start of day, inclusive) |
| `endDate` | `string` | No | — | `yyyy-MM-dd` (IST end of day, inclusive) |
| `country` | `string` | No | — | Location filter |
| `state` | `string` | No | — | Location filter |
| `district` | `string` | No | — | Location filter |
| `taluka` | `string` | No | — | Location filter |
| `city` | `string` | No | — | Location filter |
| `pincode` | `string` | No | — | Location filter |
| `gender` | `string` | No | — | Demographic filter |
| `paymentStatus` | `string` | No | — | e.g. `SUCCESS`, `PENDING`, `FAILED` |
| `page` | `int` | No | `0` | 0-indexed page (applied **after** grouping unique buyers) |
| `size` | `int` | No | `20` | Page size (recommended max `200`) |

### Sample cURL Requests
```bash
# Series Buyers
curl -H "Authorization: Bearer <TOKEN>" \
  "http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott/api/media-house/content-purchases/buyers?contentType=SERIES&seriesId=10&page=0&size=20"

# Season Buyers
curl -H "Authorization: Bearer <TOKEN>" \
  "http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott/api/media-house/content-purchases/buyers?contentType=SEASON&seriesId=10&seasonId=25&page=0&size=20"

# Episode Buyers
curl -H "Authorization: Bearer <TOKEN>" \
  "http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott/api/media-house/content-purchases/buyers?contentType=EPISODE&seriesId=10&seasonId=25&episodeId=105&page=0&size=20"
```

### Sample JSON Response (`200 OK`)
```json
{
  "success": true,
  "message": "Content buyers fetched successfully.",
  "statusCode": 200,
  "data": {
    "seriesId": 10,
    "seriesTitle": "Example Web Series",
    "seasonId": null,
    "seasonNumber": null,
    "seasonTitle": null,
    "episodeId": null,
    "episodeNumber": null,
    "episodeTitle": null,
    "contentType": "SERIES",
    "totalUniqueBuyers": 2,
    "totalTransactions": 3,
    "totalPurchaseAmount": 250.0000,
    "buyers": [
      {
        "userId": 101,
        "displayName": "Rahul K.",
        "profileImage": null,
        "city": "Pune",
        "state": "Maharashtra",
        "country": "India",
        "fullSeriesPurchased": true,
        "directSeasonPurchased": false,
        "directEpisodePurchased": false,
        "accessSource": "DIRECT",
        "purchaseTypes": ["FULL_SERIES"],
        "totalSeasonsPurchased": 0,
        "totalEpisodesPurchased": 0,
        "purchasedSeasonNumbers": [],
        "purchasedEpisodes": [],
        "totalTransactions": 1,
        "totalAmountPaid": 200.0000,
        "paymentStatus": "SUCCESS",
        "expiryDate": "2026-12-22T10:30:00+05:30",
        "firstPurchaseDate": "2026-12-15T10:30:00+05:30",
        "lastPurchaseDate": "2026-12-15T10:30:00+05:30"
      },
      {
        "userId": 102,
        "displayName": "Priya S.",
        "profileImage": null,
        "city": "Mumbai",
        "state": "Maharashtra",
        "country": "India",
        "fullSeriesPurchased": false,
        "directSeasonPurchased": false,
        "directEpisodePurchased": true,
        "accessSource": "DIRECT",
        "purchaseTypes": ["EPISODE"],
        "totalSeasonsPurchased": 0,
        "totalEpisodesPurchased": 2,
        "purchasedSeasonNumbers": [],
        "purchasedEpisodes": [
          {
            "seasonId": 25,
            "seasonNumber": 1,
            "episodeIds": [105, 106],
            "episodeNumbers": [1, 2]
          }
        ],
        "totalTransactions": 2,
        "totalAmountPaid": 50.0000,
        "paymentStatus": "SUCCESS",
        "expiryDate": "2026-12-24T10:30:00+05:30",
        "firstPurchaseDate": "2026-12-16T10:30:00+05:30",
        "lastPurchaseDate": "2026-12-17T10:30:00+05:30"
      }
    ],
    "page": 0,
    "size": 20,
    "totalElements": 2,
    "totalPages": 1,
    "hasNext": false,
    "hasPrevious": false
  }
}
```

**Critical pagination rule:** Apply filters first, compute totals across ALL matching records, **group by `userId`**, sort stably by `lastPurchaseDate DESC, userId DESC`, then paginate unique buyers.

---

## 4. API 2 — Content Purchase Summary

**Endpoint:** `GET /api/media-house/content-purchases/summary`

### Query Parameters
- Required: `contentType` (`SERIES` | `SEASON` | `EPISODE`), `seriesId`
- Conditional: `seasonId` (for `SEASON`/`EPISODE`), `episodeId` (for `EPISODE`)
- Optional: `purchaseType`, `startDate`, `endDate`, `country`, `state`, `district`, `taluka`, `city`, `pincode`, `gender`, `paymentStatus`

### Sample cURL
```bash
curl -H "Authorization: Bearer <TOKEN>" \
  "http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott/api/media-house/content-purchases/summary?contentType=SERIES&seriesId=10&startDate=2026-12-01&endDate=2026-12-22"
```

### Sample JSON Response (`200 OK`)
```json
{
  "success": true,
  "message": "Purchase summary fetched successfully.",
  "statusCode": 200,
  "data": {
    "contentType": "SERIES",
    "seriesId": 10,
    "seasonId": null,
    "episodeId": null,
    "totalUniqueBuyers": 20,
    "totalTransactions": 35,
    "fullSeriesPurchases": 5,
    "seasonPurchases": 10,
    "episodePurchases": 18,
    "giftPurchases": 2,
    "totalPurchaseAmount": 1500.0000,
    "fullSeriesPurchaseAmount": 500.0000,
    "seasonPurchaseAmount": 500.0000,
    "episodePurchaseAmount": 450.0000,
    "giftPurchaseAmount": 50.0000,
    "mediaHouseRevenue": 850.0000
  }
}
```

Use stored transaction revenue and existing backend revenue-sharing services — never hardcode percentages.

---

## 5. API 3 — Customer-Wise Purchase Details

**Endpoint:** `GET /api/media-house/content-purchases/buyer-details`

### Query Parameters
- Required: `seriesId`, `userId`
- Optional: `seasonId`, `episodeId`, `purchaseType`, `startDate`, `endDate`, `page` (`0`), `size` (`20`)

### Sample cURL
```bash
curl -H "Authorization: Bearer <TOKEN>" \
  "http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott/api/media-house/content-purchases/buyer-details?seriesId=10&userId=102&page=0&size=20"
```

### Sample JSON Response (`200 OK`)
```json
{
  "success": true,
  "message": "Buyer purchase details fetched successfully.",
  "statusCode": 200,
  "data": {
    "userId": 102,
    "displayName": "Priya S.",
    "seriesId": 10,
    "seriesTitle": "Example Web Series",
    "fullSeriesPurchased": false,
    "totalSeasonsPurchased": 0,
    "totalEpisodesPurchased": 2,
    "totalTransactions": 2,
    "totalAmountPaid": 50.0000,
    "purchases": [
      {
        "purchaseId": 501,
        "transactionId": "TXN501",
        "purchaseType": "EPISODE",
        "seasonId": 25,
        "seasonNumber": 1,
        "episodeId": 105,
        "episodeNumber": 1,
        "episodeTitle": "The Beginning",
        "originalAmount": 25.0000,
        "discountAmount": 0.0000,
        "finalAmount": 25.0000,
        "paymentStatus": "SUCCESS",
        "purchaseDate": "2026-12-16T10:30:00+05:30",
        "expiryDate": "2026-12-23T10:30:00+05:30"
      },
      {
        "purchaseId": 502,
        "transactionId": "TXN502",
        "purchaseType": "EPISODE",
        "seasonId": 25,
        "seasonNumber": 1,
        "episodeId": 106,
        "episodeNumber": 2,
        "episodeTitle": "The Journey",
        "originalAmount": 25.0000,
        "discountAmount": 0.0000,
        "finalAmount": 25.0000,
        "paymentStatus": "SUCCESS",
        "purchaseDate": "2026-12-17T10:30:00+05:30",
        "expiryDate": "2026-12-24T10:30:00+05:30"
      }
    ],
    "page": 0,
    "size": 20,
    "totalElements": 2,
    "totalPages": 1,
    "hasNext": false,
    "hasPrevious": false
  }
}
```

Must return **only** purchases belonging to `(seriesId, userId)` under the authenticated MediaHouse.

---

## 6. API 4 — Season & Episode Purchase Performance

**Endpoint:** `GET /api/media-house/content-purchases/performance`

### Query Parameters
- Required: `seriesId`
- Optional: `seasonId`, `startDate`, `endDate`, `page` (`0`), `size` (`20`)

### Sample cURL
```bash
curl -H "Authorization: Bearer <TOKEN>" \
  "http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott/api/media-house/content-purchases/performance?seriesId=10"
```

### Sample JSON Response (`200 OK`)
```json
{
  "success": true,
  "message": "Series performance fetched successfully.",
  "statusCode": 200,
  "data": {
    "series": {
      "seriesId": 10,
      "seriesTitle": "Example Web Series",
      "totalUniqueBuyers": 20,
      "totalPurchases": 35,
      "fullSeriesPurchases": 5,
      "totalPurchaseAmount": 1500.0000,
      "mediaHouseRevenue": 850.0000
    },
    "seasons": [
      {
        "seasonId": 25,
        "seasonNumber": 1,
        "seasonTitle": "Season 1",
        "totalEpisodes": 10,
        "uniqueBuyers": 12,
        "directSeasonPurchases": 6,
        "directEpisodePurchases": 14,
        "seasonPurchaseAmount": 600.0000,
        "mediaHouseRevenue": 340.0000,
        "episodes": [
          {
            "episodeId": 105,
            "episodeNumber": 1,
            "episodeTitle": "The Beginning",
            "isFree": false,
            "episodePrice": 25.0000,
            "totalViews": 1200,
            "totalLikes": 85,
            "uniqueDirectBuyers": 8,
            "directEpisodePurchases": 9,
            "directPurchaseAmount": 225.0000,
            "mediaHouseRevenue": 127.5000
          }
        ]
      }
    ],
    "page": 0,
    "size": 20,
    "totalElements": 1,
    "totalPages": 1,
    "hasNext": false,
    "hasPrevious": false
  }
}
```

Use batched `GROUP BY` / aggregate queries (no N+1 per-episode queries). Do **not** allocate full-series revenue to seasons or episodes unless an explicit backend allocation rule exists.

---

## 7. Purchase Counting Business Rules (Acceptance Matrix)

| Scenario | Unique Buyers | Full Series | Direct Season | Direct Episode | Paid Transactions | Total Customer Payment |
| --- | :---: | :---: | :---: | :---: | :---: | :---: |
| 1. Full series purchase (3 seasons, 30 eps, ₹300) | 1 | 1 | 0 | 0 | 1 | ₹300.0000 |
| 2. Season 1 purchase (10 eps, ₹100) | 1 | 0 | 1 | 0 | 1 | ₹100.0000 |
| 3. Three individual episodes (₹10 each) | 1 | 0 | 0 | 3 | 3 | ₹30.0000 |
| 4. Ep 1 (₹10) + Ep 2 (₹10) + Season 2 (₹100) | 1 | 0 | 1 | 2 | 3 | ₹120.0000 |
| 5. Same episode rented twice after expiry | 1 | 0 | 0 | 2 | 2 | Sum of both |
| 6. Gift order + gift redemption | 1 (purchaser) | — | — | — | 1 (order only; redemption = 0) | Original payment once |

---

## 8. Recommended Database Indexes & Compatibility Checks

Before adding endpoints, verify in the backend DB schema:
- Separate columns/flags distinguishing `DIRECT` paid transactions vs auto-generated child/entitlement records (`FULL_SERIES`, `SEASON`, `EPISODE`, `GIFT`, `GIFT_REDEMPTION`).
- If legacy rows cannot be distinguished reliably, return `null` with an explicit gap indicator — never guess historical classifications.
- Soft-delete column for user-hidden purchase history (e.g. `hidden_by_user` / `user_deleted_at`) must **never** be filtered out in MediaHouse queries.
- Recommended composite indexes:
  - `(series_id, payment_status, purchase_date)`
  - `(series_id, season_id, purchase_type, payment_status, purchase_date)`
  - `(series_id, episode_id, purchase_type, payment_status, purchase_date)`
  - `(series_id, user_id, purchase_date)`

---

## 9. Testing Checklist (For Backend Implementation)

- [ ] Scenarios 1–6 above (full series, season, episode, mixed, repeated rental, gift order vs redemption)
- [ ] Empty buyer list returns HTTP `200` with empty list and `0`/`0.0000`
- [ ] IST date boundary inclusion (`startDate` and `endDate` full days)
- [ ] Search (`keyword`), location (`country`/`state`/`district`/`taluka`/`city`/`pincode`), `gender`, `purchaseType`, `paymentStatus`
- [ ] Unique-buyer pagination (group **before** paginating)
- [ ] 4-decimal `BigDecimal` amounts (`0.1000`, `0.0100`, `5.4958`)
- [ ] Unauthorized MediaHouse (`403`), missing JWT (`401`), mismatched `seriesId`/`seasonId`/`episodeId` (`400`/`404`)
- [ ] Customer-hidden purchase history still appears in all 4 endpoints & totals
- [ ] Revenue reconciliation matches existing settlement/revenue report totals
- [ ] Swagger DTOs typed explicitly (no untyped `object` responses)

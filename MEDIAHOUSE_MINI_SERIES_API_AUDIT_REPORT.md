# MediaHouse (Production House) Portal – Mini Series API Audit

**Scope:** Mini Series Detail page (Short Master and Short Parts), revenue, purchases, buyers, likes, views and analytics. The Movie Detail page and the Admin Portal Mini Series Detail page were used as references.
**Type:** Read-only analysis. No source code, API, backend or UI was changed. Nothing was committed.
**Date:** 2026-12-18. **Branch analysed:** `feature/media-house-secure-storage` (with its uncommitted working-tree changes).

---

## 0. How this was verified (read first)

| Source | What was used | Limits |
|---|---|---|
| MediaHouse source | `ott_mediahouse/lib` – constants, providers, services, models, pages | – |
| Admin source | `ott_admin/lib` (read only) – Mini Series Detail page, revenue repository, models | – |
| User app source | `ott_user/lib` (read only) – Mini Series purchase and gift models, used to understand the purchase model | – |
| API documentation | Public Swagger 2.0 spec `GET https://filmytell.com/ott/v2/api-docs` (downloaded 2026-12-18: 783 paths, 162 definitions) | **Almost every relevant GET returns an untyped `object`** in Swagger, so response *fields* cannot be confirmed from the docs alone. Parameters, methods and paths are confirmed. |
| Runtime testing | **None in this audit.** There are no Production House test credentials, and purchases or production changes are not allowed. | Only earlier runtime evidence is reused: the **403** on `api/admin/revenue/by-production-house` with a Production House token (see `docs/production_house_revenue_403_backend_fix.md`). |
| Screenshots | The Admin screenshots referred to in the request were **not visible to me** in this session. The Admin fields listed in the request were matched against the Admin source code instead. | – |

Verification labels used below:
- **RUNTIME** – confirmed by runtime testing.
- **DOC** – confirmed in Swagger.
- **FE** – found in frontend source.
- **ADMIN-ONLY** – found in the Admin project only.
- **UNCALLED** – defined but not called.
- **AUTH?** – unable to verify due to authentication.
- **NO-EVIDENCE** – no evidence found in any available source.

"Confirmed missing from backend" is **never** used. The backend source is not in the workspace; the strongest available evidence is the backend's own Swagger.

---

## 1. Key findings (summary)

1. **A Mini Series buyer-list API exists in Swagger but is not integrated anywhere.**
   - Endpoint: `GET api/mini-series/getUsersByMiniSeriesId?miniSeriesId&keyword&startDate&endDate&country&state&district&taluka&city&pincode&gender&page&size` (DOC, controller `content-list-controler`).
   - It mirrors `api/contentList/getUsersByContentId`, which the Movie "Purchased Users" tab already uses, and has the same parameters.
   - No portal calls it: not MediaHouse, Admin, User, Mediator or Promoter.
   - The Admin message *"The backend does not provide a per-user viewer or buyer list for Mini Series"* is therefore **not accurate for buyers**. It is still accurate for **viewers**: there is no per-user viewer list API in Swagger.
   - Its response fields and Production House authorization are **not verified** (AUTH?).
2. **Mini Series revenue on the Admin page comes from two sources:**
   - **Stored totals:** `totalRevenue`, `mediaHouseRevenue` and `AdminRevnue` (sic) on the Short Master record, read by `GET api/shortsMaster/forAdmin/{id}`.
   - **Purchase summary:** `GET api/admin/revenue/by-content/{id}?contentType=SHORTS`.
   - Both are Admin APIs.
3. **The MediaHouse detail API is a different endpoint.** MediaHouse calls `GET api/shortsMaster/{id}?userId={id}`.
   - Its model has **no revenue fields**, so any revenue the API returns is ignored.
   - The create-response fixture in `test/add_mini_series_test.dart:11` shows the Short Master record carries `mediaHouseRevenue`, `totalRevenue` and `AdminRevnue`. Whether `GET api/shortsMaster/{id}` returns them is **unverified**.
   - `AdminRevnue` is Admin-only financial data and must not be shown to Production Houses.
4. **The Revenue Workbook endpoints (`api/admin/revenue/*`) are Admin-only.**
   - `by-production-house` returns **403** for Production House tokens (RUNTIME, earlier evidence).
   - `by-content-type` and `by-content/{id}` are also reported as not working for Production House users. The portal no longer calls `by-content/{id}`.
   - These are the only APIs with Mini Series **direct purchase, gift and transaction** figures.
5. **Movie Detail APIs cannot be assumed to support Mini Series.** Mini Series live in the Short Master table and are identified by Short Master ID. The backend's own comment in `production_house_revenue_service.dart:311` says *"Content IDs are unique only within a type"*.
   - **Keyed only by content ID (no type parameter):**
     - `api/contentList/getUsersByContentId`
     - `api/v1/analytics/production-house/{houseId}/content-revenue`
     - `api/content/{id}`
     - `api/ContentList/getById`

     Calling these with a Short Master ID could return **another content's data**.
   - **Accept a `contentType` parameter:** `api/contentList/graph`. Whether it supports `MINI_SERIES`/`SHORTS` is unverified.
6. **Engagement is already available and displayed:**
   - Mini Series `viewCount`/`likeCount`.
   - Episode `views`/`likes`/`coins`/`durationSec`/`isFreePreview`/`thumbnail`.
7. **No API anywhere returns a list of users who liked content** (NO-EVIDENCE). The only like endpoints are user actions: `POST api/shortsMaster/part/{shortPartId}/like` and `/unlike`.
8. **No API returns episode-level revenue or purchase counts** (NO-EVIDENCE).
   - The User app's full-purchase quote has `eligibleParts`, `alreadyOwnedParts` and `partPriceBreakdown`. This shows a full purchase covers only parts not yet owned.
   - A gift claim returns `grantedParts`.
   - How these become **access records vs. paid episode transactions** in the backend is **unknown**. It needs backend confirmation before any episode-wise revenue is shown.
9. **Swagger correction:** `ShortPart.coins` and `ShortMasterRequestDto.coinsPerPart` are now `number` (decimal). The earlier note in the Mini Series decimal fix said `int32`; that is outdated.

---

## 2. Data flow traces (API → Model → Provider/Service → State → UI)

### 2.1 MediaHouse – Mini Series Detail (current)

```
GET api/shortsMaster/{id}?userId={loggedInUserId}        api_constant.dart:790
 → ShortProvider.fetchShortDetail                          shorts_provider.dart:1138 (URL :1147)
 → ShortDetailResponse / ShortDetailModel / ShortPartModel short_detail_response.dart:4, :31, :187
 → provider.shortDetail (ChangeNotifier)
 → ShortMasterPage                                          shorts/components/short_master_page.dart:44-58 (fetch)
     • Stats grid: Episodes Added, Total Views, Total Likes, Coins Per Part, Approval Status   :279-299
     • About section                                        :310
     • Cast & Crew (api/Cast/getByShortId)                  :344
     • Episodes: coins chip, views, likes, duration, free preview   mini_series_detail_widgets.dart:585-594
```

Model fields mapped:
- **ShortDetailModel:** id, title, description, poster, totalParts, coinsPerPart, creatorName, viewCount, likeCount, isTrending/trending, category, rentlDuration, languageList, tags, parts, crewList, castList, approvalStatus, approvedDateTime, uploadDateTime, mediaHouseId.
- **ShortPartModel:** partId, partNumber, title, coins, isLocked, isPurchased, videoUrl, thumbnail, durationSec, views, likes, nextPartId, autoPlayNext, isFreePreview, isLiked, freePreview, purchased, liked, locked, description, audioFileUrl, subtitleFileUrl, shortId.

**Not mapped:** `totalRevenue`, `mediaHouseRevenue` and `AdminRevnue`, if returned. There is no purchase, buyer, gift or transaction data on this page.

### 2.2 Admin – Mini Series Detail (reference)

```
GET api/shortsMaster/forAdmin/{id}                ott_admin api_constant.dart:581-582
 → ShortsProvider.fetchShortDetail (called with userId: 1, which is ignored by this URL)   shortsProvider.dart:204-228
 → ShortMaster / ShortDetailData                  domain/entities/shorts_models.dart:7-39, revenue fields :27-29, parsed :109-111
 → Overview tiles: Views, Likes, Price/Episode, Rental, Total Revenue   short_master_page.dart:742-751
 → "Viewers / Buyers" → ENGAGEMENT (viewCount, likeCount)               :1143-1144
                     → REVENUE (stored): totalRevenue, mediaHouseRevenue, adminRevenue  :1167-1175

GET api/admin/revenue/by-content/{shortId}?contentType=SHORTS   ott_admin short_master_page.dart:108-121 (call :114)
 → RevenueRepository.fetchByContent → RevenueContentRow.figures   revenue_repository.dart:110-126
 → PURCHASES: directPurchasesCount, directPurchaseAmount, giftedCountUnits, giftOrdersCount,
   giftPurchaseAmount, totalPurchaseCountTxs, totalCustomerRevenue            short_master_page.dart:1159-1165
 → Static message "The backend does not provide a per-user viewer or buyer list for Mini Series."  :1180
```

How each Admin screenshot field is sourced:

| Admin field | Source API | Field | Calculated in frontend? |
|---|---|---|---|
| Total Views / Total Likes | `api/shortsMaster/forAdmin/{id}` | `viewCount`, `likeCount` | No |
| Direct Purchases / Direct Amount | `api/admin/revenue/by-content/{id}?contentType=SHORTS` | `directPurchasesCount`, `directPurchaseAmount` | No |
| Gift Units / Gift Orders / Gift Amount | same | `giftedCountUnits`, `giftOrdersCount`, `giftPurchaseAmount` | No |
| Total Transactions / Customer Revenue | same | `totalPurchaseCountTxs`, `totalCustomerRevenue` | No |
| Total Revenue / Production House Revenue / Admin Revenue | `api/shortsMaster/forAdmin/{id}` | `totalRevenue`, `mediaHouseRevenue`, `AdminRevnue` (stored on the record, labelled "Revenue (stored)") | No |
| Episode number/title/thumbnail/free-paid/price/duration/views/likes | `api/shortsMaster/forAdmin/{id}` → `parts[]` | `partNumber`, `title`, `thumbnail`, `isFreePreview`, `coins`, `durationSec`, `views`, `likes` | Duration formatting only |
| Price Per Episode | same | `coinsPerPart` | Formatting only |

No Admin field is static or hardcoded. The only static item is the "no per-user list" message.

### 2.3 MediaHouse – Movie Detail (reference)

`MovieDetailsPage._fetchData` (`movie details page/MovieDetailsPage.dart:166`) loads three calls in parallel. The tabs are defined at `:506-530`.

| Tab / feature | API (method) | Params | Model | Provider / service (file:line) | MINI_SERIES? |
|---|---|---|---|---|---|
| Details | `GET api/ContentList/getById?id=` | id | `Content` (`domain/entities/content.dart`) | `VideoProvider.getContentById` (`videoProvider.dart:3898`) | **No** – ContentList IDs only |
| Cast | `GET api/Cast/getByContentId?contentId=` | contentId | Cast | `VideoProvider.fetchCastByContentId` | Mini Series uses `getByShortId` instead |
| User Reviews / rating | `GET api/content/{id}` | id | `RatingReviewItem` (`data.reviewRating.reviews`, `ratingAvg`) | `VideoProvider.fetchRatingReviewByContentId` (`:4483`) | Not needed (no rating for Mini Series) |
| Revenue graph (Overview) | `GET api/contentList/graph` | contentListId, startDate, endDate, isYear/isMonth/isWeek, **contentType**, country/state/district/city (taluka is sent by the frontend but is **not** in Swagger) | `GraphResponse`/`GraphData{label, value:double}` | `VideoProvider.contentRevenueGraph` (`:4215`), `fetchContentMetricGraphData` (`:4418`); UI `component/movieRevenueGraph.dart:119,:132` sends `contentType: widget.contentId.type` | **Unverified** – has a contentType param, but whether it accepts a Short Master ID with `MINI_SERIES`/`SHORTS` is unknown |
| Revenue Breakdown | `GET api/v1/analytics/production-house/{houseId}/content-revenue?contentId` (+`fromDate`/`toDate` per Swagger; the tab also sends `startDate`/`endDate`, which are not in Swagger) | houseId (session), contentId | `ContentRevenueBreakdownData`: contentId, contentName, contentType, totalPurchases, totalViews, customerPayment, gst, gatewayFee, netRevenue, productionGross, tds, payoutFee, finalNetRevenue, platformRevenue, promoterRevenue (all `double?`) | `VideoProvider.fetchContentRevenueBreakdown` (`:4542`); `MovieRevenueAnalyticsService.fetchRevenue` (`core/analytics/movie_revenue_analytics_service.dart:89`) | **Unverified / risky** – no contentType param; the ID is ambiguous across types |
| Transactions | `GET api/v2/user/movie-transactions-by-media-house/{mediaHouseId}` | startDate, endDate (no content filter, no paging) | `ContentTransaction` / `MovieTransaction`: transactionId, movieId, movieTitle, customerPayment, baseAmount, gstAmount, gatewayFee, netRevenue, mediaHouseRevenueShare, adminRevenueShare | `ContentTransactionsService.fetchForContent` (`core/content/content_transactions_service.dart:45`), filtered on the client by contentId (`:89`); UI `MovieSalesTable.dart:107` | **Unknown** – the record has no contentType, purchase type or gift flag, so Mini Series rows (if any) cannot be told apart from Movie rows with the same ID |
| Purchased Users | `GET api/contentList/getUsersByContentId` | contentId, startDate, endDate, state, city, page, size (Swagger also: keyword, country, district, taluka, pincode, gender) | `PurchasedUserItem`: id, userId, userName, email, mobileNumber, amountPaid, purchaseDate, state, city, country, paymentStatus, transactionId | `VideoProvider.fetchPurchasedUsers` (`:4602`); UI `component/purchased_users_tab.dart` | **No** – the Mini Series twin is `api/mini-series/getUsersByMiniSeriesId` |
| Purchase & Gift Activity | Admin `GET api/admin/movies/{movieId}/{kind}` (page, size, search, purchaserId, status, fromDate, toDate) | – | `DirectPurchaseRecord`, `GiftPurchaseBatch` (`data/models/response/movie_purchase_activity.dart`) | `MoviePurchaseActivityService` – **all endpoints deliberately `null`** (`core/analytics/movie_purchase_activity_service.dart:23-34`) | Admin-only; no Production House version exists for Movie or Mini Series |
| Audience Analytics | none (admin `/ott/admin/analytics/*` must not be called) | – | – | `VideoProvider.fetchAudienceAnalytics` is a no-op (`:4671`) | No |
| Views chart (per content) | `GET api/viewCountChartByContentId` (DOC) | contentId, startDate, endDate, isYear/isMonth/isWeek | untyped | **Not integrated** in any portal | Unverified |
| Likes | none (movie likes not shown) | – | – | – | – |

---

## SECTION A — Feature comparison

| Feature | Movie Details (MediaHouse) | Mini Series (Admin) | Mini Series (MediaHouse) | API available | Integration status | Required action |
|---|---|---|---|---|---|---|
| Overview (title, poster, category, languages, rental, creator, status, dates) | Yes | Yes | Yes | `api/shortsMaster/{id}?userId` (FE) | Integrated, displayed | None |
| Price per episode (decimal) | n/a (movie price) | Yes | Yes (`coinsPerPart`, decimal-safe) | same | Integrated | None |
| Total Views (master) | Yes (`views`) | Yes | Yes | same, `viewCount` | Integrated, displayed | None |
| Total Likes (master) | No | Yes | Yes | same, `likeCount` | Integrated, displayed | None |
| Episode list (number, title, thumbnail, free/paid, price, duration, views, likes) | n/a | Yes | Yes | same, `parts[]` | Integrated, displayed | None |
| Stored Total Revenue / PH Revenue | Revenue Breakdown tab | Yes (forAdmin) | **No** | Possibly in `api/shortsMaster/{id}` response (unverified); certainly in forAdmin (Admin-only) | Not mapped | Backend to confirm the field is returned to the Production House; then frontend mapping |
| Admin Revenue | No (Production House must not see it) | Yes | No | forAdmin | – | **Do not expose** to Production House |
| Direct purchases count / amount | Via breakdown `totalPurchases` | Yes | **No** | Only `api/admin/revenue/by-content/{id}` (Admin-only; failing for Production House) | Not available to Production House | Backend: Production House-authorized access (Req. R1) |
| Gift units / orders / amount | Admin-only report | Yes | **No** | Same Admin-only workbook | Not available | Backend (R1, R5) |
| Total transactions / customer revenue | Breakdown `customerPayment` | Yes | **No** | Admin workbook; `v1/content-revenue` (Mini Series support unverified) | Not available | Backend (R1) |
| GST / gateway / TDS / payout / PH net | Breakdown tab | No | **No** | `v1/content-revenue` (Movie); workbook figures | Not available for Mini Series | Backend (R1) |
| Revenue chart | Yes (`contentList/graph`) | No | **No** | `contentList/graph` (contentType param), `settelmentGraph/mediaHouseRevenueByContentId`, `revenue/daily` – all unverified for Mini Series | Not integrated | Backend confirmation (R4) |
| Views chart | No | No | No | `viewCountChartByContentId` (DOC) – unverified for Mini Series | Not integrated | Backend confirmation (R7) |
| Buyers list | Yes (`getUsersByContentId`) | **No** (message says not provided) | **No** | **`api/mini-series/getUsersByMiniSeriesId` (DOC)** | Exists, not integrated anywhere | Backend: confirm Production House authorization and fields (R3); then frontend integration |
| Purchase history (full vs episode) | Transactions tab (movie) | No | No | NO-EVIDENCE for a type-aware list | – | Backend (R3) |
| Gift purchase history | Admin-only | Gift totals only | No | NO-EVIDENCE (Production House) | – | Backend (R5) |
| Episode-wise purchases / revenue | n/a | No | No | NO-EVIDENCE | – | Backend (R2) |
| Liked users list | No | No | No | NO-EVIDENCE | – | Backend, low priority (R6) |
| Viewers list | No | No (message) | No | NO-EVIDENCE | – | Not proposed (privacy, not requested) |
| Settlement for this Mini Series | n/a | No | No | `api/settlements/media-house/{id}` rows carry `contentType` (FE model) – per-series filter unverified | Integrated on Settlement page, not per series | Backend confirmation (R8) |
| Cast & Crew | Yes | Yes | Yes | `api/Cast/getByShortId` | Integrated | None |
| Rating & Reviews | Yes | No | No | – | – | **Not required** for Mini Series |

---

## SECTION B — Existing and working APIs (integrated in MediaHouse, relevant to Mini Series)

"Working" here means integrated and passing the project's mocked tests. **None was runtime-tested in this audit** (no credentials).

| Sr. | Feature | API endpoint | Method | Parameters | Response fields used | Current usage | Verification status |
|---|---|---|---|---|---|---|---|
| 1 | Mini Series detail + episodes | `api/shortsMaster/{id}` | GET | id (path), userId (query, required) | see §2.1 | `shorts_provider.dart:1147` → Mini Series Detail page | DOC (params) + FE; response untyped in Swagger; NOT runtime-verified |
| 2 | Mini Series list (views/likes per series) | `api/v2/shorts/by-media-house/{mediaHouseId}` | GET | keyword, page, size | `miniSeries[]` → `ShortModel` (id, title, totalParts, coinsPerPart, viewCount, likeCount, …), totalItems, totalPages, hasNext | `shorts_provider.dart:524`; `mini_series_analytics.dart:75` (Analytics totals) | DOC + FE |
| 3 | Mini Series list (fallback) | `api/shortsMaster/by-mediahouse/{mediaHouseId}` | GET | keyword, page, size | same | `shorts_provider.dart:533`; `mini_series_analytics.dart:81` | DOC + FE |
| 4 | Single episode | `api/short-parts/{id}` | GET | id | `ShortPartModel` | `shorts_provider.dart:1374` (Edit Episode) | DOC + FE |
| 5 | Cast & Crew | `api/Cast/getByShortId` | GET | shortId | Cast list | `shorts_provider.dart:1401` | DOC + FE |
| 6 | House revenue graph (can be filtered by type) | `api/transactionDashboard/mediaHouse/graph` | GET | mediaHouseId, startDate, endDate, isYear/isMonth/isWeek, contentType, location | `GraphData{label,value}` | `mediaHouseProvider.dart:1466` (Dashboard) | DOC + FE; whether `contentType=MINI_SERIES` returns Mini Series revenue is unverified |
| 7 | House views graph (can be filtered by type) | `api/viewCountChartByMediaHouseId` | GET | mediahouseId, dates, isYear/isMonth/isWeek, contentType, location | `GraphData` | `mediaHouseProvider.dart:1396` | DOC + FE; Mini Series filter unverified |
| 8 | Top revenue content (by type) | `api/mediaHouseLineCharts/top-revenue-content-by-media-house` | GET | mediaHouseId, dates, flags, contentType, location | chart rows | `graphProvider.dart:246` | DOC + FE; Mini Series filter unverified |
| 9 | Settlements list | `api/settlements/media-house/{mediaHouseId}` | GET | page, size | rows incl. `contentType`, grossRevenue, netRevenue, mediaHouseCommission, tds, finalPayableAmount, settlementStatus | `data/services/settlement_service.dart:36` | DOC + FE; no content filter |
| 10 | Weekly settlement report | `api/media-house/weekly-settlement-report/{mediaHouseId}` | GET | settlementBatchReference | report sections | `settlement_service.dart:90` | DOC + FE |
| 11 | Wallet transactions | `api/production-house-wallet/{productionHouseId}/transactions` | GET | page, size, search, transactionType, status, entryType, fromDate, toDate, minAmount, maxAmount, settlementId | typed in Swagger (`ProductionHouseWalletTransactionResponseDto`) | `wallet_service.dart:63` | DOC (typed) + FE; not per content |

---

## SECTION C — Existing but not integrated APIs

| Sr. | Feature | Existing API | Available in | MediaHouse access | Integration required |
|---|---|---|---|---|---|
| 1 | **Mini Series buyers list** | `GET api/mini-series/getUsersByMiniSeriesId` (miniSeriesId, keyword, startDate, endDate, country, state, district, taluka, city, pincode, gender, page=0, size=20) | Swagger only (no portal uses it) | AUTH? – not verified; ownership check unknown | Yes, after the backend confirms Production House authorization, ownership scoping and response fields (R3) |
| 2 | Per-content revenue graph (Production House share) | `GET api/settelmentGraph/mediaHouseRevenueByContentId` (contentId, startDate, endDate, isYear/isMonth/isWeek) | Swagger only | AUTH?; no contentType param → Mini Series ID ambiguity | Only if the backend confirms Mini Series support (R4) |
| 3 | Per-content views graph | `GET api/viewCountChartByContentId` (contentId, dates, flags) | Swagger only | AUTH?; no contentType param | Only if the backend confirms Mini Series support (R7) |
| 4 | Daily revenue per content | `GET api/revenue/daily?contentId` (`user-content-controller`) | Swagger only | AUTH?; response untyped; no contentType | Backend to describe; possibly not intended for Production House |
| 5 | Content graph (duplicate) | `GET api/transactionDashboard/contentList/graph` | Swagger only | Same contract as `api/contentList/graph` | Not needed (duplicate) |
| 6 | Episodes by series | `GET api/short-parts/by-short/{shortId}` | Swagger only | AUTH? | Not needed – `api/shortsMaster/{id}` already returns `parts[]` |
| 7 | Vertical-player episode list | `GET api/v2/mini-series/{id}/episodes` (typed: episodes[].views, likes, coins, durationSec, freePreview …) | Swagger (User app) | Caller-scoped, **approved series only** | Not suitable for Production House (pending/rejected series excluded; caller access fields) |
| 8 | Gift price/limits | `GET api/mini-series/{id}/gift-details` (typed) | User app | Customer API | Not a revenue API – not recommended |
| 9 | Caller's gift history | `GET api/mini-series/gift/history` (typed) | User app | Caller-scoped (purchaser) | Not usable for Production House reporting |
| 10 | Caller's full-purchase quote/status | `GET api/mini-series/{id}/full-purchase-details`, `/purchase-status` | User app | Caller-scoped | Not usable for Production House reporting |

---

## SECTION D — Integrated but not displayed

| Sr. | Feature | API endpoint | Available response field | UI issue | Root cause | File path | Line |
|---|---|---|---|---|---|---|---|
| 1 | Mini Series stored revenue (total / Production House) | `GET api/shortsMaster/{id}?userId` | `totalRevenue`, `mediaHouseRevenue` (present on the Short Master record per the create-response fixture `test/add_mini_series_test.dart:11`; **not confirmed in the GET response**) | Not shown | `ShortDetailModel` has no such fields, so they are dropped while parsing | `lib/data/models/response/short_detail_response.dart` | 31-60 (fields), 116 (fromJson) |
| 2 | Same, list level | `GET api/v2/shorts/by-media-house/{id}` | same (unconfirmed) | Not shown | `ShortModel` has no revenue fields | `lib/data/models/shorts.dart` | 75-95 |
| 3 | Mini Series purchase count on Analytics | `GET api/v2/shorts/by-media-house/{id}` | none – list has no purchase field | Analytics shows "Not available" | Backend list has no purchase count; the service reads guessed keys | `lib/app/core/analytics/mini_series_analytics.dart` | 45-66 |
| 4 | `ShortPartModel.isPurchased`/`isLocked` | `GET api/shortsMaster/{id}?userId` | caller-specific flags (for the Production House user) | Not shown (correct) | These describe the *caller's* access, not sales – not usable as purchase counts | `short_detail_response.dart` | 193-207 |

`AdminRevnue` is deliberately excluded. It is Admin-only financial data.

---

## SECTION E — Partially integrated APIs

| Sr. | Feature | API endpoint | Available data | Missing data | Required changes |
|---|---|---|---|---|---|
| 1 | Revenue graph per content | `GET api/contentList/graph` | label/value series for Movies; `contentType` param exists | Confirmation that a Short Master ID with `contentType=MINI_SERIES` (or `SHORTS`) is accepted and returns Mini Series revenue; whether `value` is customer or Production House revenue | Backend confirmation (R4); frontend can then reuse `MovieRevenueGraph` |
| 2 | Content revenue breakdown | `GET api/v1/analytics/production-house/{houseId}/content-revenue` | Production House-scoped breakdown (customer payment → GST → gateway → net → Production House gross → TDS → payout → final) for ContentList items | No `contentType` param → a Short Master ID may collide with a ContentList ID; no direct/gift split | Backend enhancement: add a content-type discriminator / Mini Series support (R1) |
| 3 | Content transactions | `GET api/v2/user/movie-transactions-by-media-house/{id}` | movieId, movieTitle, amounts, shares | contentType, purchase type (full/episode), episode/part ID, gift flag, buyer masked ID, paging; it is unknown whether Mini Series purchases are included | Backend confirmation/enhancement (R3) |
| 4 | House-level graphs with `contentType` | `transactionDashboard/mediaHouse/graph`, `viewCountChartByMediaHouseId`, `top-revenue-content-by-media-house` | House totals, filterable by type | Per-series filter; confirmation that Mini Series is a supported type value | Backend confirmation of accepted `contentType` values |
| 5 | Production House revenue page (workbook) | `api/admin/revenue/by-production-house`, `by-content-type` | Full workbook figures incl. direct/gift/transactions/Production House final | Production House authorization (403) | Backend fix already specified in `docs/production_house_revenue_403_backend_fix.md` |

---

## SECTION F — Admin-only APIs

| Sr. | Feature | Admin API | MediaHouse equivalent | Permission status | Backend action required |
|---|---|---|---|---|---|
| 1 | Mini Series detail incl. stored revenue | `GET api/shortsMaster/forAdmin/{id}` | `GET api/shortsMaster/{id}?userId` (no revenue mapped) | Admin path; defined in MediaHouse `api_constant.dart:746` but **not called** (correct) | Confirm whether `api/shortsMaster/{id}` returns `totalRevenue`/`mediaHouseRevenue` to the owning Production House, and never `AdminRevnue` |
| 2 | Mini Series purchase summary | `GET api/admin/revenue/by-content/{id}?contentType=SHORTS` | none working | Reported not working for Production House | Production House-authorized, ownership-scoped access (R1) |
| 3 | Revenue by content type | `GET api/admin/revenue/by-content-type` | Called by Revenue Management | Reported 403 for Production House | Same fix (R1 / 403 doc) |
| 4 | Revenue by production house | `GET api/admin/revenue/by-production-house` | Called by Revenue Management | **403 (RUNTIME, earlier)** | Same fix |
| 5 | House-scoped content revenue | `GET api/admin/revenue/production-house/{houseId}/by-content/{contentId}` | none | Admin path (Swagger) | Candidate to expose to the owning Production House (R1) |
| 6 | Movie purchase / gift / claim reports | `GET api/admin/movies/{movieId}/{kind}` | none (intentionally unwired) | Admin path | Mini Series equivalent required for R3/R5 if per-order history is wanted |
| 7 | Transaction settlement report | `GET api/admin/transaction-settlement-report[/{transactionId}]` | MediaHouse calls `/{transactionId}` (`settlement_service.dart:185`) | Swagger: **"Requires admin JWT authorization"** → likely fails for Production House | Backend confirmation (outside Mini Series scope; noted) |

---

## SECTION G — Failing APIs

| Sr. | Feature | Endpoint | HTTP status | Error | UI impact | Responsible team |
|---|---|---|---|---|---|---|
| 1 | Production House revenue (all types incl. Mini Series) | `GET api/admin/revenue/by-production-house` | **403** (RUNTIME, earlier evidence) | Forbidden at the authorization layer | Revenue Management shows an access error instead of figures | Backend |
| 2 | Revenue by content type | `GET api/admin/revenue/by-content-type` | Reported failing for Production House (403 per earlier report; not re-tested) | – | Content-type and content filters on Revenue Management | Backend |
| 3 | Revenue by content | `GET api/admin/revenue/by-content/{id}` | Reported "not working" by the user; no longer called by MediaHouse | – | Per-content revenue derived from `by-content-type` instead | Backend |
| 4 | Transaction settlement report by ID | `GET api/admin/transaction-settlement-report/{transactionId}` | Not tested; Swagger states admin JWT required | – | Settlement transaction drill-down may fail | Backend (confirm) |

No Mini Series **detail** API is known to fail. The earlier `0.1` decimal crash was a frontend parsing bug, and it is fixed (see §J).

---

## SECTION H — Static or hardcoded data

| Sr. | Screen | Field | Current data source | Existing API available | Required action |
|---|---|---|---|---|---|
| 1 | Admin Mini Series Detail | "The backend does not provide a per-user viewer or buyer list for Mini Series." | Static text, `ott_admin/.../short_master_page.dart:1180` | **Buyers: yes** (`getUsersByMiniSeriesId`, unverified access). Viewers: no | Admin team to revise the message after backend confirmation (Admin is out of scope for changes) |
| 2 | MediaHouse Mini Series Detail | none | – | – | No static or dummy values found. Stats show "—" when absent |
| 3 | MediaHouse Analytics → Mini Series | Purchases | Reads guessed keys; shows "Not available" when absent (no fake 0) | None | Backend to add purchase counts (R1) |
| 4 | MediaHouse Movie Detail → Purchase & Gift Activity | all reports | Endpoints intentionally `null` → "unavailable" state (no fake data) | Admin-only | Backend (Production House endpoints) |

---

## SECTION I — Missing or unverified APIs

| Sr. | API purpose | Required data | Existing alternative | Evidence | Backend confirmation required | Priority |
|---|---|---|---|---|---|---|
| 1 | Mini Series revenue summary for the owning Production House | purchases (direct/gift/full/episode), customer payment, discount, GST, gateway, PH gross, TDS, payout, PH net, settled/pending | Admin workbook by-content (403); `v1/content-revenue` (no type) | DOC + RUNTIME 403 | Yes – which API will serve Production House | **High** |
| 2 | Mini Series buyers list | masked buyer ID, display name, date, purchase type, episodes, amounts, txn ref, status, gift flag | `getUsersByMiniSeriesId` | DOC (untyped response) | Yes – auth, ownership, fields, type/episode filters | **High** |
| 3 | Episode-wise purchases and revenue | per part: individual purchases, unique buyers, amount, PH revenue | none | NO-EVIDENCE | Yes – and how full-series/gift access is recorded | Medium |
| 4 | Full-series vs episode purchase history | purchase type per order | none | NO-EVIDENCE | Yes | Medium |
| 5 | Gift purchase history (Production House view) | orders, units, amount, redeemed/unredeemed | Admin workbook totals only | DOC (Admin) | Yes | Medium |
| 6 | Mini Series revenue chart | date-bucketed revenue (day/week/month/year/custom) | `contentList/graph`, `settelmentGraph/mediaHouseRevenueByContentId`, `revenue/daily` | DOC (params only) | Yes – Mini Series support and which value is returned | Medium |
| 7 | Views chart for a Mini Series | date-bucketed views | `viewCountChartByContentId` | DOC (params only) | Yes | Low |
| 8 | Settlement per Mini Series | settled/pending for this series | `settlements/media-house/{id}` (has contentType, no content filter) | FE model | Yes | Low |
| 9 | Liked users list | masked user, display name, liked at, episode | none | NO-EVIDENCE | Yes – whether likes store timestamps and are per episode only | Low |
| 10 | Master-level likes source | whether `likeCount` is stored or summed from episodes | – | Unknown | Yes | Low |

---

## J. Data-type and mapping issues (not fixed; for review)

| # | Issue | File:line | Risk |
|---|---|---|---|
| 1 | **Fixed earlier:** `ShortPartModel.coins` was `int?` (crash on `0.1`). It is now `num?` via `jsonNum`; IDs and counts go through `jsonInt`. | `short_detail_response.dart:192`, `json_numbers.dart` | Resolved (tests pass) |
| 2 | `ShortModel.uploadDateTime` / `approvedDateTime` are `int?` assigned directly from JSON. The detail model already handles strings and Jackson arrays (`isoDateTime`), so the list API returning those forms would throw on the list page. | `lib/data/models/shorts.dart:92-94, 139-141` | Medium (unverified response format) |
| 3 | `Content.price` and `Content.totalRevenue` use `json[..]?.toDouble()`. A numeric **string** throws `NoSuchMethodError`. | `lib/domain/entities/content.dart:121, 137` | Low |
| 4 | Revenue and analytics models use `double`, which suffices for display with up to 4 decimals. Client-side **summing** of many `double` values (e.g. filtering transactions per content) can show binary rounding artefacts. Totals should come from the backend. | `content_transaction.dart`, `production_house_revenue.dart:14-19` | Low |
| 5 | No revenue, price, discount or commission field in MediaHouse models is declared `int` (scan of `lib/data`, `lib/domain`). Counts use tolerant int parsing; amounts use tolerant double parsing. | – | OK |
| 6 | The Movie "Purchased Users" tab shows **full mobile number and email** (`purchased_users_tab.dart:322-330`). If reused for Mini Series, data minimisation is recommended (masking). | as stated | Privacy |
| 7 | Movie APIs keyed only by `contentId` must not be called with a Short Master ID (cross-type ID collision). | §2.3 | High if misused |
| 8 | `api/contentList/graph`: the frontend sends `taluka`, which is not in Swagger (ignored or harmless). The Revenue Breakdown tab sends `startDate`/`endDate`, while Swagger documents `fromDate`/`toDate`, so the date filter may be ignored on that tab. | `api_constant.dart:427, 656` | Low/Medium |
| 9 | Admin passes `userId: 1` to `fetchShortDetail`; the forAdmin URL ignores it (Admin project, informational). | `ott_admin/.../shortsProvider.dart:204` | None |

---

## K. Recommended future Mini Series Detail page structure (recommendation only)

| # | Section | Status |
|---|---|---|
| 1 | Mini Series Overview | **Ready now** with existing APIs (already implemented) |
| 2 | Revenue Summary (Production House view: purchases, customer payment, deductions, Production House net) | **Backend enhancement** (R1). Optional quick win: the frontend maps `totalRevenue`/`mediaHouseRevenue` once the backend confirms they are returned to the owner (**backend confirmation** + **frontend data-mapping correction**) |
| 3 | Revenue and Purchase Charts | **Backend confirmation** (R4), then **frontend integration** reusing `MovieRevenueGraph` |
| 4 | Episodes and Episode Performance (views, likes, price, duration, free/paid) | **Ready now** (displayed). Episode purchases/revenue → **backend enhancement or new API** (R2) |
| 5 | Buyers List | **Backend confirmation** of `getUsersByMiniSeriesId` (R3), then **frontend integration** |
| 6 | Purchase History (full series vs episode) | **Backend enhancement** (R3) |
| 7 | Gift Purchase History | **Backend enhancement / new API** (R5) |
| 8 | Views and Likes (totals + per episode) | **Ready now** (displayed). Charts → **backend confirmation** (R7) |
| 9 | Users Who Liked | **New backend API** (R6, low priority, privacy review) |
| 10 | Production House Earnings | **Backend enhancement** (R1) |
| 11 | Settlement Information | **Backend confirmation** (R8) |
| 12 | Cast and Crew | **Ready now** (implemented) |
| 13 | Documents | No Mini Series document API was found in Swagger or source (`api/documents/upload` is upload-only) → **backend confirmation** if needed |

---

## L. Final summary

Counted over the **36** endpoints relevant to Mini Series revenue, purchases, buyers, engagement, charts and settlement that were identified in source and Swagger:

| Metric | Count | Notes |
|---|---|---|
| Total APIs identified | 36 | MediaHouse-integrated, Admin-only and Swagger-only together |
| Working (confirmed by runtime testing in this audit) | **0** | No credentials; nothing was runtime-tested |
| Integrated and functioning per code + mocked tests | 11 | Section B |
| Total APIs already integrated in MediaHouse | 20 | Called somewhere in MediaHouse (incl. Movie-only and failing Admin endpoints) |
| Reusable existing APIs for Mini Series (pending confirmation) | 6 | `getUsersByMiniSeriesId`, `contentList/graph`, `settelmentGraph/mediaHouseRevenueByContentId`, `viewCountChartByContentId`, `v1/content-revenue` (with type support), `api/shortsMaster/{id}` (revenue fields) |
| Integrated but not displayed | 1 | Stored revenue on the Short Master record (unconfirmed in GET) |
| Available but not integrated | 10 | Section C (4 relevant: rows 1-4) |
| Partially integrated | 5 | Section E |
| Failing | 3 confirmed or reported, 1 suspected | Section G |
| Admin-only | 7 | Section F |
| Existing APIs requiring enhancement | 6 | Revenue workbook Production House access; `v1/content-revenue` type support; `movie-transactions-by-media-house` purchase type; `getUsersByMiniSeriesId` fields/filters; Short Master revenue fields for the owner; settlement per content |
| Confirmed new APIs required | **0 confirmed** (3 likely) | The backend source is unavailable, so "missing" cannot be confirmed. Likely new: liked-users list, episode-wise purchase/revenue breakdown, Production House gift purchase history. None appears in Swagger. |
| APIs requiring backend confirmation | 12 | Section I + the type-ambiguity questions |

### LIST 1 — Frontend team (no backend change needed)
1. Keep the Overview, Stats (views, likes, price), Episodes (views, likes, price, duration, free/paid) and Cast & Crew sections. They already use existing APIs.
2. Do **not** reuse Movie APIs keyed only by `contentId` (`getUsersByContentId`, `v1/content-revenue`, `ContentList/getById`, `api/content/{id}`) for Mini Series.
3. Make `ShortModel.uploadDateTime`/`approvedDateTime` parsing tolerant, matching `isoDateTime` in the detail model (§J-2), when fixes are approved.
4. No other Mini Series feature in the request can be completed without backend confirmation. Every revenue, buyer, purchase, chart, gift, like-list and settlement item depends on List 2 or List 3.

### LIST 2 — Backend team (requirements and enhancements)
See **`MINI_SERIES_BACKEND_API_REQUIREMENTS.md`**. In brief:
1. **R1** Production House-authorized Mini Series revenue summary (enhance the workbook or `v1/content-revenue`).
2. **R3** Buyers and purchase history (enhance and authorize `getUsersByMiniSeriesId`).
3. **R2** Episode-wise purchases and revenue.
4. **R5** Gift purchase history.
5. **R6** Liked users (low).

### LIST 3 — Backend confirmation required
1. Does `GET api/shortsMaster/{id}?userId` return `totalRevenue`/`mediaHouseRevenue` to the owning Production House, and what do they mean (gross, net, settled)?
2. `getUsersByMiniSeriesId`:
   - Production House authorization and ownership check.
   - Response schema.
   - Whether it lists full-series, episode and gift purchases.
   - One row per transaction or per buyer.
3. Which `contentType` value identifies Mini Series in revenue APIs: `SHORTS` (used by Admin) or `MINI_SERIES` (also in the enum)?
4. Do `contentList/graph`, `settelmentGraph/mediaHouseRevenueByContentId`, `viewCountChartByContentId` and `revenue/daily` accept Short Master IDs?
5. Does `movie-transactions-by-media-house` include Mini Series purchases?
6. How are full-series purchases and gift claims recorded per episode (access records vs paid transactions)?
7. Is `likeCount` on the master stored independently or summed from episodes? Are like timestamps stored?
8. Do settlement rows identify the Mini Series (content ID + type)?
9. Is `api/admin/transaction-settlement-report/{transactionId}` meant to be callable by Production House users?

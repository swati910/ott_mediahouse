# Mini Series – Backend API Requirements for the Production House Portal

**Audience:** Filmytell OTT backend team.
**Purpose:** The Production House (MediaHouse) portal needs to show revenue, purchases, buyers and engagement for each Mini Series the Production House owns. This document lists what is missing or unconfirmed. Where possible it points to an existing API that could be extended instead of a new one.
**Basis:**
- Frontend source of the MediaHouse, Admin and User apps.
- The public Swagger at `https://filmytell.com/ott/v2/api-docs`, read on 2026-12-18.
- No backend source was available.
- Most GET responses are untyped (`object`) in Swagger, so response fields below are **requirements**, not observed fields.

**No endpoint URLs are prescribed for new APIs.** Existing endpoints are quoted exactly as they appear in Swagger.

---

## Common requirements (apply to every item)

1. **Authorization**
   - Callable with a Production House user's JWT.
   - The production house is taken from the token. If a `productionHouseId`/`mediaHouseId` parameter exists, it must match the token.
   - A request for a Mini Series owned by another production house returns **403**, or **404** if the Mini Series does not exist.
   - Admin access must stay as it is. Do not open `/api/admin/**` to all roles.
2. **Mini Series identity**
   - Mini Series are Short Master records, and their IDs can collide with ContentList IDs.
   - Every request must identify the Mini Series unambiguously: by a Mini-Series-specific path or parameter, or by `contentId` together with `contentType`.
   - Please confirm the single `contentType` value for Mini Series. Admin currently sends `SHORTS`; the enum also has `MINI_SERIES`.
3. **Numbers**
   - Money values are JSON numbers (not strings) with up to **4 decimal places** (e.g. `BigDecimal`, scale 4), in INR.
   - Prices can be fractional, e.g. ₹0.10 per episode.
   - Counts and IDs are integers.
   - Missing values are `null`, never `0` used as a placeholder.
4. **Dates**
   - Requests: `fromDate`/`toDate` as `yyyy-MM-dd`, inclusive.
   - Responses: ISO-8601 date-time with offset.
   - Please state the timezone used for daily buckets (IST is expected).
5. **Lists**
   - `page` starts at 0 and `size` has a maximum of 200.
   - Responses carry `totalElements`, `totalPages`, `page` and `size`.
   - Sort parameters are listed in each item.
6. **Privacy**
   - No full mobile numbers, email addresses or payment instrument details.
   - Buyers are identified by a masked or opaque identifier and a display name.
   - Admin-only figures (`AdminRevnue`, platform share) are **not** returned to Production House users unless the business explicitly approves it.
7. **Envelope**
   - Keep the existing `{ success, message, data, statusCode }` envelope.
   - Errors use proper HTTP status codes (400/401/403/404/500) with a readable `message`.

---

## R1 — Mini Series Revenue Summary and Production House Earnings
*Covers candidates 1 (master revenue summary), 14 (Production House earnings) and partly 15 (settlement).* **Priority: High.**

| Item | Detail |
|---|---|
| Business purpose | Show the Production House how much a Mini Series earned and how the amount was derived, for any date range. |
| Existing API | `GET /api/admin/revenue/by-content/{contentId}?contentType&fromDate&toDate` (Admin Mini Series page uses `contentType=SHORTS`); `GET /api/admin/revenue/production-house/{houseId}/by-content/{contentId}`; `GET /api/v1/analytics/production-house/{houseId}/content-revenue?contentId&fromDate&toDate` (Production House-scoped, used for Movies). |
| Existing limitation | The `/api/admin/revenue/*` endpoints return **403** for Production House tokens (fix spec: `docs/production_house_revenue_403_backend_fix.md`). `v1/content-revenue` has no `contentType`, so a Mini Series ID is ambiguous, and it has no direct/gift split. |
| Input | Mini Series ID (+ type), `fromDate`, `toDate` (optional = all time). |
| Output | `miniSeriesId`, `title`, `currency`; counts: `directPurchasesCount` (episode purchases), `fullSeriesPurchasesCount`, `giftOrdersCount`, `giftedCountUnits`, `giftsRedeemed`, `totalTransactions`, `uniqueBuyers`; amounts: `directEpisodePurchaseAmount`, `fullSeriesPurchaseAmount`, `giftPurchaseAmount`, `totalCustomerPayment`, `discountAmount`, `gstAmount`, `gatewayFee`, `netRevenue`, `productionHouseGross`, `mediatorCommission` (when applicable), `tds`, `payoutFee`, `productionHouseNet`, `settledAmount`, `pendingSettlementAmount`; the share percentages applied. Field names are suggestions – reuse the workbook's names (`directPurchasesCount`, `directPurchaseAmount`, `giftOrdersCount`, `giftedCountUnits`, `giftPurchaseAmount`, `totalPurchaseCountTxs`, `totalCustomerRevenue`, `productionHouseFinal` …) where they already exist. |
| Filters | Date range. |
| Pagination | Not applicable (single summary). |
| Authorization | Common rules. Admin/platform revenue is **not** included. |
| Data types | Money as number, 4 dp; counts as integers. |
| Recommendation | **Enhance an existing API.** Either (a) allow the owning Production House to call the workbook's `by-content` for its own Mini Series, or (b) add a type discriminator and Mini Series support to `v1/content-revenue` and add the direct/full/gift split. Option (b) keeps `/api/admin/**` admin-only. |
| Acceptance criteria | 1) A Production House token gets 200 for its own Mini Series and 403/404 for another house's. 2) Figures equal the Admin workbook for the same series and dates, excluding admin-only fields. 3) A ₹0.10 price yields exact 4-dp amounts. 4) The response is unambiguous when a ContentList item has the same ID. |

**Confirmation also needed:** `GET /api/shortsMaster/{id}?userId` vs `/forAdmin/{id}`.
- Does the Production House endpoint return `totalRevenue` and `mediaHouseRevenue`?
- Are they gross, net or settled, and are they kept up to date?
- `AdminRevnue` must not be returned to Production House users.

---

## R2 — Episode-wise Performance and Revenue
*Covers candidates 2 (episode-wise revenue summary) and 9 (episode-wise revenue chart).* **Priority: Medium.**

| Item | Detail |
|---|---|
| Business purpose | Show which episodes sell and earn, beside the views and likes already shown. |
| Existing API | `GET /api/shortsMaster/{id}?userId` returns per-part `views`, `likes`, `coins`, `durationSec`, `isFreePreview`. There is no episode purchase or revenue data in any API found. |
| Existing limitation | Only master-level purchase figures exist (Admin-only). |
| Input | Mini Series ID; optional `fromDate`, `toDate`; optional `partId`. |
| Output | Per episode: `shortMasterId`, `partId`, `partNumber`, `title`, `price`, `isFreePreview`, `views`, `likes`, `individualPurchasesCount`, `uniqueBuyers`, `individualPurchaseAmount`, `productionHouseRevenue`, `giftUnlocks` (if tracked), `fullSeriesAccessGrants` (**reported separately, not as purchases**). Optional `granularity=DAY\|WEEK\|MONTH\|YEAR` returning date buckets for a chart. |
| Filters | Date range, part. |
| Pagination | Not required (series have few parts); allow `page`/`size` if parts can exceed 200. |
| Authorization | Common rules. |
| Data types | Money as number, 4 dp. |
| Recommendation | **Backend to decide:** extend the Short Master detail, or add one Mini Series analytics API that also serves R4 and R7. |
| Acceptance criteria | 1) One customer buying a full 11-episode series is **not** counted as 11 individual episode purchases. 2) Episode revenue never double-counts full-series revenue. 3) If full-series revenue is not allocated to episodes, the API says so explicitly (no invented allocation formula). 4) Sum of individual episode purchase amounts = `directEpisodePurchaseAmount` in R1. |

**Confirmation needed:**
- How full-series purchases (`POST /api/mini-series/{id}/purchase-full`) and gift claims (which return `grantedParts`) are stored per episode.
- Whether those records can be told apart from individual `PUT /api/shortsMaster/purchaseShort?partId` purchases.

---

## R3 — Buyers List and Purchase History
*Covers candidates 3 (buyers), 4 (episode-wise buyers), 5 (full-series purchase history), 6 (individual episode purchase history) and 7 (customer-wise purchased episodes).* **Priority: High.**

| Item | Detail |
|---|---|
| Business purpose | Let the Production House see who bought what, when and for how much, without exposing personal data. |
| Existing API | **`GET /api/mini-series/getUsersByMiniSeriesId`** (`content-list-controler`). Parameters: `miniSeriesId, keyword, startDate, endDate, country, state, district, taluka, city, pincode, gender, page (0), size (20)`. It is the Mini Series twin of `/api/contentList/getUsersByContentId`, which the Movie "Purchased Users" tab uses. **Not integrated in any portal.** Also: `GET /api/v2/user/movie-transactions-by-media-house/{mediaHouseId}` (no type/paging). |
| Existing limitation | Response schema is undocumented. Production House authorization and ownership checks are unknown. Purchase type, episode and gift flag are unknown. It is unknown whether one buyer appears once or once per transaction. The Movie twin returns full mobile and email. |
| Input | Mini Series ID; filters below. |
| Output (transaction view) | `transactionReference`, `purchaseDateTime`, `buyerRef` (masked/opaque), `buyerDisplayName`, `purchaseType` (`FULL_SERIES` \| `EPISODE` \| `GIFT`), `partId`, `partNumber`, `episodeTitle` (episode purchases), `episodesCount` (full/gift), `originalAmount`, `discountAmount`, `finalAmount`, `paymentStatus`, `isGift`, `accessExpiresAt` (rental). |
| Output (customer view, optional `groupBy=BUYER`) | `buyerRef`, `buyerDisplayName`, `episodesPurchasedCount`, `purchasedEpisodes[]` (partNumber/title), `fullSeriesPurchased`, `totalPaid`, `firstPurchaseAt`, `latestPurchaseAt`. |
| Filters | `fromDate`, `toDate`, `partId`, `purchaseType`, `paymentStatus`, `keyword` (display name or transaction reference only). |
| Pagination | `page`, `size`, `sort` (`purchaseDateTime`, `finalAmount`; asc/desc), `totalElements`, `totalPages`. |
| Authorization | Common rules. No email or full mobile number. |
| Data types | Money as number, 4 dp. |
| Recommendation | **Enhance the existing `getUsersByMiniSeriesId`.** Document its schema, enforce Production House ownership, and add purchase type, episode, gift flag, amount breakdown and the filters above. A separate new API is not needed unless its current semantics differ. |
| Acceptance criteria | 1) A Production House token gets only its own series; foreign series give 403/404. 2) Full-series, episode and gift purchases are distinguishable. 3) The transaction view row count = `totalTransactions` in R1 for the same range. 4) The customer view gives one row per buyer. 5) No full phone/email in the response. |

---

## R4 — Mini Series Revenue Chart
*Covers candidate 8.* **Priority: Medium.**

| Item | Detail |
|---|---|
| Business purpose | Revenue (and optionally purchase count) over time for one Mini Series, matching the Movie Detail chart. |
| Existing API | `GET /api/contentList/graph?contentListId&startDate&endDate&isYear&isMonth&isWeek&contentType&country&state&district&city` (used by the Movie chart); `GET /api/settelmentGraph/mediaHouseRevenueByContentId?contentId&…`; `GET /api/revenue/daily?contentId`. |
| Existing limitation | It is unconfirmed whether any of these accepts a Short Master ID, or `contentType=MINI_SERIES`/`SHORTS`. Responses are untyped. It is unclear whether values are customer payment or Production House revenue. |
| Input | Mini Series ID (+ type), date range, grouping (day/week/month/year/custom). |
| Output | `[{ label/date, customerRevenue, productionHouseRevenue, purchaseCount, fullSeriesRevenue, episodeRevenue }]`. |
| Filters | Date range, grouping, optional `partId`. |
| Pagination | Not applicable. |
| Authorization | Common rules. |
| Data types | Money as number, 4 dp. |
| Recommendation | **Prefer confirming or enhancing `/api/contentList/graph`.** The frontend chart already uses it and it has a `contentType` parameter. |
| Acceptance criteria | Bucket sums equal R1 totals for the same range; empty buckets return 0 with the label present; the Movie chart is unaffected. |

---

## R5 — Gift Purchase History
*Covers candidate 10.* **Priority: Medium.**

| Item | Detail |
|---|---|
| Business purpose | Show gift orders for a Mini Series and how many were redeemed. |
| Existing API | Workbook totals (`giftOrdersCount`, `giftedCountUnits`, `giftPurchaseAmount`, `giftsRedeemed`) – Admin-only. `GET /api/mini-series/gift/history` is **caller-scoped** (purchaser), so it cannot be used for this. Movies: Admin-only `GET /api/admin/movies/{movieId}/{kind}`. |
| Existing limitation | No Production House-authorized gift report for Mini Series. |
| Input | Mini Series ID, date range, status. |
| Output | Summary: `giftOrders`, `giftUnits`, `giftAmount`, `redeemed`, `unredeemed`, `expired`, `giftRevenueProductionHouse`. Rows: `orderReference`, `purchaseDateTime`, `purchaserRef` (masked), `quantity`, `unitPrice`, `amount`, `redeemedCount`, `status`. |
| Filters | Date range, status (`ACTIVE`/`CLAIMED`/`EXPIRED` – use the backend's values). |
| Pagination | Yes (common rules). |
| Authorization | Common rules. Recipient identities only if approved. |
| Data types | Money as number, 4 dp. |
| Recommendation | Serve it through R3 (`purchaseType=GIFT`) plus R1 totals if possible. Otherwise a Production House version of the existing Admin movie gift report, generalised to Mini Series. |
| Acceptance criteria | Totals equal the R1 gift figures; redeemed + unredeemed (+ expired) = units. |

---

## R6 — Liked Users (Mini Series and Episode)
*Covers candidates 11 and 12.* **Priority: Low.**

| Item | Detail |
|---|---|
| Business purpose | Optional audience insight. |
| Existing API | None found. Only the user actions `POST /api/shortsMaster/part/{shortPartId}/like` and `/unlike`. Counts come from `likeCount` and per-part `likes`. |
| Existing limitation | No list endpoint. Unknown whether likes store timestamps, and whether master likes are stored or summed from episodes. |
| Input | Mini Series ID; optional `partId`, date range. |
| Output | `userRef` (masked), `displayName`, `partNumber`, `episodeTitle`, `likedAt`; profile image only if privacy policy permits. |
| Filters | Date range, part. |
| Pagination | Yes. |
| Authorization | Common rules + privacy review. |
| Data types | Integers and date-times. |
| Recommendation | **New API**, only if the business approves it after a privacy review. |
| Acceptance criteria | Count of rows = `likes` for the part; unliked users are excluded. |

---

## R7 — Views Analytics
*Covers candidate 13.* **Priority: Low.**

| Item | Detail |
|---|---|
| Business purpose | Views trend for a Mini Series (totals per series and per episode are already shown). |
| Existing API | `GET /api/viewCountChartByContentId?contentId&startDate&endDate&isYear&isMonth&isWeek`; `GET /api/viewCountChartByMediaHouseId?…&contentType` (house level, already used on the Dashboard). |
| Existing limitation | Short Master IDs and per-episode support are unconfirmed; there is no type parameter on the per-content chart. Unique viewers are not available. |
| Input / output | Mini Series ID (+ type), date range, grouping → `[{label, views, uniqueViewers?}]`, optionally per `partId`. |
| Pagination | Not applicable. |
| Authorization | Common rules. |
| Recommendation | **Confirm or enhance `viewCountChartByContentId`** (add type and part). Do not create a new API. |
| Acceptance criteria | Sum of buckets equals `viewCount` growth over the period. |

---

## R8 — Settlement Details per Mini Series
*Covers candidate 15.* **Priority: Low.**

| Item | Detail |
|---|---|
| Business purpose | Show what has been settled or is pending for one Mini Series. |
| Existing API | `GET /api/settlements/media-house/{mediaHouseId}?page&size` (rows include `contentType`, gross/net, commission, TDS, `finalPayableAmount`, `settlementStatus`); `GET /api/media-house/weekly-settlement-report/{mediaHouseId}`. |
| Existing limitation | No content filter. Unconfirmed whether rows identify the Mini Series (ID + type). |
| Input / output | Optional `contentId` + `contentType` filter → same row shape. |
| Recommendation | **Enhance the existing settlements list** with a content filter; or include `settledAmount`/`pendingSettlementAmount` in R1. |
| Acceptance criteria | Settled + pending = Production House net (R1) for closed periods. |

---

## Questions for the backend team (please answer in writing)

1. Mini Series `contentType` for revenue/report APIs: `SHORTS` or `MINI_SERIES`?
2. Does `GET /api/shortsMaster/{id}?userId` return `totalRevenue`/`mediaHouseRevenue` to the owner? What do they represent?
3. `GET /api/mini-series/getUsersByMiniSeriesId`:
   - Response schema.
   - Production House access and ownership checks.
   - Whether it includes full-series, episode and gift purchases.
   - One row per buyer or per transaction.
4. Do `/api/contentList/graph`, `/api/settelmentGraph/mediaHouseRevenueByContentId`, `/api/viewCountChartByContentId` and `/api/revenue/daily` accept Short Master IDs? Who may call them?
5. Does `/api/v2/user/movie-transactions-by-media-house/{id}` include Mini Series purchases? If yes, how are they identified?
6. How are full-series purchases and gift claims stored per episode? Are they distinguishable from individual episode purchases?
7. Is the master `likeCount` stored or derived? Are like timestamps stored?
8. Should `/api/admin/transaction-settlement-report/{transactionId}` be callable by Production House users? It is currently called by the Production House Settlement page.

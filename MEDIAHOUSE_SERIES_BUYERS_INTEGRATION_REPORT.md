# MediaHouse Series Buyers Integration Report

**Scope:** Regular Web Series (`SERIES`) in the Filmytell MediaHouse (Production House) Flutter portal.  
**Excluded (untouched):** Movie Detail Buyers List (`purchased_users_tab.dart`) and Mini Series Detail page (`short_master_page.dart`).  
**Swagger checked:** `http://ec2-13-201-27-141.ap-south-1.compute.amazonaws.com:8080/ott/v2/api-docs` (inspected on 2026-12-21).

---

## Integration Summary Table

| Feature | API Endpoint | Method | Integration Status | UI Status | Testing Status | Remaining Issue |
| --- | --- | --- | --- | --- | --- | --- |
| Existing Movie Buyers List | `/api/contentList/getUsersByContentId` | GET | Reused as-is (untouched) | Existing tab untouched | Not modified; verified unauthenticated probe returns HTTP 401 | Existing `VideoProvider.fetchPurchasedUsers` omits `keyword`, `country`, `district`, `taluka`, `pincode`, `gender` and swallows errors silently (noted for future Movie follow-up). |
| Series Buyers List | `/api/contentList/getUsersByContentId` | GET | **Integrated** via `SeriesBuyersService.fetchSeriesBuyers` (all 13 Swagger params, strict `contentId` only) | **Complete** (`Series Buyers` tab, 6 KPI cards, 13-filter panel, pagination, table, error/Retry) | Unit & widget tests passed; live JWT runtime verification pending | Swagger response schema is untyped (`object`). Must verify whether `SERIES` rows include `purchaseType`, `seasonId`, `episodeId`, `validTill`, `productionHouseEarnings`. |
| Series Purchase Summary | `/ott/series/{seriesId}/analytics/summary` | GET | **Integrated** via `SeriesBuyersService.fetchSeriesAnalyticsSummary` | **Complete** (populates Series Buyers KPI cards when returned; `—` if missing) | Unit & widget tests passed; live JWT runtime verification pending | Swagger response schema is untyped (`Map<String, Object>`). Mutually exclusive counts (`fullSeriesPurchases`, `seasonPurchases`, `episodePurchases`) not documented. |
| Season Analytics Summary | `/ott/series/{seriesId}/season/{seasonId}/analytics` | GET | **Integrated** via `SeriesBuyersService.fetchSeasonAnalytics` | **Complete** (`Season Buyers` tab summary cards + `View Buyers` on Season cards) | Unit & widget tests passed; live JWT runtime verification pending | Swagger response schema is untyped (`Map<String, Object>`). |
| Season Buyers List | *(None in Swagger)* | — | **Missing API** (flag `seasonBuyersListApiAvailable = false`) | Ready with honest backend-pending state + empty table message | Widget-verified never passes `seasonId` to `getUsersByContentId` | **Backend required:** paginated Production House Season Buyers list API. |
| Episode Analytics Summary | `/ott/series/{seriesId}/episode/{episodeId}/analytics` | GET | **Integrated** via `SeriesBuyersService.fetchEpisodeAnalytics` | **Complete** (`Episode Buyers` tab dependent dropdowns, summary cards + `View Buyers` on Episode cards) | Unit & widget tests passed; live JWT runtime verification pending | Swagger response schema is untyped (`Map<String, Object>`). |
| Episode Buyers List | *(None in Swagger)* | — | **Missing API** (flag `episodeBuyersListApiAvailable = false`) | Ready with honest backend-pending state + empty table message | Widget-verified never passes `episodeId` to `getUsersByContentId` | **Backend required:** paginated Production House Episode Buyers list API. |
| Customer Purchase History (Series) | *(None in Swagger)* | — | **Missing API** (flag `customerPurchaseHistoryApiAvailable = false`) | `View Details` dialog shows authorized customer info, purchase summary & backend-pending note | Widget-verified | **Backend required:** Production House per-customer, per-series transaction history API. (`GET /api/userSeries/{seriesId}/user-details?userId=` is a viewer entitlement check, not a PH transaction report.) |

---

## Available Filters & Pagination

`GET /api/contentList/getUsersByContentId` (keyed by **`contentId`**, never `series.id`, `seasonId`, or `episodeId`):

- **API-backed query parameters sent by `SeriesBuyersService`:**  
  `contentId`, `keyword`, `startDate`, `endDate`, `country`, `state`, `district`, `taluka`, `city`, `pincode`, `gender`, `page`, `size`.
- **Client-side only (until backend adds query params):**  
  `purchaseType`, `paymentStatus` (clearly labeled with an info banner).
- **UI controls:** `Apply Filters`, `Reset Filters`, records-per-page (`10`, `20`, `50`), total record count, `Previous` / `Next` pagination, reset to page `0` on filter change.
- **Dependent dropdowns:** Changing Season in `Episode Buyers` automatically clears any previously selected Episode that does not belong to the new Season.

---

## APIs Clearly Separated by Status

1. **Successfully integrated (mock-tested, awaiting live JWT verification):**
   - `GET /api/contentList/getUsersByContentId` (strictly `contentId`)
   - `GET /ott/series/{seriesId}/analytics/summary`
   - `GET /ott/series/{seriesId}/season/{seasonId}/analytics`
   - `GET /ott/series/{seriesId}/episode/{episodeId}/analytics`
2. **Existing APIs failing:** None observed in static/mock testing; live authenticated responses could not be tested without Production House credentials.
3. **Unauthenticated live probes (all returned HTTP 401 — JWT required):**
   - `api/contentList/getUsersByContentId?contentId=1` → `401`
   - `api/userSeries/1/user-details` → `401`
   - `ott/series/1/analytics/summary` → `401`
   - `ott/series/1/analytics/seasons` → `401`
   - `ott/series/1/season/1/analytics` → `401`
4. **Missing backend APIs (not in Swagger):**
   - Paginated Series Buyers API with `purchaseType` classification (`FULL_SERIES`, `SEASON`, `EPISODE`, `GIFT`, `GIFT_REDEMPTION`)
   - Paginated Season Buyers List API (`seriesId`, `seasonId`)
   - Paginated Episode Buyers List API (`seriesId`, `seasonId`, `episodeId`)
   - Production House Customer-wise Series Purchase History API (`seriesId`, `customerId`)
   - Authoritative Series / Season / Episode Purchase Summary breakdown API

---

## Backend API Requirements & Enhancements Requested

1. **Owner-scoped authorization:** All endpoints must authenticate via Production House JWT and return `403`/`404` for series owned by another Production House.
2. **Explicit ID separation:** Path/query params must distinguish `seriesId`, `seasonId`, `episodeId`, and `contentId` (never colliding with Movie or `MINI_SERIES` IDs).
3. **Purchase counting & classification (no double-counting):**
   - **Scenario 1 (Full Series purchase, 3 seasons / 30 eps):** `uniqueBuyers = 1`, `fullSeriesPurchases = 1`, `directSeasonPurchases = 0`, `directEpisodePurchases = 0`, `paidTransactions = 1`.
   - **Scenario 2 (Season 1 purchase, 10 eps):** `uniqueBuyers = 1`, `directSeasonPurchases = 1`, `directEpisodePurchases = 0`, `paidTransactions = 1`.
   - **Scenario 3 (3 individual episodes):** `uniqueBuyers = 1`, `directEpisodePurchases = 3`, `paidTransactions = 3`.
   - Distinguish `FULL_SERIES`, `SEASON`, `EPISODE`, `GIFT`, `GIFT_REDEMPTION` (non-paid), and inherited access grants.
4. **Four-decimal monetary precision:** Return all revenue/amount fields as JSON numbers (scale 4) with `null` for missing values (never `0` placeholders).
5. **Privacy:** Return masked/opaque `buyerRef`, `displayName`, and city/district/state/country/pincode; do not expose full contact or payment instrument secrets.
6. **Required query filters:** `keyword`, `startDate`, `endDate`, `country`, `state`, `district`, `taluka`, `city`, `pincode`, `gender`, `seasonId`, `episodeId`, `purchaseType`, `paymentStatus`, `page`, `size`.
7. **Swagger typing:** Replace untyped `object` responses with explicit response DTO schemas.

---

## Modified & Created Files

### Created
- `lib/data/models/response/series_buyers_models.dart`
- `lib/app/core/analytics/series_buyers_service.dart`
- `lib/app/ui/pages/sereis/components/series_buyers_section.dart`
- `test/series_buyers_test.dart`
- `MEDIAHOUSE_SERIES_BUYERS_INTEGRATION_REPORT.md`

### Modified
- `lib/app/ui/pages/sereis/components/series_details_page.dart` (mounted `SeriesBuyersSection`, added `View Buyers` buttons on Season and Episode cards, and wired callbacks from `SeasonDetailPage` back to the exact Season/Episode Buyers tab).
- `lib/app/ui/pages/sereis/components/season_details.dart` (added optional `onViewSeasonBuyers` and `onViewEpisodeBuyers` callbacks with `View Buyers` buttons in the Season header and Episode cards).

---

## Testing Results

- `flutter analyze` (new Series buyers files & test: `series_buyers_models.dart`, `series_buyers_service.dart`, `series_buyers_section.dart`, `series_buyers_test.dart`): **No issues found**. (`series_details_page.dart` has 5 pre-existing unrelated lints on untouched lines: unused `_deleteEpisode`/`_editEpisode`, two `use_build_context_synchronously`, and one `sort_child_properties_last`.)
- `flutter test test/series_buyers_test.dart`: **13 / 13 passed** (ID separation, dependent dropdown clearing, controller navigation, Buyer Details dialog, error/Retry state, and responsive Light & Dark layouts at `1440`, `768`, `390`, `360px`).
- Live Chrome verification with authenticated Production House account: **not executed** (no authorized test credentials available in this environment).

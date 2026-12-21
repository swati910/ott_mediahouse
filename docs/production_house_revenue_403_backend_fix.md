# Production House Revenue – 403 Forbidden: Diagnosis and Backend Fix Specification

**Audience:** Filmytell OTT backend team (Spring Boot).
**Status:** Diagnosis from black-box evidence. The OTT backend source is not in this workspace, so the exact rule is not code-confirmed. Section 2 lists the checks that confirm it in under 10 minutes.
**Scope:** Let Production House (PH) users read **their own** revenue through the revenue endpoints, without loosening Admin access or `/api/admin/**`.

---

## 1. What happens

| Request | Result |
|---|---|
| `GET /ott/api/admin/revenue/by-production-house?fromDate=2026-11-01&toDate=2026-11-27&productionHouseId=3&contentType=MINI_SERIES` with a PH user's JWT (Production House Portal) | **403 Forbidden** |
| The same URL **without** any token (checked 2026-11-27) | **401** `{"message":"Unauthorized access. Please login again.","statusCode":401,…}` |
| `GET /ott/api/v1/analytics/production-house/3/content-revenue` without a token | 401 (same body) |
| A non-existent route without a token | 401 (same body) |

**Conclusion from the evidence:**
- The JWT filter accepts the PH user's token. A missing or invalid token produces the custom 401 body, not a 403.
- The 403 is therefore produced **after authentication, at the authorization layer**.
- That layer is one of:
  - a URL rule in the security filter chain, or
  - method security (`@PreAuthorize` / `@Secured` / `@RolesAllowed`), or
  - an explicit ownership/role check in the controller or service that throws `AccessDeniedException` or returns 403.

**What the frontend sends** (verified in the portal source):

| Item | Value | Source |
|---|---|---|
| Base URL | `https://filmytell.com/ott/` | `lib/app/core/constant/api_constant.dart:2` |
| Authorization header | the logged-in user's token, from `AuthService.authHeaders()` | `lib/app/core/revenue/production_house_revenue_service.dart:82` |
| `productionHouseId` | the logged-in production house's ID, read from the session (`LocalSharePreferences().getMediaHouse()`); never user input | same file, ~:69 / :141 |
| `contentType` | as selected (`MINI_SERIES` here) | — |
| `fromDate` / `toDate` | `yyyy-MM-dd` | — |

So the frontend request is well formed and correctly authenticated. This is not a frontend bug.

### Why the same URLs return 200 in the Admin Portal

The two portals were compared field by field (frontend source, 2026-11-27):

| | Admin Portal (`ott_admin`) | Production House Portal (`ott_mediahouse`) |
|---|---|---|
| Base URL | `https://filmytell.com/ott/` | `https://filmytell.com/ott/` |
| Path / method / parameter names | `/api/admin/revenue/{by-production-house, by-content-type, by-content/{id}}`, GET | identical |
| Authorization header | `Bearer <token>` (`ApiHelper._headers`: SharedPreferences `authToken` + `authTokenType`) | `Bearer <token>` (`AuthService.authHeaders()`). The `accept: */*` header was also added for parity |
| Login used to obtain the token | `POST {base}userNew/admin/login` → **admin account** | `{base}auth/two-step/login` → **production house account** (roles such as `MediaHouse` / `ProductionHouse`) |
| `productionHouseId` | chosen by the admin in a dropdown (e.g. 18) | the logged-in account's own production house from the session (e.g. 3); never typed |

The only material difference is **the account whose token is sent**. The admin token carries an admin authority; the production-house token does not.

- No token at all → 401.
- Production-house token → 403.

So the endpoint authenticates the PH user, then its role rule refuses that user. The frontend cannot fix this without sending an admin token, which would be a security breach and is not done.

**Debug builds now log one line per 403** (`lib/app/core/revenue/production_house_revenue_service.dart`). It contains:
- the request URL and query parameters
- the headers, with the token masked as `Bearer ***(n chars)`
- the response status and the first 1,500 characters of the body
- the signed-in account's stored role names

Use the role names for step 4 below.

## 2. Confirm the exact rule (backend checklist)

Run these in the backend repo and note which one matches:

1. **URL rule in the security config.** Search the security configuration for the admin path, e.g. `"/api/admin/**"`, `requestMatchers(`, `antMatchers(`, `mvcMatchers(`. The expected culprit is something like:
   ```java
   .requestMatchers("/api/admin/**").hasRole("ADMIN")      // or hasAuthority("ADMIN") / hasAnyRole(...)
   ```
   If present, every PH request under `/api/admin/**` is denied with 403. **This is the most likely root cause.**
2. **Method security on the revenue controller.** Search for `@PreAuthorize`, `@Secured`, `@RolesAllowed` on the class or methods mapped to `/api/admin/revenue/**`. Also check `@EnableMethodSecurity` / `@EnableGlobalMethodSecurity`.
3. **Manual checks in the controller or service.** Search the revenue service for `AccessDeniedException`, `HttpStatus.FORBIDDEN`, `getAuthorities()`, `ROLE_`.
4. **Authorities of the PH user.**
   - Log the authorities of the authenticated principal for one PH request. Log `authentication.getAuthorities()` and the principal's user ID only; **never log the token**.
   - Check the role naming. `hasRole("ADMIN")` expects the authority `ROLE_ADMIN`; `hasAuthority("ADMIN")` expects `ADMIN`. A PH user would typically carry `ROLE_PRODUCTION_HOUSE`, `ROLE_MEDIA_HOUSE` or similar. Record the exact string.
5. **User ↔ production house link.**
   - Confirm how a PH user maps to a production house: user table column, `media_house.user_id`, or a claim in the JWT.
   - Confirm that production house **3** belongs to the user who made the failing request. If an ownership check exists and the mapping is wrong, a legitimate request also gets 403.

Record: which rule produced the 403, and the PH role string.

## 3. Recommended fix (preferred): production-house-scoped endpoints

Expose the **same calculations** to PH users through a separate, PH-only path. The production house ID is derived from the authenticated user, never taken from the request. Admin endpoints, their URL rule and their responses stay exactly as they are.

| New endpoint (PH only) | Backed by (existing service method) | Notes |
|---|---|---|
| `GET /api/production-house/revenue/summary?fromDate&toDate&contentType` | same logic as `/api/admin/revenue/by-production-house` | `productionHouseId` = caller's house |
| `GET /api/production-house/revenue/content?fromDate&toDate&contentType` | same as above (content rows of the caller's house) | may be the same payload as `summary` |
| `GET /api/production-house/revenue/content/{contentId}?contentType&fromDate&toDate` | same logic as `/api/admin/revenue/by-content/{contentId}` | 403 if the content isn't owned by the caller's house |

(Paths are a proposal. Final names need the backend team's approval because they add API contract.)

**Rules:**
- **Authentication:** JWT required, as today.
- **Authorization:** caller must have the PH role (e.g. `ROLE_PRODUCTION_HOUSE`, whatever step 2.4 found).
- **Production house ID:** taken from the authenticated principal, never from a request parameter. If a `productionHouseId` is sent anyway:
  - ignore it, or
  - reject with 403 when it differs from the caller's house. **Recommended**, so misuse is visible.
- **Content ownership:** `contentId` (with `contentType`, since IDs are unique only per type) must belong to the caller's house. Otherwise return 403. Use 404 instead if you prefer not to reveal that the ID exists.
- **Response:** the same JSON shape as the admin endpoints, but **without platform and promoter figures**:
  - `platformSharePercent`, `platformGross30`, `platformFinal`, `promoters[]`
  - `totalPromoter*`
  - `national/state/district/talukaPromoter*`
  - `dbSettledStoredRevenue`, `auditPricingFormulaNotes`

  Reuse the admin calculation, then map to a PH DTO. Do not recompute anything.
- Do **not** add PH roles to `/api/admin/**`, and do **not** use `permitAll()`.

**Sample** (illustrative; adapt class and method names to the real code):

```java
// Security config: add BEFORE any broader rule; admin rule unchanged.
http.authorizeHttpRequests(auth -> auth
    .requestMatchers("/api/production-house/revenue/**").hasRole("PRODUCTION_HOUSE")
    .requestMatchers("/api/admin/**").hasRole("ADMIN")   // existing rule, unchanged
    // ... existing rules ...
);
```

```java
@RestController
@RequestMapping("/api/production-house/revenue")
@RequiredArgsConstructor
public class ProductionHouseRevenueController {

    private final RevenueService revenueService;               // existing service
    private final CurrentProductionHouse currentProductionHouse; // resolves house from principal

    @GetMapping("/summary")
    public ResponseEntity<?> summary(@RequestParam(required = false) LocalDate fromDate,
                                     @RequestParam(required = false) LocalDate toDate,
                                     @RequestParam(required = false) String contentType,
                                     @RequestParam(required = false) Long productionHouseId,
                                     Authentication auth) {
        Long houseId = currentProductionHouse.idOf(auth);          // from DB/JWT, never from the request
        if (productionHouseId != null && !productionHouseId.equals(houseId)) {
            throw new AccessDeniedException("Not your production house");   // -> 403
        }
        var report = revenueService.byProductionHouse(fromDate, toDate, houseId, contentType); // existing logic
        return ResponseEntity.ok(PhRevenueMapper.withoutPlatformAndPromoter(report));
    }

    @GetMapping("/content/{contentId}")
    public ResponseEntity<?> content(@PathVariable Long contentId,
                                     @RequestParam String contentType,
                                     @RequestParam(required = false) LocalDate fromDate,
                                     @RequestParam(required = false) LocalDate toDate,
                                     Authentication auth) {
        Long houseId = currentProductionHouse.idOf(auth);
        if (!revenueService.contentBelongsTo(contentId, contentType, houseId)) {
            throw new AccessDeniedException("Content not owned by caller");  // -> 403
        }
        var row = revenueService.byContent(contentId, contentType, fromDate, toDate);   // existing logic
        return ResponseEntity.ok(PhRevenueMapper.withoutPlatformAndPromoter(row));
    }
}
```

### Alternative (not preferred): method security on the existing endpoints

Only if new paths are not acceptable. This requires exempting these specific methods from the URL-level `/api/admin/**` admin rule, which weakens the "admin path = admin only" convention:

```java
@PreAuthorize("hasRole('ADMIN') or (hasRole('PRODUCTION_HOUSE') and @revenueAccess.owns(authentication, #productionHouseId))")
```

`by-content/{contentId}` needs an equivalent ownership check, and PH responses must still omit platform and promoter figures. `by-content-type` without a `productionHouseId` must stay **admin-only**: it aggregates across houses. The Production House Portal never calls it.

## 4. Authorization test matrix (backend)

| # | Caller | Request | Expected |
|---|---|---|---|
| 1 | Admin | existing `/api/admin/revenue/*` (all three) | unchanged behaviour (200) |
| 2 | PH user of house H | `/api/production-house/revenue/summary` (no `productionHouseId`) | 200, only house H |
| 3 | PH user of house H | `…/summary?productionHouseId=H` | 200 |
| 4 | PH user of house H | `…/summary?productionHouseId=OTHER` | **403** |
| 5 | PH user of house H | `…/content/{id of H's content}?contentType=…` | 200 |
| 6 | PH user of house H | `…/content/{id of another house's content}` | **403** (or 404) |
| 7 | No token | any revenue endpoint | **401** |
| 8 | Other role (e.g. plain user, promoter) | PH revenue endpoints | **403** |
| 9 | PH user | any `/api/admin/revenue/*` | **403** (admin paths stay admin-only) |
| 10 | PH user of house H | `contentType=MINI_SERIES` / `MOVIE` | rows of that type only, house H only |
| 11 | PH user of house H | different `fromDate`/`toDate` | totals change with the range; same calculation as admin for house H |
| 12 | PH user | response body | no platform/promoter keys |

Cross-check: for house H and the same filters, the PH figures (`productionHouseFinal`, `netRevenue`, …) must equal the admin endpoint's group for H.

## 5. Frontend follow-up (after the backend change)

The Production House Portal (`lib/app/core/revenue/production_house_revenue_service.dart`) currently calls the `/api/admin/revenue/*` URLs defined in `lib/app/core/constant/api_constant.dart` (`revenueByProductionHouse`, `revenueByContent`).

Once the PH endpoints exist:
- Point those two constants at the new paths. One-line changes; the response models already ignore platform and promoter keys.
- Optionally stop sending `productionHouseId`. The client already sends only the session's own ID, and drops any response containing another house's data.
- 401 already triggers the token refresh and login flow.
- 403 already shows "You do not have permission to view this revenue report", plus the backend's message, with no dummy data.

The client-side checks are defence in depth only. **Isolation must be enforced by the backend as described above.**

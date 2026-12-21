# MediaHouse (Production House) Portal — UI and Functionality Audit Report

Audience: the Filmytell MediaHouse frontend team and reviewers of this change.
Date: 2026-12-18 · Branch: `feature/media-house-secure-storage` · All changes are uncommitted in the working tree for review.

## How this audit was done

- **Source review** of navigation, every screen under `lib/app/ui`, shared widgets and providers (three parallel read-only reviews: APIs, static data/failure handling, theme/lifecycle/layout).
- **Automated screen runs** — `test/portal_smoke_test.dart` renders **31 screens** (all sidebar pages, sign-in/up, forgot password, OTP, Edit Profile, Help Desk, all 9 Content Details tabs, Series Details, Mini Series Details, Upload type dialog, Upload Movie, Edit Content) in **light and dark** theme at **1440, 800 and 390 px**, against a backend returning **HTTP 500** for everything and one returning **empty data** = **372 runs**. A run fails on any exception, layout overflow, raw error text on screen, or a spinner still running after 10 s. Real Roboto font metrics are used (the default test font draws text ~2x wider and reports false overflows).
- **Navigation tests** for login → dashboard, Back on the root, the exit dialog and logout.
- **Not done (BLOCKED / NOT TESTED):** running on real Android/iOS devices and in real browsers; live API calls (no production-house test credentials; production uploads/transactions are forbidden); keyboard/touch testing on devices. Results below say "Automated test" only where a test actually ran.
- **No API endpoint, request, response, header, parameter, payload or business rule was changed.**

## Navigation issues

| Sr. No. | Module | Screen | Feature | Issue Found | Root Cause | Fix Implemented | Testing Status | Remaining Issue | Priority |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Authentication | OTP → Dashboard | Login | After login the sign-in page stayed **under** the dashboard (Back could reach the login screen of a signed-in session; old screens kept in memory) | `otp_screen.dart` used `pushReplacement`, replacing only the OTP route | `pushAndRemoveUntil(NavigationPage, (_) => false)` — dashboard becomes the only route | Automated test `navigation_flow_test.dart` (no SignIn/OTP left; Back shows exit dialog) | — | High |
| 2 | Authentication | Profile → Logout | Logout | After logout a **second** login screen was stacked on the old one | `ProfilePage` used `pushReplacement` | `pushAndRemoveUntil(SignInPage, (_) => false)` | Automated test `logout_flow_test.dart` (only login left, cannot pop) | — | High |
| 3 | App start | Splash | Start-up | Splash replaced only the top route (stale routes possible when opened via a deep link) | `pushReplacement` | `pushAndRemoveUntil` to Dashboard / Sign-in | Code review | — | Medium |
| 4 | App start | `/#/splash` URL | Direct URL / refresh | Opening `/splash` without arguments threw (`null as bool`) → error screen | `routes.dart` cast an unused argument | Removed the unused cast | Automated test (`generateRoute('/splash')` returns normally) | — | High |
| 5 | Root shell | Any section (sidebar) | Back | Back on a section other than Dashboard | — (already handled: returns to Dashboard first) | Kept; verified | Automated test `navigation_back_exit_test.dart` | — | — |
| 6 | Mini Series | Mini Series Details | Back | Loading and error screens had **no app bar**, so on desktop/web there was no Back button | Status screens were bare `Scaffold`s | App bar added to loading/error/not-found screens | Automated smoke runs | — | Medium |
| 7 | Edit Content | Edit Content | Close/Back | Unsaved-changes dialog, draft save, discard | Already correct (`PopScope` + Discard dialog) | No change | Code review | — | — |
| 8 | Content | Dashboard → Content → Details → Edit → Back | List-to-details | Uses `Navigator.push`/`pop`; previous screens (with filters and scroll) stay mounted underneath | — | No change needed | Code review | Browser Back walks the same stack; not tested in a real browser | — |
| 9 | Root shell | Sidebar switching | Section state | Switching sidebar sections rebuilds the section (filters/scroll of the previous **section** are reset) | `NavigationPage` shows one page at a time | **Not changed**: keeping all sections alive would change when their data reloads | — | Needs approval (IndexedStack would keep state but stop refresh-on-open) | Low |

## Exit confirmation implementation

- **Where:** `lib/app/ui/NavigationPage.dart` (the authenticated root). Android Back, iOS back gesture (no-op at root), and browser Back all go through the same `PopScope`.
- **Behaviour:** on a section other than Dashboard, Back returns to Dashboard. On Dashboard (or with the drawer open → drawer closes first), Back shows:
  - Title **Exit Application**, message **Are you sure you want to exit the application?**, buttons **Cancel** / **Exit**.
  - **Cancel** closes the dialog and stays. **Exit** calls `SystemNavigator.pop()`: closes the app on Android; on web the browser leaves the portal (a page cannot close its own tab); iOS does not allow apps to close themselves, so it is a no-op there.
  - No logout, tokens and session data are kept (test checks the stored user is still present).
  - Only one dialog at a time (guard flag); Back while it is open simply closes it.
  - Not shown when a previous screen exists (any pushed screen pops normally).
- **Logout** (Profile → Logout) has its own confirmation: **Logout** / **Are you sure you want to log out of your account?** / **Cancel**, **Logout**; single-instance; existing session clearing (`AuthService.logout`) unchanged; session-expiry handling (`ApiHelper` 401 → refresh → logout) unchanged.
- **Tests:** `navigation_flow_test.dart`, `navigation_back_exit_test.dart`, `navigation_exit_dialog_test.dart`, `logout_flow_test.dart`.

## UI issues

| Sr. No. | Module | Screen | Feature | Issue Found | Root Cause | Fix Implemented | Testing Status | Remaining Issue | Priority |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Shared | Every screen | Toast messages | Long toasts ran off the left edge on phones | Toast had no left bound and unwrapped text | `show_toast.dart`: bounded (max 480 px), text wraps | Code review + analyzer | — | High |
| 2 | Root shell | Desktop sidebar | Menu | Hover/selection highlight invisible (Flutter reported it 66× per run) | `ListTile`s painted on a coloured `Container` without `Material` | `NavigationPage.dart`: themed `Material` behind the sidebar | Automated test (warning gone) | — | Medium |
| 3 | Dashboard | Dashboard | "Upload New Content" card | 20 px bottom overflow at phone width | Fixed-height card with fixed 120 px image | `contentUploadCrad.dart`: image shrinks to fit | Automated smoke | — | Medium |
| 4 | Settings | Notification settings | Action buttons | Buttons overflowed by 115-122 px at desktop/tablet widths with wide text | Non-wrapping `Row` | `settings_page.dart`: `Wrap` | Automated smoke | — | Medium |
| 5 | Settings | Notification analytics | Metric tiles | Tiles too short for content (5-13 px overflow) | Height derived from width (aspect ratio) | `settings_widgets.dart`: fixed tile height; large values scale down | Automated smoke | — | Medium |
| 6 | Help Desk | Help Desk | Toolbar (filters, search, New Ticket) | Overflowed ~110 px on phones | Two fixed-width `Row`s | `helpDesk.dart`: `Wrap`; long ticket values ellipsize | Automated smoke | — | Medium |
| 7 | Profile | Profile | Section titles | 32 px overflow on phones | Title `Text` not flexible | `ProfilePage.dart`: `Expanded` | Automated smoke | — | Low |
| 8 | Documents | Documents | Document cards | 16-33 px bottom overflow on tablets | Card height from aspect ratio | `documentpage.dart`: height = 16:9 preview + content | Automated smoke | — | Medium |
| 9 | Upload Content | Add/Edit Content forms | Dropdowns (Age Rating, Type, Rental Duration) | 71 px overflow on phones | Dropdown without `isExpanded` | `upload_form_helpers.dart`: `isExpanded: true` | Automated smoke (real fonts) | — | Medium |
| 10 | Content Details | Cast & Crew | Avatars | Initials invisible in dark mode; broken photo URL left a blank circle | Initials drawn in `cardColor`; no image error fallback | `MovieDetailsPage.dart`: white initials; photo in front with initials fallback | Code review | — | High |
| 11 | Content Details | Censor certificate viewer | Image | Broken URL showed a black box | No `errorBuilder` | "Certificate unavailable" message | Code review | — | Low |
| 12 | Profile | Profile header | Logo | Broken logo URL left an empty circle | No image error fallback | Logo in front, business icon fallback | Code review | — | Low |
| 13 | Settlement | Settlement page | Pagination bar | ~420 px wide bar overflowed on phones | `Row` | `Wrap` | Code review | — | Medium |
| 14 | Content Details | Audience analytics, revenue breakdown | Rows/cards | Long labels overflow on phones | Non-flexible `Text` | `Expanded` + ellipsis | Code review | — | Medium |
| 15 | Dashboard | Transaction audit dialog | Rows | Long labels overflow (~310 px dialog on phones) | Non-flexible `Text` | `Expanded` label, right-aligned value | Code review | — | Medium |
| 16 | Wallet | Withdraw dialog | Bank/UPI summary rows | Long values overflow | Non-flexible `Text` | `Flexible` + ellipsis | Code review | — | Medium |
| 17 | Edit Profile | Bank tab | "Current Linked Account" | Overflow on phones | `Row(spaceBetween)` | `Wrap` | Code review | — | Low |

> Items 3-8 were first detected with the default test font (wider text). With real Roboto metrics some only occur with larger text (e.g. OS text scaling / long translations). The fixes are layout-safe either way.

## Light and Dark Theme issues

| Sr. No. | Module | Screen | Feature | Issue Found | Root Cause | Fix Implemented | Testing Status | Remaining Issue | Priority |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Content Details | Cast & Crew | Initials | Invisible in dark mode | `cardColor` text on dark avatar colours | White initials | Code review | — | High |
| 2 | All screens | 31 screens × 2 themes | Rendering | No exceptions/overflows in either theme | — | — | Automated smoke (372 runs) | Visual contrast is not checked automatically; review screenshots on devices | — |

The theme review found no dropdown without `dropdownColor` and no white-on-white icon buttons; earlier theme work in this project already covered them.

## Responsive design issues

All 31 screens pass at 1440, 800 and 390 px (no overflow, no exception) in the automated runs after the fixes above. **NOT TESTED:** real tablets, iPhones, small Android devices, 4K screens, browser resizing by hand, touch and keyboard interaction.

## Functional issues

| Sr. No. | Module | Screen | Feature | Issue Found | Root Cause | Fix Implemented | Testing Status | Remaining Issue | Priority |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Settlements | Settlement page, Dashboard weekly card | Settlement list | Settlement data **never appeared** (crash on every successful load); loading page 2+ dropped earlier rows | `settelementProvider.dart` called `.clear()` on an unmodifiable `const []` list | Assign new lists (append keeps earlier pages) | Automated smoke (crash gone) | Verify with live data | Critical |
| 2 | Dashboard | Dashboard | Data loading | One failing request (user profile) stopped **all** dashboard data loading; missing stored names crashed it | Unguarded `await` chain; `!` inside debug prints | Each existing request guarded independently (same calls, same order); null-safe | Automated smoke | — | High |
| 2a | Dashboard | Dashboard | Overview + Financial Breakdown figures | **₹0 / 0 shown as real figures** before loading and after a failed request | Default all-zero object rendered; provider had no loaded/error state | Provider records whether figures were loaded and the failure message (presentation state only; request unchanged). Overview and Financial Breakdown show a spinner while loading and an error card with Retry on failure; cached figures stay visible | Automated test `failure_states_test.dart`, `dashboard_layout_test.dart` | — | High |
| 2b | Dashboard | Purchase Transactions | Table | A failed request showed "No purchase transactions found yet." | Non-200 and exceptions ignored | Error message shown instead of the empty state | Automated test `failure_states_test.dart` | — | Medium |
| 2c | Released Content | Released Content | List | A failed request showed "No released content found"; mini-series errors ignored | Error only logged | Error + Retry (also for the mini-series tab using the provider's existing error) | Automated test `failure_states_test.dart` | — | Medium |
| 2d | Help Desk | Help Desk | Ticket list | Spinner and error/Retry screens could never appear; a failure looked like "no tickets" | Provider flags never set | Page tracks loading/failure of its own request | Automated test `failure_states_test.dart` | — | Medium |
| 3 | Dashboard | Revenue/Views/Released chart dialogs | Date range buttons | After a failed request the range buttons stayed disabled | Loading flag reset only on success | `CustomLineGraph.dart`: `try/finally` | Code review | — | Medium |
| 4 | Dashboard | Chart loaders | Crash | Chart loads crashed when the stored house name was missing | `!` in debug `print` | Name no longer force-unwrapped (request building unchanged) | Code review | — | Medium |
| 5 | Dashboard | Transaction audit dialog | Audit request | Audit API re-requested on every dialog rebuild | `FutureBuilder` future created in the builder | Request created once per opening | Code review | — | Medium |
| 6 | Edit Profile | Edit Profile | Loading | Failure → unhandled exception; empty response → **endless spinner** | No error state | Error message + Retry | Automated smoke | — | High |
| 7 | Mini Series | Mini Series Details | Loading | Empty response → endless spinner | Waited for data that never came | "Could not be found" + Retry | Automated smoke | — | High |
| 8 | Series | Series Details | Loading | "setState() called during build" on open | `loadSeries` notified listeners in `initState` | Started after the first frame | Automated smoke | — | Medium |
| 9 | Edit Content | Edit Content | Loading | Same build-time notify error; failure showed raw text "Exception: An error occurred while delete user." | `disposeData()` in `initState`; raw exception in message | Load after first frame; readable error (raw error to debug log) | Automated smoke + `edit_content_cast_crew_test.dart` | Provider's message text ("delete user") is wrong in `user_provider.dart`/`videoProvider.dart` — left unchanged (provider logic) | Medium |
| 10 | Wallet | Withdraw dialog | Success screen | When the server returned no reference, **invented** `WTH-…`/`TXN-…` IDs were shown as real | Fallback object built with timestamps | Shows "Not returned yet (see Wallet history)" | Code review | Backend should always return the reference | High |
| 11 | Revenue Management | Content view | Title | `.single` could throw if more than one row | — | `.first` | Code review | — | Low |

## Form validation issues

| Sr. No. | Module | Screen | Feature | Issue Found | Root Cause | Fix Implemented | Testing Status | Remaining Issue | Priority |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Registration | Sign Up → Bank & Documents | IFSC, bank account, PIN code | Sign-up accepted any IFSC text, any-length account number and any-length PIN, while Edit Profile rejects them (IFSC `AAAA0XXXXXX`, 9-18 digit account, 6-digit PIN) | Sign-up only checked "digits only" | Same three rules as Edit Profile added to the Sign-up field validator (inline errors and step check); submitted values unchanged | Code review + analyzer | Manual check on a device | Medium |
| 2 | Registration / Profile | Sign Up, Edit Profile | PAN / GST | No PAN or GSTIN **number** fields exist — PAN card and GST certificates are document uploads (required-file checks exist) | — | None needed | Code review | If PAN/GSTIN numbers are required by the business, fields and API support are needed (approval) | Low |
| 3 | Registration | Sign Up | Mobile / email | Mobile: digits only, 10-15 digits; email: basic `x@y.z` pattern | — | None | Code review | Shared `Validation.isValidAadharNumber` uses a double-escaped `\\s` pattern that can never match and `value!` (unused in the UI) | Low |
| 4 | Profile | Edit Profile | Save buttons | Duplicate submission prevented (`_isSaving*` flags); validators for account, IFSC, PIN present | — | None | Code review | — | — |
| 5 | Cast & Crew | Edit Cast & Crew | Name/role/image | Covered and tested in the previous change (`cast_crew_edit_test.dart`, `edit_content_cast_crew_test.dart`) | — | — | Automated tests | — | — |

Other notes (not fully audited form-by-form): Covered: Cast & Crew edit (name required; role required for crew; image type validation; duplicate-submit prevention; upload failure blocks save — `cast_crew_edit_test.dart`), Edit Content unsaved-changes handling, Revenue date range validation. **NOT TESTED:** PAN/GST/IFSC/bank/mobile/email validators on Sign-up and Edit Profile, price/decimal inputs on Upload Content, keyboard overlap on phones.

## Performance issues

| Sr. No. | Module | Screen | Issue Found | Fix Implemented | Testing Status | Priority |
|---|---|---|---|---|---|---|
| 1 | Edit Content | Edit Content | `PageController` never disposed | `dispose()` added | Code review | Medium |
| 2 | Content Details | Set percentage dialog | `TextEditingController` never disposed | `dispose()` added | Code review | Low |
| 3 | Several | Edit/Upload Content drafts, Shorts upload dialog, Season details, Edit episode, Documents, Help Desk, Set percentage, All Content, Released Content, Agreement card download | `setState`/`context` used after `await` without `mounted` check (throws if the user leaves mid-request) | `mounted` checks added | Code review + analyzer | Medium |
| 4 | Dashboard | Audit dialog | Repeated request on rebuild | Fixed (see Functional #5) | Code review | Medium |

Remaining lifecycle/layout items from the review (33, not changed in this pass):

| Sr. No. | Screen | File and line | Category | Issue Found | Recommended Fix | Priority |
|---|---|---|---|---|---|---|
| 1 | Upload content: Razorpay callbacks | lib/app/ui/pages/uploadContent_page/upload_video.dart:308-319 | Lifecycle | The `CustomToast.show(context, ...)` callbacks run after `await WebRazorpayGateway.openCheckout` with no mounted check. | Guard with `if (mounted)`. Safe. | Medium |
| 2 | Pending agreement tab: Razorpay callbacks | lib/app/ui/pages/movie details page/component/pending_agreement_tab.dart:174-197 | Lifecycle | Same as #19. | Guard with `if (mounted)`. Safe. | Medium |
| 3 | Upload media helpers: replace and delete media | lib/app/ui/pages/uploadContent_page/component/upload_media_helpers.dart:270-276, 471 | Lifecycle | Static helpers pass `context` into `deleteMediaByLabel(...)` / `showDialog(...)` after `await` with no `context.mounted` check. | Add `if (!context.mounted) return;` after each await. Safe. | Medium |
| 4 | Create season: image upload | lib/app/ui/pages/sereis/components/create_season_page.dart:134, 160, 253, 265 | Lifecycle | `setState` (upload progress) runs after `await` file and HTTP calls with no mounted check. | Add mounted checks. Safe. | Medium |
| 5 | Create episode: poster upload | lib/app/ui/pages/sereis/components/create_episode.dart:228, 246 | Lifecycle | `setState` runs after `await readAsBytes()` / `bytesToString()` with no mounted check. | Add mounted checks. Safe. | Medium |
| 6 | Add short: poster validation | lib/app/ui/pages/shorts/components/add_short_master.dart:710 | Lifecycle | `setState` runs after `await ImageValidationService.validateBytes` with no mounted check. | Add a mounted check. Safe. | Medium |
| 7 | Cast and crew edit dialog | lib/app/ui/widget/cast_crew_edit_dialog.dart:202 | Image | The `NetworkImage(initialImage)` preview avatar has no error handler. | Add `onBackgroundImageError` or a fallback. Safe. | Low |
| 8 | Add cast and crew dialog (content details) | lib/app/ui/pages/movie details page/MovieDetailsPage.dart:2035 | Image | The `NetworkImage(uploadedImageUrl)` preview has no error handler. | Add `onBackgroundImageError`. Safe. | Low |
| 9 | Dashboard: production house logo | lib/app/ui/pages/dashboard_page/dashboardpage.dart:40 (`_logoImage`) | Image | The `NetworkImage` is used as an avatar image. Check whether the call site sets `onBackgroundImageError` (none was found nearby). | Add an error handler. Safe. | Low |
| 10 | Help desk: attachment preview after upload | lib/app/ui/pages/help support page/helpDesk.dart:919 | Image | `Image.network(provider.uploadedImageUrl!)` (80x80) has no `errorBuilder`. | Add an `errorBuilder` with a broken-image icon. Safe. | Low |
| 11 | Cast and crew edit dialog | lib/app/ui/widget/cast_crew_edit_dialog.dart:39-41 | Lifecycle | The name, role and description `TextEditingController`s are created for the dialog and never disposed. | Dispose them in `.whenComplete` of `showDialog`. Safe. | Low |
| 12 | Add cast and crew dialog | lib/app/ui/pages/movie details page/MovieDetailsPage.dart:1907-1909 | Lifecycle | Three dialog controllers are never disposed. | Dispose them after `showDialog` completes. Safe. | Low |
| 13 | Sign up: searchable selection dialog | lib/app/ui/pages/sign up page/SignUpPage.dart:1445 | Lifecycle | `searchController` is created inside the `showDialog` builder and never disposed. It is recreated if the builder runs again. | Create it before `showDialog` and dispose it after. Safe. | Low |
| 14 | Dashboard graph: searchable dialog | lib/app/widget/CustomLineGraph.dart:806 | Lifecycle | `searchController` is never disposed (the other dialogs in this file dispose theirs). | Dispose it after the dialog. Safe. | Low |
| 15 | Top movies graph: searchable dialog | lib/app/widget/TopMoviesLineGraph.dart:574 | Lifecycle | `searchController` is never disposed. | Dispose it after the dialog. Safe. | Low |
| 16 | Analytics: location pickers | lib/app/ui/pages/analytics_page/analyticsPage.dart:778, 829, 870, 887 | Lifecycle | `setState` runs after `await _showSearchableSelectionDialog(...)` with no mounted check. Low risk, because the page is usually still mounted. | Add `if (!mounted) return;`. Safe. | Low |
| 17 | Shorts: file pickers | lib/app/ui/pages/shorts/components/create_short_parts_page.dart:379, 477, 505, 533 and short_upload_workflow_dialog.dar… | Lifecycle | `setState` runs after `await FilePicker.platform.pickFiles` with no mounted check. If the dialog closes while the picker is open, this throws. | Add `if (!mounted) return;`. Safe. | Low |
| 18 | Shorts list: reset sort | lib/app/ui/pages/shorts/shortspage.dart:423 | Lifecycle | `setState` runs after `await _loadShortsFromFilters()` with no mounted check. | Add a mounted check. Safe. | Low |
| 19 | Released content: date picker | lib/app/ui/pages/released_content_page/released_content.dart:172 and allContent.dart:226 | Lifecycle | `setState` runs after `await showDatePicker` with no mounted check. | Add a mounted check. Safe. | Low |
| 20 | Settings: date range filter | lib/app/ui/pages/settings_page/widgets/settings_widgets.dart:777 | Lifecycle | `setState` runs after `await showDateRangePicker` with no mounted check. | Add a mounted check. Safe. | Low |
| 21 | Upload media helpers: audio preview | lib/app/ui/pages/uploadContent_page/component/upload_media_helpers.dart:1368 | Theme | `Colors.grey[600]` caption on the dialog surface is low-contrast in dark mode (grey 600 on a dark surface). | Use `theme.canvasColor.withOpacity(0.6)`. Safe. | Low |
| 22 | Edit profile: logo hint and captions | lib/app/ui/pages/profile page/component/EditProfilePage.dart:369, 739 (`Colors.grey.shade600`) | Theme | Fixed grey 600 text is low-contrast on the black scaffold in dark mode. | Use `canvasColor.withOpacity(0.6)`. Safe. | Low |
| 23 | Edit profile: avatar background | lib/app/ui/pages/profile page/component/EditProfilePage.dart:about 380 (`backgroundColor: Colors.grey.shade200`) | Theme | The light-grey avatar circle shows as a bright disc in dark mode. Visible, but off-theme. | Use `theme.cardColor`. Safe. | Low |
| 24 | Sign in, OTP, forgot password, select upload type | SignInPage.dart:37, 93; otp_screen.dart:51; forgot_password_pages.dart:402, 460; select_upload_type.dart:38; upload_vid… | Theme | `Provider.of<ThemeProvider>(context, listen: false)` is read in `build`. If the theme is toggled while the page is mounted (SignUpPage has a toggle at line about 216 and can sit above SignIn), custom colours stay stale until another rebuild. Widgets that use… | Use `listen: true` / `context.watch` in `build`. Safe. | Low |
| 25 | Shorts edit: stats | lib/app/ui/pages/shorts/components/edit_short_part.dart:1127-1145 | Layout | `_stat` is a `Row(min)` with unwrapped label and value Texts inside a `Wrap`. Values are short numbers, so the risk is low. | Wrap the value in `Flexible`. Safe. | Low |
| 26 | Analytics: filter chips | lib/app/ui/pages/analytics_page/analyticsPage.dart:1163-1182, 1202-1220 | Layout | A `Row(min)` holds `"label: "` and `value` with no flex. Long location values overflow inside the chip. | Wrap the value in `Flexible` with ellipsis. Safe. | Low |
| 27 | Upload form: multi-select chips | lib/app/ui/pages/uploadContent_page/component/upload_form_helpers.dart:368-375, 415-420 | Layout | `Row[Text(item), ...]` chips have no flex. A very long genre or language name overflows a narrow chip. | Wrap the Text in `Flexible` with ellipsis. Safe. | Low |
| 28 | Series details: info pills and section titles | lib/app/ui/pages/sereis/components/series_details_page.dart:1552-1565, 1654-1670 | Layout | The `Text(text)` / `Text(title)` in a Row has no flex. | Wrap it in `Flexible` with ellipsis. Safe. | Low |
| 29 | Mini-series details: meta pills | lib/app/ui/pages/shorts/components/mini_series_detail_widgets.dart:790-800, 843-850 | Layout | A `Row` with an unflexed `Text(label)` / count. | Wrap it in `Flexible`. Safe. | Low |
| 30 | Dashboard: settlement cards header (tablet) | lib/app/ui/pages/dashboard_page/components/settlementCards.dart:56-59 | Layout | On non-mobile widths, a `Row(spaceBetween)` holds the title plus `SizedBox(width: 400)` for search. Between about 600 and 700px this can overflow. | Use `Flexible(child: ConstrainedBox(maxWidth: 400))`. Safe. | Low |
| 31 | Graph widgets: range text and dialog titles | lib/app/widget/CustomLineGraph.dart:270-273, 835-840 and TopMoviesLineGraph.dart:125-140, 603-606 | Layout | Rows with an unflexed `Text(rangeText)` / `Text(title)`. They can overflow on small widths. | Wrap the Text in `Flexible` with ellipsis. Safe. | Low |
| 32 | Unused screen: pending content details | lib/app/ui/pages/movie details page/pendingMovieDetailsPage.dart:400-480, 207, 323 | Layout / dead code | The mobile button `Row` holds 3-4 `ActionButtonWidget`s with no Wrap, which overflows on phones. The desktop title Row has no flex. `AutoScrollingPosters` (Image.network at its line 109) has no errorBuilder. The file is not imported anywhere. | Delete the unused files, or use `Wrap` if the screen is revived. Safe. | Low |
| 33 | Unused screens | lib/app/ui/pages/sereis/components/edit_season_page.dart:32-33, 239; notification page/NotificationPage.dart:23-73; das… | Dead code | Undisposed controllers, `setState` after await without a mounted check, and Image.network without errorBuilder, all in files nothing imports. | Delete the files or ignore them. Safe. | Low |

## API-dependent issues

How screens behave when their API fails or is empty (29 findings). The Status column shows what was fixed (presentation state only — no request, response handling or payload changed) and what is still open. Rows marked OK in the review are omitted.

| Sr. No. | Screen | File and line | Behaviour when the API fails / is empty | Priority | Status |
|---|---|---|---|---|---|
| 1 | Settlement list (page + dashboard card) | `prov/settelementProvider.dart` at **HEAD** lines 114 and 121: `_settlements.clear()` | `_settlements` is `const []` (line 94) or a `toList(growable:false)` list (`media_house_settlement.dart:215`). I checked with `dart run`: `clear()` throws `UnsupportedError` on both. Every successful page-0 load threw before assigning data. The catch is `on SettlementServiceException` only, so `err… | Critical (HEAD) | FIXED: list no longer modified in place (automated smoke) |
| 2 | Dashboard: overview + financial breakdown | `prov/mediaHouseProvider.dart:281-287`; `dashboardpage.dart:290-352`; `financial_breakdown_card.dart:27-35` | No loading flag and no error flag for dashboard data. A failure is only `debugPrint`ed, and the UI shows ₹0.00 and 0 as if real. A stale Hive cache is shown silently with no "cached" notice (282). | High | FIXED: loading / error card with Retry instead of ₹0 figures (failure_states_test) |
| 3 | Dashboard: chart dialogs (Revenue / Views / Released) | `lib/app/widget/CustomLineGraph.dart:109-118`, `139-151`; provider rethrows at `mediaHouseProvider.dart:1317,1386,1459` | `_isFilterRangeLoading = true; await _fetchGraphData(...)` has no try/finally. If the provider throws, the flag is never reset and the range and custom-date buttons stay disabled. `graphData` is shared and not cleared on failure, so the previous chart appears under the new title. The initial load (… | High | FIXED: range buttons re-enabled in finally |
| 4 | Dashboard: chart providers (crash) | `mediaHouseProvider.dart:1266,1352,1405` | `print(mediaHouse!.mediaHouseName! + ...)` runs outside try and throws if prefs are missing or the name is null. `:1455` has `isSuccess: chartResponse.success!` (NPE when null, which is then rethrown). | Medium | FIXED: name no longer force-unwrapped in debug prints; `chartResponse.success!` remains (provider parsing) |
| 5 | Dashboard: failure toasts styled as success | `lib/app/widget/show_toast.dart:11` (`isSuccess = true` default); `mediaHouseProvider.dart:1313,1382` | The API failure message for the Released and Views graphs is shown with success styling. | Medium | OPEN |
| 6 | Dashboard: Top movies chart | `prov/graphProvider.dart:291-295` (swallowed); `lib/app/widget/TopMoviesLineGraph.dart:764+` | No loading, empty or error state. A failure shows empty axes. Also `mediaHouse!.id` at `graphProvider.dart:247,321` before try. | Medium | OPEN |
| 7 | Dashboard: Purchase Transactions table | `mediaHouseProvider.dart:205-216` | Non-200 is ignored and exceptions are swallowed. The table shows "No purchase transactions found yet." (`movie_transactions_table.dart:333-346`) instead of an error. | Medium | FIXED: error message instead of "No purchase transactions" (failure_states_test) |
| 8 | Dashboard: Weekly settlement card | `dashboard_page/components/settlementCards.dart:65-82` | Nothing at all is rendered while loading or on error (no spinner, no message, no retry). | Medium | OPEN |
| 9 | Dashboard: Transaction audit dialog | `movie_transactions_table.dart:51-53`; `settelementProvider.dart:156-159` | The fetch is started inside `build` (FutureBuilder `future:`), and the provider calls `notifyListeners()` synchronously. That marks the other listener (`SettlementCard`, same page) dirty during build, which triggers a debug assertion. `_auditErrorMessage` is never displayed; a failure silently fall… | Medium | FIXED: request created once per dialog |
| 10 | Settlement page | `settlemet_page/SettlementPage.dart:33-36,120-126` | Has error + Retry (OK once the HEAD bug above is fixed). Null amounts render as ₹0 (`:196-215`). | Low | OPEN |
| 11 | Wallet: movie transactions | `wallet_service.dart:113-115` (`catch (_) { return const []; }`); `wallet_page.dart:871` | Failure shows "No movie transactions recorded yet." | Medium | OPEN |
| 12 | Wallet: summary | `wallet_page.dart:188-195`; `wallet_service.dart:37-51` | Error card + retry only when there is no previous summary. If the history fallback succeeds, zeros are shown as real (Part 1 #5). A refresh error is hidden when an old summary exists. | Low | OPEN |
| 13 | Wallet: withdraw | `withdraw_dialog.dart:152-168` | The error path is fine. The success path can show made-up IDs (Part 1 #4). | High (Part 1) | FIXED: no invented reference IDs |
| 14 | Released content | `released_content_page/released_content.dart:64-70`, `218-233` | The exception is only `debugPrint`ed, and the UI shows "No released content found" with no error or retry. The mini-series tab ignores `ShortProvider.shortsError`. | Medium | FIXED: error + Retry, mini-series error shown (failure_states_test) |
| 15 | Content details > Revenue Breakdown | `content_revenue_breakdown_tab.dart:54-100`; `prov/videoProvider.dart` (around 4576-4583) | Failure and "no data" look the same ("No revenue breakdown data recorded yet") but there is a Retry button. | Low | OPEN |
| 16 | Content details > Revenue graph | `MDP/component/movieRevenueGraph.dart:112-150` | try/finally resets loading, but there is no catch, so the error is unhandled with no message. Totals are wrong (Part 1 #10). | Medium | OPEN |
| 17 | Content details > Audience analytics | `MDP/component/audience_analytics_tab.dart:41-57` | No error branch; a failure falls through to the empty "no analytics" state. | Low | OPEN |
| 18 | Content details > Purchased users | `MDP/component/purchased_users_tab.dart:93-94, 224` | No error branch; a failure shows the empty-users state. | Low | OPEN |
| 19 | Analytics > report | `prov/graphProvider.dart:476-512`; `analyticsPage.dart:1483,1502,1527` | A toast appears, but the page shows "No report data found." and **"Filtered Revenue 0" / "Net Revenue: 0"** as real totals. | Medium | OPEN |
| 20 | Analytics > overview cards | `analyticsPage.dart:462-470, 1275-1354` | Uses the dashboard API with no loading or error state, so zeros look real. | Medium | OPEN |
| 21 | Series list | `prov/series_provider.dart:856-862` (rethrows); `sereis/seriespage.dart:33-41` (not caught) | No error UI. On exception the list is **not cleared**, so results from the previous filter stay on screen under the new filter, with the totals tiles. Otherwise "No series available." | Medium | NOT REACHABLE: SeriesPage is commented out of the sidebar and not opened anywhere |
| 22 | Series details | `series_details_page.dart:91` | Shows `provider.error ?? "No data"` with no Retry. | Low | OPEN |
| 23 | Season details: cast/crew | `season_details.dart:1240-1262` | Provider returns `[]` on error, so a failure looks like "no cast". | Low | OPEN |
| 24 | Shorts / mini-series list | `prov/shorts_provider.dart:647-653` sets `shortsError`; `shorts/shortspage.dart:223-248` never reads it | Failure shows "No shorts found for current filters". | Medium | NOT REACHABLE: SeriesPage is commented out of the sidebar and not opened anywhere |
| 25 | Short master detail | `shorts/components/short_master_page.dart:87-89` | Error text, but no Retry. | Low | FIXED: Retry + app bar added |
| 26 | Documents | `document_page/documentpage.dart:32-56,166` | No fetch of its own; reads `provider.mediaHouse`. If the profile fetch failed, **every document shows as not uploaded ("Upload")**. | Medium | OPEN |
| 27 | Settings (notifications) | `settings_page.dart:53-65`; `notification_settings_provider.dart:134-146` | Error banner OK. `refresh()` has no loading flag. Mock users and mock delete (Part 1 #1, #2). | Low | OPEN |
| 28 | Profile | `ProfilePage.dart:24-31,49,176` | A fake 450 ms spinner, then renders the provider state with no error state; missing data shows '-' and "Pending". `EditProfilePage.dart:63` has `user!.id!`. | Medium | OPEN |
| 29 | Help desk | `prov/ticketProvider.dart:326-327` (`isLoading`, `error` are never assigned); `help support page/helpDesk.dart:53,104-121` | The spinner and the error/Retry branches can never trigger. The result map of `getRaisedTicketByUserId()` is ignored, so a failure shows the empty ticket list. `ticketProvider.dart:183` has `user!.id` outside try. | Medium | FIXED: page-level loading / error + Retry (failure_states_test) |

## Issues requiring backend support

1. Revenue APIs return 403 for production-house logins (see `docs/production_house_revenue_403_backend_fix.md`).
2. Notification recipients and delete have no API (Settings uses mock data and sends fake recipient IDs).
3. Withdraw API should always return withdrawal/transaction references.
4. Reset password sends the new password in the URL query string.
5. Error responses should be JSON with a `message` so screens can show them.

Details: `MEDIAHOUSE_API_AUDIT_REPORT.md`.

## Issues requiring further approval

1. Hide "Selected users" and notification Delete until real APIs exist (they use mock data today).
2. Show "—" instead of ₹0 for individual **missing** values inside loaded data (`formatCurrency(null)` shows ₹0 everywhere) — changes how figures look. (Whole failed loads on Dashboard, Purchase Transactions, Released Content and Help Desk are already fixed.)
3. Keep sidebar sections alive (IndexedStack) to preserve their filters/scroll — changes when data reloads.
4. Hardcoded rates in the frontend (GST 18 %, gateway 2 %, TDS 1 % labels; dashboard GST fallback calculation; season revenue = price × views) — business logic.
5. Remove unused screens/files (`pendingMovieDetailsPage.dart`, `edit_season_page.dart`, old `NotificationPage.dart`, `topMoviesGraph.dart`, `movieCard.dart`, `demo.dart`, `pendingContent.dart`).

## Untested features

- **Live APIs** (all): BLOCKED — no production-house test credentials / test environment; production changes forbidden.
- **Real devices and browsers** (Android, iPhone, tablets, Chrome/Safari/Firefox, browser Back/refresh by hand): NOT TESTED.
- **Uploads** (poster, trailer, movie, episode, multipart initialize/presign/complete): NOT TESTED live; screens render without errors.
- **Payments** (Razorpay registration fee, agreement): NOT TESTED (no transactions allowed).
- **Excel/report downloads**: builder unit-tested; real browser download NOT TESTED.
- **Form validators** listed above: NOT TESTED.

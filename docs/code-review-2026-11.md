# Code review — whole project (2026-11-23)

Scope: entire working tree at `1.2.0+12` (clean git status). Reviewed `lib/`,
`test/`, `tool/`, `android/`, `.github/`, and root config. Play open testing has
`1.2.0+11`; findings marked **shipped** are in that build.

> **Update 2026-11-23:** all findings below are fixed in the working tree
> (`1.2.0+12`) except the two accepted risks (non-transactional top-ten write,
> kept per ROADMAP) — L2/R8 additionally needs a device pass of a release
> build before the next Play upload. See the "code-review fixes" phase in
> [`ROADMAP.md`](../ROADMAP.md).

Ordered by severity.

---

## High

### H1. A failed score submit freezes the board behind a permanent loading overlay

- Category: error handling / failure modes
- Location: `lib/src/widget/view/board.dart` (`_submitScore`, ~line 289)
- Problem (shipped in 1.2.0+11): `_submitScore` sets `_loading = true`, then
  `await GamingService().saveScore(...)`. `GamingService.saveScore` awaits
  `FirestoreService().saveScore`, which is **not** wrapped in try/catch. If
  Firestore throws (offline, permission-denied, `FirebaseException`), the
  exception escapes `_submitScore` (invoked via `unawaited`/`onPressed`), so
  `_loading = false` never runs and the full-screen overlay never disappears.
  The player cannot restart or navigate off the board page without killing the
  app. `UserState.googleSignIn` swallows its own errors, so only the Firestore
  leg is unprotected.
- Fix: wrap the body of `_submitScore` in try/catch/finally; set
  `_loading = false` in `finally` (guarded by `mounted`), show a failure
  snackbar (`l10n` string needed in both ARB files), and record the error with
  `FirebaseCrashlytics.instance.recordError`. Alternatively catch inside
  `GamingService.saveScore` and return `false`.

---

## Medium

### M1. Elapsed-time formatting is off by one hour just under each hour boundary

- Category: bugs / wrong logic
- Location: `lib/src/extension/number.dart` (`secondsFormatted`, lines 4–13)
- Problem (shipped): `hours = this / 60 / 60` is fractional and the guard is
  `hours > 0.99`. At 3599 s: minutes = 59, seconds = 59, hours.toInt() = 0 →
  displays `00:59:59` for a 59:59 game. Same at 7199 s → `01:59:59`. Also a
  60-minute game shows as `60:00` instead of `01:00:00` until 3636 s.
- Fix: integer math — `final hours = this ~/ 3600; final minutes = (this % 3600) ~/ 60; final seconds = this % 60;` and show the hours segment when `hours > 0`. Add boundary cases (3599, 3600, 7199) to `test/score_format_test.dart`.

### M2. `UserState.signOut` has no error handling; a thrown sign-out wedges the UI

- Category: error handling
- Location: `lib/src/state/user.dart` (`signOut`, lines 42–52)
- Problem (shipped): unlike `googleSignIn`, `signOut` has no try/catch/finally.
  If `_googleSignIn.signOut()` or `FirebaseAuth.signOut()` throws (e.g. Google
  Sign-In not initialized, revoked credentials), `processing` stays `true`
  forever: the sign-in/sign-out buttons are permanently disabled
  (`LoadingButton(loading: !enabled)`) and the exception is unhandled.
- Fix: mirror the `googleSignIn` structure — try/catch (`on Object`) with
  Crashlytics recording, `processing = false` + `notifyListeners()` in
  `finally`.

### M3. `main()` startup path has no failure mode: any throw leaves the splash forever

- Category: error handling / failure modes
- Location: `lib/main.dart` (lines 18–45)
- Problem (shipped): `await AppProvider.create()` (→ `SharedPreferences`) and
  `await Firebase.initializeApp(...)` run before `runApp`, with no try/catch.
  If either throws (corrupt preferences JSON — see M4, missing
  google-services config, Firebase init failure on a locked-down device), the
  process dies or hangs on the preserved native splash with no UI and no
  Crashlytics handler installed yet (handlers are registered *after*
  `initializeApp`).
- Fix: wrap `AppProvider.create()`/`load()` in try/catch and fall back to
  defaults; move the Crashlytics error handlers as early as possible (they can
  only be installed after init — so also catch init failure and still
  `runApp`, letting the app work offline without scores).

### M4. Corrupt `boardData` preference crashes startup via unguarded `jsonDecode`

- Category: edge cases / invalid inputs
- Location: `lib/src/model/config.dart` (`load`, line ~73)
- Problem (shipped): `jsonDecode(boardDataJson)` throws `FormatException` on
  malformed stored JSON. Combined with M3 this is a hard startup crash loop —
  the bad preference is never rewritten because `save()` only runs after a
  successful load. `BoardData.fromRaw` already tolerates junk *shapes*; only
  the decode itself is unguarded.
- Fix: `Object? raw; try { raw = jsonDecode(boardDataJson); } on FormatException { raw = null; }` then `BoardData.fromRaw(raw)`.

---

## Low

### L1. Dead Play Games manifest metadata

- Category: maintainability / outdated config
- Location: `android/app/src/main/AndroidManifest.xml` (lines 25–26),
  `android/app/src/main/res/values/strings.xml` (`game_services_project_id`)
- Problem (shipped): `com.google.android.gms.games.APP_ID` meta-data with a
  numeric project id, but nothing in the app or dependencies uses Play Games.
  It only resolves because some GMS library still defines the referenced
  integer; a future dependency cleanup can break the manifest merge. The
  privacy policy already had to explain it.
- Fix: remove the meta-data and the string in the next release; then update
  https://sp1ke.dev/minesweeper in the same release (already tracked in
  `ROADMAP.md` release phase).

### L2. Release build type does not enable R8 shrinking

- Category: performance
- Location: `android/app/build.gradle.kts` (`buildTypes.release`, lines 53–61)
- Problem (shipped): release keeps Flutter's defaults (no `isMinifyEnabled` /
  `isShrinkResources`). The debug release APK is 57.9 MB. Firestore + Firebase
  Auth pull a lot of dead code into the AAB.
- Fix: add `isMinifyEnabled = true` and `isShrinkResources = true` to the
  release build type with a `proguard-rules.pro` keeping Flutter/Firebase
  rules; verify on device (R8 can strip反射-used classes) before a Play upload.
  Not urgent — do it as its own tested change, not right before a release.

### L3. `DropdownButton` can throw on a stale selected score id

- Category: edge cases
- Location: `lib/src/widget/view/scores.dart` (`_scoreIDSelector`, `_loadList`)
- Problem (shipped): `_scoreID` is only reset to a member of the list when it
  is `null`. If the player's current board key stops existing in `scores` (or
  after a failed reload where `_scoresIDs` was refetched), `DropdownButton`
  asserts that `value` is among `items` and throws during build.
- Fix: after `_loadScoresIDs`, validate `_scoreID` is contained in
  `_scoresIDs` and reset it if not (`if (_scoreID != null && !_scoresIDs!.contains(_scoreID)) _scoreID = null;` then re-pick).

### L4. App-bar / nav labels do not follow a live locale switch

- Category: bugs (minor)
- Location: `lib/src/widget/home.dart` (`_createNavItems`, lines 45–79)
- Problem (shipped): `NavItem.title` strings are captured once via
  `L10n.of(context)` in a `Future.delayed` callback and never rebuilt. If the
  activity survives a system language change (the manifest lists `locale` in
  `configChanges`), the app bar and `NavigationBar` labels stay in the old
  language until restart. The activity is usually recreated, so impact is
  small.
- Fix: store a title *key* (enum) in `NavItem` and resolve `L10n.of(context)`
  in `build`, or rebuild `_navItems` in `didChangeDependencies`.

### L5. Unused localization key `user`

- Category: maintainability
- Location: `lib/l10n/app_en.arb:43`, `lib/l10n/app_es.arb:43`
- Problem: no code references `l10n.user`; generated dead string in both
  locales.
- Fix: delete from both ARB files and re-run `flutter gen-l10n` (or
  `flutter pub get`).

### L6. `script/app_version.dart` is dead, half-broken tooling

- Category: maintainability
- Location: `script/app_version.dart`
- Problem: nothing references it. It mutates `android/local.properties`
  (`flutter.versionName=`/`flutter.versionCode=`), but current Flutter derives
  those from `pubspec.yaml` — the file it edits no longer drives the build. It
  also has unused fields (`versionValueReplacements` etc.) and prints prompts.
- Fix: delete the script, or replace it with a one-liner doc note; versioning
  is `pubspec.yaml` + maintainer bump per `AGENTS.md`.

### L7. Outdated dependencies (all patch/minor, no breakage expected)

- Category: outdated deps
- Location: `pubspec.yaml`, `pubspec.lock`
- Problem: `flutter pub outdated` shows direct deps behind: `material_ui`
  1.11.1 → **1.12.0**, `very_good_analysis` 11.0.0 → **11.1.0**; plus 29
  locked transitive packages (notably `google_sign_in_android` 7.2.19 →
  7.2.20, `google_sign_in_ios`, `path_provider_android`, `shared_preferences_foundation`).
- Fix: `flutter pub upgrade`, then `flutter analyze` + `flutter test` +
  `mise x -- flutter build apk --debug`; commit `pubspec.lock` with the bump
  (per AGENTS.md convention). Dependabot is already configured to propose
  these weekly.

### L8. `showDialog` builder ignores its `ctx` parameter

- Category: legibility
- Location: `lib/src/widget/view/board.dart` (`_showScoreDialog`, ~line 267)
- Problem (shipped): `builder: (ctx) { ... L10n.of(context) ... Navigator.of(context) }`
  uses the outer state's `context` instead of `ctx`. Works today (same
  navigator), but the unused parameter invites mistakes if the dialog is ever
  shown from another route.
- Fix: use `ctx` inside the builder, or name it `_` deliberately.

---

## Info

- **theme.dart dead branches** (`lib/theme.dart` lines 16–18, 25–27): `success`
  returns the same color for light and dark; the ternary is noise. `onWarning`
  is never used. Simplify to plain constants when touching the file.
- **`_clearTimer` name** (`board.dart`): it cancels *and restarts* the timer;
  `_startTimer` would read truer.
- **Duplicated doc comments on getter/setter pairs** (`AppConfig`): the setter
  docs repeat the getter docs verbatim; `very_good_analysis` only needs one.
  Cosmetic.
- **`scores.dart` redundant `on FirebaseException` arm**: `firebase_auth`
  re-exports `FirebaseException`, so the specific arm only changes reporting
  (no Crashlytics record for Firebase errors). Intentional or not, worth a
  one-line comment.
- **Firestore top-ten write is not transactional**
  (`firestore.dart` `_saveBestScore`): two concurrent finishes can duplicate a
  row. Already accepted in `ROADMAP.md`; no action unless a device shows a bad
  list.
- **0-mine boards are unreachable**: `AppConfig.load` runs `clampToPlayable()`
  (which clamps sides to 6–20 *and* calls `fixMinesCount()`), and settings go
  through `AppConfigState.changeBoardData` → `fixMinesCount()`. Minimum side is
  6×6 → ≥ 3 mines. `Board.setMines(0)` would auto-win on first tap, but no
  code path can produce it. A `Board` constructed directly from unclamped
  `BoardData` (tests only) could; not a product bug.
- **Security posture is good where it matters**: `release.yml` passes all four
  keystore secrets through `env:` (never interpolated into `run:` strings that
  could be echoed), writes `key.properties` with `umask 077`, and the paths are
  gitignored at both root and `android/` level. `ci.yml` never sees signing
  secrets. No secrets are printed by any workflow step.
- **Test coverage**: the game-rule core is well covered (94% of measured
  libraries, floor 80). The gaps that matter are exactly the untested failure
  paths above (H1, M1, M2, M4 are all unit-testable without Firebase —
  M1/M4 directly, H1/M2 with a fake service seam).

---

## Open questions

1. H1 and M2 shipped in `1.2.0+11` (open testing). Do you want a `1.2.1+13`
   hotfix upload after the freeze fix, or batch it with the R8 work (L2)?
2. L2 (R8) changes release behavior and needs its own device pass — worth
   scheduling separately, not inside a release window.

## Summary

The tree is in good shape after the 3.50 upgrade: clean analyze, passing tests,
working signed-release pipeline, no secrets in git. The one **high** finding is
a real shipped defect: a Firestore failure during score submission locks the
board behind a permanent loading overlay (H1). The medium findings are all
failure-path gaps (time-format off-by-one at hour boundaries, wedged sign-out,
unguarded startup JSON decode, unguarded startup path). Lows are cleanup and a
dependency refresh (`material_ui` 1.12.0, `very_good_analysis` 11.1.0,
`flutter pub upgrade`). Recommended order: H1 → M1/M4 (cheap + unit
tests) → M2/M3 → L7 → rest.

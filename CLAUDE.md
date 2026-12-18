# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Trailer: a GitHub pull-request/issue monitor. One Xcode project (`Trailer.xcodeproj`) builds a macOS
menu-bar app, an iOS/iPadOS app, a watchOS app, and a macOS login-item helper, all on top of one shared
Core Data + sync core. This repo is a fork of `ptsochantaris/trailer` (`origin` is `EvanAWard/trailer`).

## Scope: macOS only

**Work on the macOS app only.** This is the standing default for every task in this repo. The user does
not repeat it, so do not ask for it and do not treat its absence as permission to widen the scope.

- In scope: the `Trailer` and `TrailerLauncher` targets, plus the macOS half of `Shared/`.
- Out of scope: the `PocketTrailer` (iOS) and `PocketTrailer WatchKit App` (watchOS) targets, and all
  files under `PocketTrailer/` and `PocketTrailer WatchKit App/`.
- Do not build, run, test or change the out-of-scope targets. Do not put iOS or watchOS work in a plan,
  a report or a list of "next steps".
- In `Shared/`, the `#if os(iOS)` and watch-only branches are out of scope. Read them only to understand
  the macOS branch.
- If you find a problem in iOS or watchOS code, do not correct it. Tell the user in one line if the
  problem is serious, then continue the macOS work.
- **But shared code must stay correct.** Files in `Shared/` compile into the iOS and watch targets too.
  When a macOS change touches a shared file, keep the other targets compiling. Do not delete or change a
  declaration only because the macOS target does not use it.
- Widen the scope only when the user asks for iOS or watchOS work in that message. The permission applies
  to that task only.

The sections below describe all four platforms, because shared code makes that context necessary. Use the
iOS and watchOS parts for understanding only.

## Commands

```sh
# macOS app
xcodebuild -project Trailer.xcodeproj -scheme Trailer -destination 'platform=macOS' build

# iOS app (embeds the watch app) — OUT OF SCOPE, listed only so you recognise it. Do not run it.
# xcodebuild -project Trailer.xcodeproj -scheme PocketTrailer -destination 'generic/platform=iOS' build

swiftlint            # config: .swiftlint.yml (run from repo root)
swiftlint analyze    # needed for the `explicit_self` rule, which is an analyzer rule
swiftformat .        # config: .swiftformat, language version from .swift-version (6.3)
```

Notes that will save you a cycle:

- The project file is `objectVersion = 100` (the Xcode 26.4+ format). Third-party pbxproj tooling
  (the ruby `xcodeproj` gem, XcodeGen, Tuist) targets much older versions and will rewrite the file into
  the legacy shape — edit it by hand or from Xcode, not with those tools.
- First build resolves eight remote SPM packages, so it needs network.
- SwiftLint runs as a build phase on the `Trailer` and `PocketTrailer` targets, but the script is
  `if which swiftlint`, so it silently no-ops when the tool is missing.
- `.swiftlint.yml` deliberately disables `line_length`, `file_length`, `function_body_length`,
  `type_body_length`, `force_cast`, `force_try`, `cyclomatic_complexity` and more. Do not "fix" long
  files or long functions for lint's sake.
- `.swiftformat` sets `-header ""`: files carry no header comments.
- The tree is not fully formatted to the installed SwiftFormat: `swiftformat .` rewrites about 27 files
  you did not touch. Run it on the files you changed (`swiftformat <files>`), and check that it did not
  reorder untouched lines in them.
- `swiftlint analyze` needs a build log: `swiftlint analyze --compiler-log-path <xcodebuild log>`. The
  tree already has about 2,000 `explicit_self` warnings, so filter the output to the files you changed.
- Launching either app with the `-useSystemLog` argument routes the internal log to `os_log`. Otherwise
  logging is a no-op unless the in-app monitor is open (macOS `ApiMonitorWindow`, iOS `LogMonitor`).
- Language mode is Swift 5 (`SWIFT_VERSION = 5.0`) even though the toolchain is Swift 6.
  Deployment targets: macOS 15.6, iOS 18.6, watchOS 11.6.

## Pull requests: the gh-stack stack

To put a new branch on top of a PR stack:

1. Check out the top branch of the stack (the last entry in `.git/gh-stack`).
2. `GH_REPO=EvanAWard/trailer gh stack add <branch>`. If `<branch>` already exists it is adopted
   unchanged; otherwise it is created at the current commit. `add` also switches to that branch.
3. `GH_REPO=EvanAWard/trailer gh stack submit --auto --open`. It pushes every branch, creates the new
   PR (titled from the commit subject), and updates the stack on GitHub.

## Targets and how code is shared

| Target | Notes |
|---|---|
| `Trailer` | **In scope.** macOS menu-bar app, built as `Trailer-E.app` (module name still `Trailer`). `LSUIElement`, XIB-based UI, Sparkle updater (disabled). |
| `TrailerLauncher` | **In scope.** Tiny macOS helper embedded in `Trailer-E.app`, used for launch-at-login. |
| `PocketTrailer` | *Out of scope.* iOS/iPadOS app, storyboard-based. |
| `PocketTrailer WatchKit App` | *Out of scope.* watchOS app. Thin client — no database of its own. |

There is **no shared framework**. Files in `Shared/` (plus root-level `Logging.swift`, `ImageCache.swift`)
are compiled into each target by direct membership in that target's Sources build phase. **Adding a file
to `Shared/` does nothing until you add it to each target that needs it.** The watch target deliberately
includes only its own controllers plus `Enums.swift` and `compression.swift`.

The `PocketTrailer Today Extension` scheme in `xcshareddata/xcschemes` points at a target that no longer
exists. Ignore it; it will not build.

## Architecture

### Core Data stack

Model: `Shared/Trailer.xcdatamodeld`, 44 versions, currently `Trailer 44.xcdatamodel`. Migration is
lightweight/inferred (`NSMigratePersistentStoresAutomaticallyOption`). A model change means adding a new
`.xcdatamodel` version and bumping `.xccurrentversion` — never editing an existing version.

Store lives in `DataManager.dataFilesDirectory` (`Shared/DataManager.swift`): the
`group.com.eaw.Trailer` app-group container on iOS, `~/Library/Application Support/<dataDirectoryName>`
on macOS, where `dataDirectoryName` is in `Shared/Globals.swift`. It is deliberately **not**
`com.housetrip.Trailer`, so this fork does not share a database with an installed release Trailer.
That macOS path, in a Release build, is the developer's **live** database — treat it as production data. A
macOS Debug build uses `com.eaw.Trailer.debug` instead (see "Debug builds"). Not every upstream
identifier was renamed: `Trailer/Info.plist` still claims upstream's settings-file UTI
`com.housetrip.mobile.trailer.ios.settings`, deliberately. Only `PocketTrailer/Info.plist` declares that
UTI; the macOS plist claims it without declaring it. The open/save panels do not depend on it, because
`UTType.trailerSettings` is built from the `trailerSettings` file extension. Keep the extension, so the
fork can still import settings files exported by upstream.

Context discipline matters here:

- `DataManager.main` is the **only** context attached to the persistent store (main queue).
- Everything else is a child via `NSManagedObjectContext.buildChildContext()`, normally through
  `DataManager.runInChild(of:block:)`, which saves the child on exit — pushing changes into the parent,
  *not* to disk.
- `DataManager.saveDB()` is the only path that writes to disk, and it also drives Spotlight indexing.
- `API.performSync` builds its own main-queue child `syncMoc` on top of `DataManager.main`, so a failed
  sync can be discarded without touching committed data.

### The postSyncAction state machine

This is the centre of the whole design (`Shared/DataItem.swift`, `Shared/API.swift`):

1. Before syncing, surviving rows are flagged `PostSyncAction.delete`.
2. As the server confirms each row it becomes `.doNothing`, `.isUpdated`, or `.isNew`.
3. Anything still flagged `.delete` afterwards is deleted by `DataItem.nukeDeletedItems`, followed by
   `nukeOrphanedItems` for comments/labels/statuses/reviews/reactions that lost their parent.
4. Per-server failures roll back only that server's changes (`ApiServer.rollBackAllUpdates`), so a broken
   server never wipes its own items.
5. `DataManager.sendNotificationsIndexAndSave` reads the same flags to decide notifications, snooze
   wake-ups, and auto-removal, then clears them.

If items are disappearing or duplicating, this flag lifecycle is where to look.

### Two API paths

`Settings.useV4API` selects between them; both converge on the same entities and the same flag lifecycle.

- **v3 REST** — `Shared/RestAccess.swift` (`@RestActor`) + `Shared/V3API.swift`. Link-header paging,
  upserts keyed on `node_id` via `DataItem.v3items(...)`.
- **v4 GraphQL** — `Shared/GraphQL.swift` + `Shared/V4API.swift`, built on the TrailerQL package's
  `Query`/`Fragment`/`Group`/`Field` result builders. Page sizes and query cost ceilings come from
  `GraphQL.Profile` (`light`/`cautious`/`moderate`/`high`); `Settings.threadedSync` opts into two
  parallel queries. `Settings.V4IdMigrationPhase` + `GraphQL.migrateV4Ids` handle GitHub's new global
  node IDs (`X-Github-Next-Global-ID`).

All HTTP goes through `HTTP` (`Shared/HTTP.swift`, `@HTTPActor`) and is throttled by a Semalot ticket
gate (`HTTP.gateKeeper`, 8 tickets).

### Item classification — where display behaviour is decided

`ListableItem.postProcess(settings:)` (`Shared/ListableItem.swift`) computes an item's `sectionIndex`
from repo policies, review state, snoozing, labels, authors, and draft status. `Section` lives in
`Shared/Enums.swift` (`mine`, `participated`, `mentioned`, `merged`, `closed`, `all`, `snoozed`, and
`hidden(cause:)` which carries a `HidingCause` explaining *why* — that's what the "hidden items" scan UI
displays). Unread/total comment counts are computed in the same pass.

Every list in every platform is then just a fetch request from
`ListableItem.requestForItems(of:withFilter:sectionIndex:criterion:settings:)` filtering on `sectionIndex`.
**So when an item shows up in the wrong place, fix `postProcess`/`highestPreferredSection`, not the UI.**

### Settings and the settings cache

Settings live in `UserDefaults(suiteName: appGroupIdentifier)` — `group.com.eaw.Trailer`
(`Shared/Globals.swift`) — behind property wrappers in
`Shared/Settings.swift` (`@UserDefault`, `@OptionalUserDefault`, `@EnumUserDefault`,
`@MovePlacementUserDefault`, `@AssignmentPlacementUserDefault`). Conventions:

- Each setting usually has a paired `static let ...Help` string, consumed by both platforms' prefs UI.
- Any write recreates `Settings.cache`, an immutable `Settings.Cache` snapshot.
- Sync and post-processing functions take an explicit `settings: Settings.Cache` parameter and thread it
  through. Follow that — do not read `Settings.foo` inside sync/post-process loops, because one sync pass
  must see one consistent configuration.
- Legacy/renamed keys are migrated in `Settings.checkMigration()`, called from `bootUp()` in
  `Shared/Globals.swift` alongside `DataManager.checkMigration()` and `API.setup()`.
- On macOS the app has no app-group entitlement (see "Signing without a provisioning profile"), so the
  suite is a plain preferences file, `~/Library/Preferences/group.com.eaw.Trailer.plist`. Read it with
  `defaults read group.com.eaw.Trailer` (a Debug build's: `defaults read group.com.eaw.Trailer.debug`). Builds that still had the entitlement kept it in
  `~/Library/Group Containers/group.com.eaw.Trailer/`, which the sandbox will not let you list.

### Concurrency model

Most of the data and UI layer is `@MainActor` (`DataManager`, `API`, `GraphQL`). I/O is pushed onto
dedicated global actors: `HTTPActor`, `RestActor`. `Logging.shared` and `ImageCache.shared` are actors,
which is why synchronous code is littered with `Task { await Logging.shared.log(...) }` — that pattern is
intentional, not sloppiness.

### Credentials

`ApiServer.authToken` is **not** stored in Core Data. It reads and writes the keychain through the
`keyVine` global in `Shared/Globals.swift`. Tokens found in the old Core Data field are migrated to the
keychain on first access and the field is blanked.

- **macOS**: `keyVine` is a `TokenKeychain` (`Trailer/TokenKeychain.swift`): generic passwords in the
  file-based login keychain, service `com.eaw.Trailer`, no access group, so it needs no entitlement.
  Check an entry with `security find-generic-password -s com.eaw.Trailer` (Debug builds:
  `-s com.eaw.Trailer.debug`). Tokens from builds that used
  KeyVine are left behind in the data-protection keychain and are not read.
- **iOS**: `keyVine` is a `KeyVine` (access group `com.eaw.Trailer`, team `63VU3T7V3Q`).

Both expose the same `KeyVineDataConvertible` subscript, so `ApiServer` does not care which one it gets.
`keyVine` is a `nonisolated(unsafe) var`, so it is replaceable.

**Scripted token updates (macOS).** `Trailer/Trailer.sdef` declares one AppleScript command, handled by
`TokenUpdateCommand`:

```applescript
tell application id "com.eaw.Trailer" to update token "<token>" for server "<label>"
```

- It is write-only: no command returns or reads a token. Send the script on stdin (`osascript -`), so the
  token never appears in `ps`.
- The server is matched by its `label`, exactly and case-sensitively, after trimming. The token is trimmed.
- Errors: 1001 database unavailable, 1002 empty token, 1003 no saved server with that name, 1004 more than
  one, 1005 keychain write failed, 1006 a settings import is running.
- On success it writes the keychain at once and checks the result, then `MacAppDelegate.tokenWasUpdated(for:)`
  refills the Preferences form, resets `lastRepoCheck` so repos are re-checked, posts a "Trailer token
  replaced" banner, and starts a refresh. If a sync is already running, the token is used from the next
  scheduled refresh.
- Debug builds use the bundle ID `com.eaw.Trailer.debug`, so `tell application id "com.eaw.Trailer"` never
  finds one; address a Debug build as `tell application id "com.eaw.Trailer.debug"`. A Debug build has its own
  keychain service, so the command updates only the Debug build's token. Always address the app by `id`,
  never by the name `"Trailer-E"`, which both builds share. macOS
  tracks notification and Automation permission per bundle ID, so Debug builds ask for them separately, and
  may ask once for keychain access.
- The keychain key is the server's object-ID URI, the same key `ApiServer.authToken` uses. Change both or
  neither.
- Known risk: if a Preferences edit's own detached keychain write of the old token is still pending when the
  script's write lands, the old one can win. Syncs read the keychain, so they keep using the old token until
  it is pushed again. This is rare, because the form is refilled at once. It is documented, not fixed.

### Signing without a provisioning profile

The macOS app is signed with a free Personal Team. Xcode embeds a provisioning profile only when an
entitlement needs one, and a Personal Team profile expires after 7 days, after which macOS refuses to
launch the app. So `Trailer.entitlements` is empty and `TrailerLauncher.entitlements` has no app group:
both targets sign with the Apple Development certificate alone ("Provisioning Profile: None Required").
The certificate lasts a year. Do not add `com.apple.security.application-groups`,
`keychain-access-groups`, or any other entitlement that needs a profile to a macOS target. Check a build
with `codesign -d --entitlements - Trailer-E.app`; it must have no `Contents/embedded.provisionprofile`.

What replaced the app-group features on macOS:

- Tokens: `TokenKeychain` (see Credentials).
- Settings: the same suite name, now in `~/Library/Preferences` (see Settings).
- Notification sounds: `NotificationSoundLibrary` copies them to `~/Library/Sounds`, because for an app
  that is not sandboxed the data container that `UNNotificationSound` searches is the home folder. Each
  copy is named `Trailer <name>` (`Trailer-Debug <name>` in a Debug build), so it never shadows a system
  sound or a user's file. A copy is replaced when it differs from the system file, and copies that no
  setting selects are removed. Each build touches only the copies with its own prefix.

`Trailer/SigningExpiryReminder.swift` reads the signing certificate's expiry at launch, and schedules a
notification 7 days before it, once per certificate. It is not a `NotificationType`: its row in the
Notifications tab is `NotificationPreference.signingExpiry`, under the "App" heading, and its settings are
the machine-local `SIGNING_EXPIRY_REMINDER_*` keys, which are not exported.

Moving from a build with the entitlements was a one-time manual step: export settings from the old
build, launch the new one, and import the file, which writes the server tokens into `TokenKeychain`.
Import rebuilds servers and repos, so read and snooze state starts over. Launch at login and the
auto-export settings are machine-local and are not in the file.

### Debug builds

A macOS Debug build (`DEBUG` is defined only in the Debug configuration of both macOS targets) touches
nothing that the installed Release app uses:

| | Release | Debug |
|---|---|---|
| Bundle ID | `com.eaw.Trailer` | `com.eaw.Trailer.debug` |
| Launcher bundle ID | `com.eaw.Trailer.Launcher` | `com.eaw.Trailer.debug.Launcher` |
| Store folder (`dataDirectoryName`) | `~/Library/Application Support/com.eaw.Trailer` | `…/com.eaw.Trailer.debug` |
| Settings suite (`appGroupIdentifier`) | `group.com.eaw.Trailer` | `group.com.eaw.Trailer.debug` |
| Keychain service | `com.eaw.Trailer` | `com.eaw.Trailer.debug` |
| Image and HTTP `URLCache` folder | `~/Library/Caches/build.bru.Trailer` | `…/build.bru.Trailer.debug` |
| Notification sound copies | `Trailer <name>` | `Trailer-Debug <name>` |

- The names are in `Shared/Globals.swift`, `ImageCache.swift`, `NotificationSoundLibrary.swift` and
  `TrailerLauncher/LauncherCommon.swift`. Each `#if DEBUG` branch spells out a full literal, so a Debug
  binary holds none of the Release names. The launcher IDs must match the targets' `PRODUCT_BUNDLE_IDENTIFIER`.
- The Debug prefix for sounds must not start with `"Trailer "`, or the Release build removes the Debug copies.
- A Debug build never turns on launch at login by itself: the Setup Assistant starts with the box off, and
  the old-startup migration in `Settings.checkMigration()` is compiled out. Ticking the box still works.
- The signing-expiry reminder is off by default in Debug, because both builds use one certificate.
- Spotlight indexes per bundle ID, so items from both builds appear in Spotlight with the same titles.
- The scheme's **Profile** and **Archive** actions build Release, so they use the live data.

Seeding a Debug build with data:

1. Get a settings file without moving Release's auto-export target. If Release auto-exports, **copy** its
   current export file. Otherwise export from Release, which sets Release's `lastExportUrl`.
2. Launch the Debug build and use **its** Import button (Setup Assistant or Preferences). **Never
   double-click a `.trailerSettings` file**: both builds claim the type, so LaunchServices may hand it to
   Release, which imports at once and resets the live settings, without asking if
   `DONT_CONFIRM_SETTINGS_IMPORT` is set.
3. After import, change or turn off the Debug hotkey: `HOTKEY_*` is imported, so both apps would answer it.
   The first full sync uses the same GitHub rate limit as Release.

Not carried over: read/unread and snooze state (servers and repos are rebuilt); launch at login; auto-export
and the export location; last refresh and last run version; `SIGNING_EXPIRY_REMINDER_*`;
`DONT_CONFIRM_SETTINGS_IMPORT`. Notification and Automation permissions are asked for again (per bundle ID).

## Platform UI

**macOS** — `MacAppDelegate.setupWindows()` builds one `MenuBarSet` per `GroupingCriterion` (one per repo
`groupLabel`, plus one per API server when `Settings.showSeparateApiServersInMenu`, plus an ungrouped
fallback). Each `MenuBarSet` owns a PR menu and an Issues menu (`MenuWindow` from `MenuWindow.xib`) with
its own `NSStatusItem` drawn by `StatusItemView`. `GroupingCriterion` (`Shared/GroupingCriterion.swift`)
is the predicate glue that scopes a menu to a server or a repo group. Preferences are one large
`PreferencesWindow.xib` plus `PreferencesWindow.swift`.

**iOS** — storyboards (`Main.storyboard`, `PocketTrailer/PocketTrailer/Base.lproj/Settings.storyboard`,
`Quickstart.storyboard`). `SectionListViewController` renders tabs derived from `TabInfo.items(for:)`,
using the same `GroupingCriterion` values as the Mac menus. Background refresh is a `BGProcessingTask`
registered as `com.housetrip.mobile.trailer.ios.PocketTrailer.refresh`. URL scheme: `pockettrailer`.

**watchOS** — the watch app has no database. `CommonController.send(request:)` sends WatchConnectivity
messages; the iOS side answers in `PocketTrailer/WatchManager.swift` by querying Core Data and returning
plist-safe dictionaries, and writes an overview blob into the app-group container for complications.
Any watch feature therefore needs matching changes on both sides.

## Dependencies

Upstream `ptsochantaris/*` packages, several of which were split out of this codebase: **TrailerQL**
(GraphQL DSL), **TrailerJson** (`TypedJson.Entry` and its `potentialString/potentialInt/potentialObject`
accessors — all JSON parsing goes through these), **Lista** (linked list used on hot paths),
**Semalot** (ticket semaphore), **KeyVine** (keychain), **Maintini** (keeps the app alive during
background work), **PopTimer** (debounce). Plus **Sparkle** for macOS updates (macOS target only).
This fork never starts the updater (`startingUpdater: false` in `MacAppDelegate`) and disables the
Preferences auto-check checkbox. `SUFeedURL` still points at upstream's appcast.

## Conventions and gotchas

- New `DataItem` subclasses must override `class var typeName`; the `Querying` protocol extension keys all
  its fetch helpers (`allItems`, `newOrUpdatedItems`, `items(surviving:)`, `item(id:)`, …) off it.
- `DataItem.parseGH8601` is a hand-rolled `strptime` parser guarded by an unfair lock, used instead of
  `ISO8601DateFormatter` for speed. Leave it alone unless you are profiling.
- Enums that are persisted as raw `Int` (`Section`, `ItemCondition`, `PostSyncAction`, `RepoDisplayPolicy`,
  …) precompute `NSPredicate` arrays for their cases. Preserve the existing raw values; stored data and
  exported settings depend on them.
- Platform differences are handled with `#if os(iOS)` / `#elseif os(macOS)` and the `COLOR_CLASS`,
  `FONT_CLASS`, `IMAGE_CLASS` typealiases (`Shared/Colors.swift`, `Shared/Globals.swift`), plus a global
  `app` weak reference to whichever app delegate is in play.
- The macOS Release store and settings suite hold the developer's **live** data (Debug builds have their
  own; see "Debug builds"). A settings *write* also
  arms an export timer that can overwrite a real file. Never point throwaway code at either one.
- `DataManager.main` is a lazy `static var`: its initialiser runs on the first access of any kind,
  including a write. Assigning to it does not dodge the real store.
- `Section.==` deliberately ignores the `HidingCause` payload, so `.hidden(cause: .a) == .hidden(cause: .b)`
  is **true**. Pattern-match the cause out when you need it.
- `Section.HidingCause` is not `CaseIterable`. Cases must be listed by hand.
- `HidingCause.hidingMyAuthoredIssues`'s description reads `"IRepo setting: ssue authored by me"` — a
  transposition. Correct it only on purpose.
- `SortingMethod`'s field names are Core Data attribute names, so they are not free text. Changing one
  changes the fetch it drives.
- `Shared/compression.swift` is not compiled into the macOS target (iOS and watch only). Its decompress
  loop spins forever on truncated input.

# Grove

A macOS Git client built with SwiftUI. Its design language follows our disk analyzer Charon (`../Charon`).

## Development Guidelines

- This is not a production app. Never plan or implement data migrations — just refactor directly.
- Prefer functions on ViewModels over writing to properties directly. This makes adding analytics easier later.
- ViewModels use `@Observable` and `@MainActor`. `RepositorySession` owns every per-repository ViewModel; call `refreshAll()` after a git mutation instead of refreshing individual lists.
- Never move toolbar items out of `.toolbar {}` into the view hierarchy.

## GroveKit

`Packages/GroveKit` is the git engine, git models and headless view models, exposed from the root `Package.swift` as the `GroveKit` product. It is public API: other apps (Argus first) import it by URL, pinned to a Grove release tag.

- No SwiftUI or AppKit in GroveKit. View models may use Observation and `@MainActor`.
- No Grove-app assumptions in the view models: a repository opened from a path, refresh after mutations through the app's callbacks (Grove's `refreshAll()`), external changes from a watcher. Preferences, persistence and menus come in through injected hooks.
- Git and worktree file access go only through `GitRunner`; never spawn `Process` or read the worktree with `FileManager` outside `LocalGitRunner`.
- Keep the public surface deliberate: make public what an app needs, nothing more.
- A change there must keep `swift build && swift test` at the repository root green, as well as Grove's own build and tests.
- Breaking API changes need a `minor` bump, with a note for other apps in the changeset.
- Fix bugs found through Grove in GroveKit itself, not around it in the app, so every app gets the fix.
- GroveKit's `Package.swift` and the root one must keep the same targets and settings.

## GroveUIKit

`Packages/GroveUIKit` is the git UI Grove and other apps render from, exposed from the root `Package.swift` next to GroveKit. macOS only.

- The app brings the look (`GitUIStyle`) and what a repository supports (`GitFeatures`); spacing and radii are the kit's.
- No resources, app singletons or `Theme`. Every file is inside `#if os(macOS)`.
- Public types are prefixed `Git`; everything else is internal. `GroveUIKitConsumerTests` builds as an importing app does, in Swift 6.
- Mutations other apps may run their own way go through `GitCommandPerforming`.
- Dialogs submit a `Git…Form` through the context's commands, never the repository, and only offer what its `GitFeatures` allow; a host without `cancel` gets a spinner and no Cancel while one runs.
- The working copy takes the app's parts through `GitWorkingCopyHost` closures and `GitWorkingCopySlots`; a nil closure leaves its item out. It goes compact (the list over the diff) only through `GitWorkingCopyView.arrangement`. A conflict's result is only ever saved from text read through the repository.
- History's commit list is an AppKit table that draws its rows itself and mirrors the view model's selection; its menus and keys check `GitFeatures`. The app's parts come through `GitHistoryHost`; blame goes through the view model's `onOpenBlame`, conflicts through `onRebaseStopped`.
- Blame's lines are an AppKit table that draws its rows itself; the app routes picked files and shows commits through `GitBlameHost`, and opens lines through `GitUIHost.openFile`, only at the working tree.
- The refs sidebar (`GitRefsSidebar`) is a `List` the app selects in through `GitRefItem`; pins, archives, protected branches and everything else only the app can do come through `GitRefsHost`, its own rows through the `branches` slot with `gitRefBranchRow`. Drops and every menu check `GitFeatures` and run through the model's `actions.commands`. Stashes, Reflog and Branches Review take their GroveKit view models and present dialogs through a `GitDialogPresenter`.
- The Actions tab (`GitCIView`) takes GroveKit's `CIViewModel`; saving and revealing artifacts, opening runs and workflow files, log wrapping and the unavailable state come through `GitCIHost`, notifications only when the view model has a `CIRunWatcher`. Run Workflow shows through `gitCIDispatchSheet(_:)`. Run and job selections carry a `CISelectionSource`, so the app can tell a user's pick from the tab's own.
- `GitPillTabBar` switches the git views; it only reports picks, and the window, toolbar and routing stay the app's.
- The diff is an AppKit table. Highlights keep kinds and ranges, never colors, and an update that changes nothing never reads the whole diff.

## Design system

1. All colors come from `Theme` (asset catalog tokens, light and dark). No `Color.red`, `Color(red:)`, hex, or `Color(nsColor:)` in views.
2. Content sits in cards (`.gitCard()`, or `.gitPanel()` for edge-to-edge lists) on `Theme.background`.
3. SF Symbols only, no emoji. Hashes, paths, counts and dates use `.monoCaption`.
4. Reusable components live in GroveUIKit's `Primitives/` when the git UI needs them, else in `DesignSystem/`, each with a `#Preview`. Check both before building a one-off.
5. Top-level navigation is GroveUIKit's `GitPillTabBar` in the toolbar (`RepositoryTab`); the sidebar holds refs only.

## Build and test

```sh
swift build && swift test   # GroveKit, from the repository root
cd app/Grove
xcodebuild -project Grove.xcodeproj -scheme Grove -derivedDataPath build -destination 'platform=macOS,arch=arm64' build
xcodebuild -project Grove.xcodeproj -scheme Grove -derivedDataPath build -destination 'platform=macOS,arch=arm64' test -only-testing:GroveTests
```

Dev launch flags: `-GroveOpenRepository <path>` opens a repository on launch, `-GroveAction <GroveAction rawValue>` (e.g. `navigateHistory`) runs an action once it's open, `-GroveAppearance dark|light` forces an appearance, `-GroveSidebar hidden` collapses the sidebar. Without `-GroveOpenRepository`, `-GroveAction showRemoteRepositories` opens the cloud browser.

Never perform git writes against real repositories while testing; use a scratch repo under `/tmp`.

Releases: run the Release workflow on `main` with a `beta` or `production` channel. It runs `fastlane mac release`, which takes the version from the pending changesets, signs, notarizes and appends to the Sparkle appcast served through houwert.dev/grove/updates.

## Conventions

- Files under 500 lines, views under 300; split when approaching that.
- Commit when a thing is done. Every feature, fix or refactor gets its own commit the moment it works — don't leave finished work sitting in the tree waiting for the end of the session. One commit per feature/fix, with its tests and docs in it, so each one stands alone and is revertable. Several unrelated changes already piled up in the tree → split them by hunk rather than committing one lump. Committing is not pushing: push only when asked.
- Commit messages: Conventional Commits, `type(scope): subject`, one short lowercase subject.
- Comments explain why, in 1–2 lines, describing the code as it stands.
- User-facing changes add a changeset: `.changeset/<name>.md` with front matter `"grove": minor` (new features) or `"grove": patch` (fixes), and a short note for users (a `- ` list for several). These become the release notes and set the version bump. Never write `major`: Grove stays 0.x until 1.0 is a deliberate decision, and the release lane rejects it.

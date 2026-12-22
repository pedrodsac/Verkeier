# AGENTS.md

## Overview

Verkéier is a native SwiftUI iOS app for Luxembourg public transport, built to feel like Apple Maps (full-screen MapKit map with a persistent draggable bottom sheet). It is being built in phases from the design documents in `docs/`. Treat it as a serious maintainable project, not a prototype.

## Commands

Use the official Xcode plugin (`xcode-integration`, MCP tools `mcp__plugin_xcode-integration_xcode__*`) for building, testing and running. It talks to the open Xcode workspace, so Xcode must be running with `Verkeier.xcodeproj` open (`XcodeOpenWorkspace` / `XcodeListWorkspaces`; pass the returned `tabIdentifier` to every call). Prefer these over shelling out to `xcodebuild`:

- **Build:** `BuildProject`; on failure read `GetBuildLog`. `XcodeRefreshCodeIssuesInFile` gives fast per-file diagnostics.
- **Tests:** `RunAllTests` for the full suite; `RunSomeTests` for one suite or method (Swift Testing), e.g. `VerkeierTests/StopDeduplicationTests`. `GetTestList` lists what is available.
- **Run and verify on the simulator:** `RunProject`, then `GetConsoleOutput`. Use the `xcode-integration:device-interaction` skill (`DeviceInteraction*` tools) for screenshots, UI hierarchy and taps.
- **Previews:** `RenderPreview`. **Docs:** `DocumentationSearch`. **Schemes, destinations, run settings:** `XcodeListSchemes`, `XcodeListRunDestinations`, `XcodeSwitchRunDestination` (use an iPhone 17 simulator).

Plain `xcodebuild` remains the fallback when Xcode is not open or for headless runs, with the same scheme and destination:

```sh
xcodebuild -project Verkeier.xcodeproj -scheme Verkeier -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Format app sources with Xcode's built-in swift-format (config in `.swift-format`; Live Activities and widgets are excluded for now):

```sh
find Verkéier -name '*.swift' -not -path 'Verkéier/Features/LiveActivities/*' -print0 | xargs -0 xcrun swift-format format --configuration .swift-format --in-place --parallel
```

The app downloads and installs the current GTFS feed at runtime. No GTFS
archive is bundled with the repository.

Local config (git-ignored; holds the non-secret `API_PROXY_URL` and an optional `AVL_MESSAGES_URL` override):

```sh
cp Config/LocalConfig.xcconfig.example Config/LocalConfig.xcconfig
```

## Architecture

Strict layering, enforced top-to-bottom — never short-circuit it:

```
Screen → Feature Model → Service Protocol → API Client/Storage → Decoder/Mapper → Domain Model
```

- **No networking or business logic in views or view bodies.** Route everything through feature models and injected services.
- **Services use protocols** with production and unavailable or fixture implementations. For example, `LiveTransitService` has `MobiliteitLiveTransitService`, `UnavailableLiveTransitService`, and `FixtureLiveTransitService`.
- **Services are injected via SwiftUI `EnvironmentValues`** using `@Entry` (see `Verkéier/App/AppDependencies.swift`). Each service has a default value there; views read it with `@Environment(\.serviceName)` and pass it into the model method that needs it (`model.refresh(using: liveTransitService)`). Models don't store services. Override the environment to inject mocks in previews/tests.
- **Each feature has one model**: a `@MainActor @Observable final class` named `<Feature>Model` (`MapModel`, `StopDetailModel`, `LineDetailModel`, `TripDetailModel`, `RoutePlannerModel`, `SearchModel`, `FavouritesModel`, `AlertsModel`, `NavigationModel`). `FeatureModels` (`Verkéier/App/FeatureModels.swift`) creates them once; `.featureModels(_:)` puts them in the environment and screens read theirs with `@Environment(StopDetailModel.self) private var model`. Feature models never reference each other.
- **`SheetRouter`** (`Features/Sheet/Models/`) owns the main sheet's navigation (tab, Home and Plan paths, detent) and every flow that changes more than one model: selecting a stop, planning a route, links and intents, and the trip detail camera. Screens call the router; they don't receive action closures from their parents.
- **Sheets have their own environment.** Anything presented with `.sheet` or `.fullScreenCover` must be re-injected: `.featureModels(router.models).environment(router).environment(router.locationService)` (see `MapScreen`).
- UI must be previewable with mock data; API/parsing code must be testable without UI. `previewEnvironment(_:)` supplies the models, router and services for previews.

### Module layout

- `Verkéier/App/` — entry point (`VerkéierApp`), config (`AppConfiguration`), DI (`AppDependencies`, `FeatureModels`, `PreviewEnvironment`), SwiftData container, simulator-only debug preview hosts and the routing benchmark.
- `Verkéier/Features/<Domain>/` — feature UI grouped as `Screens/`, `Components/` and `Models/`, with no files at the feature's root. Domains: `Root` (root screen, route preparation, onboarding), `Map`, `Sheet` (main sheet and `SheetRouter`), `Home`, `Stops`, `Routes`, `Search`, `Alerts`, `Settings`, `Navigation`. `Shared/` holds components used by more than one feature. `AppIntents/` and `LiveActivities/` keep their own layout.
- `Verkéier/Services/` — `Transit/` (mobiliteit.lu live data and GTFS download, validation, and offline schedules), `AVL/` (Ville de Luxembourg alerts XML), `Location/`, `Routing/` (MapKit and on-device public-transport routing), `Navigation/` (step-by-step guidance; see `docs/navigation/NAVIGATION_PLAN.md`), `Notifications/`.
- `Verkéier/Models/` — typed domain models (`Stop`, `Departure`, `RoutePlan`, `AlertMessage`, etc.).
- `Verkéier/Storage/` — SwiftData persistence (e.g. favourites).
- `VerkéierShared/` + `VerkéierWidgets/` — shared widget/Live Activity types and the WidgetKit extension (separate `VerkeierWidgets` scheme/target).
- `Packages/ValhallaMobile/` — local copy of `valhalla-mobile` without its multi-hundred-MB `src/valhalla` submodule, which SwiftPM would otherwise clone on every fresh resolve; see its README before updating.
- `VerkéierTests/` — Swift Testing suites, named after the unit under test (for example, `StopDeduplicationTests`).

### Data sources & external assumptions

ATP (mobiliteit.lu) access is routed through the Cloudflare Worker in the `verkeier-relay` repository; without a proxy URL, `MobiliteitLiveTransitService` reports live data as unavailable. When an external API contract is uncertain, add a `TODO` rather than guessing. See `docs/DATA_SOURCES.md` and `docs/ARCHITECTURE.md` for background; the current source defines implemented contracts.

## Conventions

- Swift Testing only: `@Test` / `#expect`. No live network in tests — use fixtures, mocks, and temp directories. Add tests beside the existing suite for the unit.
- Keep most files under ~300–400 lines. Split large views into subviews; split large services into client/decoder/mapper/mock/fixtures.
- async/await + typed models over ad-hoc dictionaries or string parsing.
- Keep new files inside the relevant feature/layer folder — **no root-level source files**.
- Support Dynamic Type and VoiceOver; handle loading, empty, error, stale, and offline states.
- Display walking and transfer durations rounded up to the next whole minute, including sub-minute legs. Keep precise durations for route calculations.

## Hard rules

- Never hardcode API keys, ATP access ids, or dated production GTFS ZIP URLs. `Config/LocalConfig.xcconfig` stays local and ignored.
- Never present hardcoded fake data as production data.
- Do not remove attribution/legal/privacy screens, and never imply the app is an official Luxembourg public transport product.
- Do not add accounts, ads, subscriptions, or a backend unless explicitly requested.

## Working notes

- Make occasional small, focused commits after a coherent buildable change or passing-test milestone; don't mix unrelated work. Use concise imperative messages (`Add GTFS update validation`).
- `docs/` holds product, architecture, data-source, and feature plans. Start with `docs/README.md` for navigation; check current source signatures before large changes.

## Skills & tooling

Installed skills cover the SwiftUI/iOS surface this project lives in — use the matching one when doing that kind of work:

- **SwiftUI:** `swiftui-pro` / `swiftui-expert-skill` (review, modern APIs, data flow), `swiftui-animation` (transitions, springs, SF Symbol effects), `swiftui-performance-audit` (janky scroll, excess view updates), `make-interfaces-feel-better` (UI polish, micro-interactions).
- **Platform:** `ios-accessibility` (VoiceOver, Dynamic Type — see the Dynamic Type/VoiceOver convention above), `ios-localization` (String Catalogs), `ios-networking` (URLSession for the ATP/AVL/GTFS clients), `swiftdata-pro` (favourites storage).
- **Testing:** `swift-testing-pro`, `swift-protocol-di-testing` — match the Swift Testing + protocol-DI conventions this codebase already uses.
- **Build/run/test:** the official `xcode-integration` plugin (see Commands) and its skills: `device-interaction` (simulator screenshots, UI automation), `swiftui-specialist`, `modernize-tests`, `xctrace` (profiling), and the accessibility specialists.

## Codebase graph

`graphify-out/` holds a knowledge graph of the codebase — `GRAPH_REPORT.md` (god nodes, communities, surprising connections, file-size/god-object hints) and `graph.html` (interactive map). Skim the report to orient on unfamiliar areas or spot over-connected god objects before a large change. Refresh after structural changes with `/graphify . --update` (code-only diffs cost no LLM tokens); ask a question against it with `/graphify query "..."`.

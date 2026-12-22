# Apple platform integration

How Verkéier appears outside its own window: Siri and Apple Intelligence,
Shortcuts, Spotlight, Control Center, the Lock Screen, widgets, Live
Activities and the Home Screen icon.

## Goals

1. Siri answers without opening the app when the answer is short: next
   departures, service alerts, tracking a departure.
2. Every request that does open the app lands on the right screen, also on a
   cold launch.
3. Any stop can be named, not only favourites.
4. Control Center, Lock Screen and Action button reach the main screens in one tap.

## Problems this fixes

| Problem | Fix |
|---|---|
| The app came to the front before an intent saved its request, so the request could wait until the next activation. | Saving a request also signals the running app. |
| `GetNextDeparturesIntent` only read the board the app last saved. | It fetches live, then the timetable, then the saved board. |
| Only favourites could be named and Siri phrases took no stop. | Text search over the timetable; phrases with a stop. |
| A removed favourite stayed in Spotlight. | The index is replaced on each change. |
| Tapping a widget or a departure Live Activity started tracking another departure. | It opens the stop. |
| A tracked departure was forgotten after a relaunch. | The manager picks the running activity up again. |

## What exists

| Area | What | Where |
|---|---|---|
| Requests | Every intent, control, link and quick action saves one `TransitIntentHandoff`; saving signals the running app, and `SheetRouter` opens it | `VerkéierShared/Intents/`, `SheetRouter+Links.swift` |
| Entities | Stops (text search, Spotlight index, the rider's label) and saved commutes | `Features/AppIntents/Entities/` |
| Siri answers | Next departures (spoken, returned as values, and a card with buttons), service alerts, track and stop tracking | `Features/AppIntents/Intents/`, `Snippets/` |
| Siri opens | Stop, directions to a stop, route to a name, commute, nearby stops, search | `Features/AppIntents/Intents/` |
| Phrases | Ten App Shortcuts, the system's limit | `VerkéierShortcuts.swift`, `AppShortcuts.xcstrings` |
| Apple Intelligence | `system.searchInApp` (iOS 27); the stop on screen, also for Handoff | `SearchInAppIntent.swift`, `StopUserActivity.swift` |
| Control Center, Lock Screen, Action button | Track Departure and Departures (choose a favourite), Nearby Stops, Plan Route, Search Stops, Service Alerts | `VerkéierWidgets/Controls/` |
| Live Activities | A tracked departure, and the trip being navigated; buttons; Apple Watch and CarPlay layouts | `VerkéierWidgets/` |
| Widgets | Small, medium, large, and the three Lock Screen sizes | `DeparturesSummaryWidget.swift`, `DeparturesCompactViews.swift` |
| Home Screen icon | Favourites and main screens as quick actions | `HomeScreenQuickActions.swift` |
| Suggestions | Stops opened, departures tracked and commutes planned in the app are donated | `IntentDonations.swift` |
| Discovery | Siri and Shortcuts in Settings; "Verkeier" as an alternative app name | `SettingsScreen.swift`, `Info.plist` |
| Languages | English, French, German, Portuguese, Luxembourgish | the string catalogs |

## Rules

- **Names are contracts.** Saved shortcuts and placed controls keep intent type
  names, entity ids, enum raw values and control kinds. Never rename them.
  Changing a phrase breaks it for whoever says it.
- **Stops are kept by id alone**, and the timetable has no lookup by id. Stops an
  intent found are remembered in `KnownStopStore`.
- **Favourites reach the system through `FavouriteStopMirror`.** Deleting the
  rider's data must clear it, `KnownStopStore` and the donations (`AboutScreen`).
- **Controls never show a time.** The system redraws them when it likes, so a
  departure time would go stale. They show the stop's name.
- **Timetable times are never tracked.** A tracked departure needs live data.
  Navigation is the exception: a trip has to go on without it, so its card shows
  a timetable time in white, and only a live time in green or amber.
- **One Live Activity at a time.** Starting navigation ends departure tracking.
- Strings in `VerkéierShared` need an entry in both the app's and the widgets'
  catalog.

## Checked

On an iPhone 17 simulator, 2026-12-06: all ten shortcuts in the Shortcuts app,
the six controls in the gallery, four of them pressed with the app closed (not
Nearby Stops and Plan Route), quick actions, a Spotlight result, the round and
rectangular Lock Screen widgets, and the buttons of both Live Activities.

Not checked: spoken Siri, Apple Intelligence, Handoff, Apple Watch and CarPlay,
the small and inline widgets, "Delete everything" in About, large text sizes and
VoiceOver, and any language but English.

## Left out on purpose

- **Focus filters:** nothing in the app is worth filtering by Focus.
- **Universal links / `URLRepresentable`:** needs a website the app owns.
- **Visual Intelligence:** needs image matching the app does not have.
- **Push-updated Live Activities and controls:** need a backend.
- **An offline switch in Control Center:** nothing reads the "Offline schedules"
  setting (`AppPreferences.offlineMode`), so it would do nothing.
- **The `maps` schemas:** Apple's documentation does not list the enum cases they
  require. TODO: revisit when it does.
- **Directions from Apple Maps (`MKDirectionsApplicationSupportedModes`):** needs
  a coverage file in App Store Connect. TODO: confirm.

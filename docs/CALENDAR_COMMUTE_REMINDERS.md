# Calendar Commute Reminders

Design for a "time to leave" notification that plans a public transport route
to the location of the user's next calendar event. It uses Verkéier's live data,
which iOS Calendar's own Time to Leave does not use.

Status: **all three phases implemented** (refresh while the app runs,
background app refresh, and opt-in location wakes), 2026-12-10. Background
behaviour is not yet verified on a device. The code is the source of truth where it differs
from this document.

## 1. Goal

When the next calendar event has a location in or near Luxembourg, Verkéier:

1. plans a journey that arrives by the event start, minus a buffer;
2. schedules a notification at the leave-by time, minus a lead time;
3. replaces that notification with fresh live data whenever iOS lets the app
   run, so the notification usually shows current delays and cancellations;
4. opens a recalculated route in the planner when the notification is tapped.

Non-goals: accounts, a backend, server push, writing to the calendar, and
driving or cycling-only times.

## 2. The platform constraint

A local notification's content is fixed when it is scheduled. To show live
data, the app must be running shortly before delivery and replace the pending
request. iOS has **no API to wake an app at a chosen time**. iOS Calendar's
Time to Leave is a system feature and does not have this limit.

| Option | Live at delivery | Verdict |
|---|---|---|
| On-device: schedule, then refresh at every chance to run | Usually, not guaranteed | **Chosen** |
| Server push or a Notification Service Extension | Reliable | Rejected. Needs a stateful backend holding device tokens, event times and destinations. AGENTS.md rules out a backend unless explicitly requested, and it is a privacy cost |
| Push-to-start Live Activity | Reliable | Rejected for the same reason |
| A Shortcuts automation | No | Shortcuts has no calendar-event trigger |

So the product rule is: **the notification is always correct for the moment it
was last refreshed, and says when that was.** It is never worse than a
timetable-only reminder.

## 3. User experience

### Opt-in

Settings → **Calendar Reminders** (off by default):

- Toggle **Remind me when to leave for events**. Turning it on requests
  calendar access, then notification access.
- **Calendars**: choose which calendars to use (default: all).
- **Remind me**: 5 / 10 / 15 / 20 min before leaving (default 10).
- **Arrive early by**: 0 / 5 / 10 / 15 min (default 5).
- **Look ahead**: events starting in the next 2 / 4 / 8 hours (default 4).
- Permission state rows with a jump to Settings, following the existing
  notification permission row (roadmap §8, P2).
- An explanation: calendar data stays on the device, and only the event
  location's coordinates are sent with route requests, as for any route search.

### Notification

Time-sensitive (`interruptionLevel = .timeSensitive`, which needs the
Time Sensitive Notifications capability), with a thread identifier per event.

```
Leave by 08:24 for Dentist
Bus 16 from Gare Centrale at 08:31 · arrive 08:52
Updated 08:12 · 3 min late
```

- The title names the event and the leave-by time, not "leave in X min". The
  delivery time can drift from the planned one, so a countdown can be wrong.
- The body uses the first transit leg: line, boarding stop, departure time and
  arrival time. Walking and transfer durations are rounded up to the next whole
  minute (AGENTS.md convention).
- The last line is the data's freshness: "Updated HH:MM", plus "· N min late",
  "· cancelled, new route" or "· timetable only" when there is no live data.
- Actions: **Open route** (default tap) and **Not going** (suppresses this
  event).

Extra notifications, sent at most once per event:

- **Earlier departure needed**: the refreshed plan's leave-by time moved
  earlier by ≥ 5 min, or the planned trip was cancelled. Sent immediately when
  the leave-by time is close.
- **No route found**: planning failed for an event the user would otherwise
  get a reminder for. Sent once, at the lead time, so the user isn't silently
  left without one.

### Tapping it

Opens a `verkeier://` link that the existing `onOpenURL` → `RootModel.forward`
path handles. `SheetRouter` opens the planner from current location (or the
stored origin) to the event location, set to `.arriveBy(eventStart − buffer)`,
and recalculates with `.forceRefresh`. From there the rider can start the route
and get the existing Live Activity.

## 4. Pipeline

```
Trigger (launch, foreground, BG refresh, location wake, calendar change)
  → CommuteReminderService.refresh()
      → CalendarEventService.nextEvents(window:)        EventKit
      → EventDestinationResolver.resolve(event)          geoLocation / MKGeocodingRequest
      → RouteService.calculateRoute(.arriveBy, .forceRefresh)
      → CommuteReminderPlanner.plan(...)                 pure: pick option, compute times, decide notifications
      → notification centre: replace pending requests
      → CommuteReminderStore: persist state
```

### 4.1 Choosing the event

From the selected calendars, in `[now, now + lookAhead]`:

- skip all-day events, declined events (`participationStatus == .declined`),
  cancelled events (`status == .canceled`) and events the user marked
  Not going;
- skip events with no location;
- only the **first** remaining event gets a reminder. A second event starting
  before the first one ends usually means the user is already there;
- key everything by `calendarItemIdentifier` + start date. That pair is
  stable enough for recurring events and changes when the event moves.

### 4.2 Resolving the destination

1. `event.structuredLocation?.geoLocation` when present (set by Calendar's
   location picker and most invites).
2. Otherwise geocode `event.location` with `MKGeocodingRequest` (iOS 26), with
   the region biased to Luxembourg.
3. Reject places public transport doesn't serve: `TimetableTransitCoverage`
   needs a timetable stop within 1.5 km (`GTFSService.nearbyStops`). This
   covers Luxembourg and whatever border region the feed includes, with no
   hardcoded box.
4. Cache geocoding results by location text in `CommuteReminderStore`, so
   refreshes don't geocode again and background runs stay short.
5. Text that is clearly not a place ("Zoom", "Teams", URLs) fails to geocode or
   falls outside coverage. In both cases there is no reminder.

### 4.3 Choosing the origin

- Use the current location if it is available and less than 10 min old. With
  only When In Use permission (today's setting), that is only true when the
  app is in the foreground.
- Otherwise use the last known location stored by the most recent foreground
  run, and say "from your last location" in the planner when the notification
  is tapped.
- No origin known: no reminder. Show "Open Verkéier once so it knows where you
  are" in Settings.
- Skip the event if the origin is within ~300 m of the destination.

### 4.4 Planning

`RouteService.calculateRoute(from:to:time:.arriveBy(eventStart − buffer),
filters:, realtimeRefreshPolicy:, page:)`, with the user's saved planner
filters.

- Foreground and location-wake refreshes: `.forceRefresh`.
- Background app refresh: `.forceRefresh` if live data is available, otherwise
  `.scheduleOnly`. The notification then says "timetable only".
- Choose the **latest-departing feasible** option that arrives in time
  (`RouteItineraryValidator` already marks infeasible ones). Ties go to fewer
  transfers.
- Leave-by = first leg start (the walk to the first stop). Trigger =
  leave-by − lead time.

`CommuteReminderPlanner` is a pure function: (event, options, now, settings,
previous state) → (pending requests to add or remove, state to persist). It
holds all the time and threshold logic, so it can be tested without EventKit,
UserNotifications or the network.

### 4.5 Scheduling

- One leave request per event: `commute-reminder.leave.<eventKey>`.
  Each refresh removes and re-adds it (same pattern as
  `DepartureReminderService.scheduleLeaveNotification`).
- If the trigger time has already passed but the leave-by time hasn't, send
  immediately.
- If the leave-by time has passed, send nothing and mark the event done.
- When the event changes or is deleted, or the feature is turned off, remove
  every `commute-reminder.*` request it owns.

## 5. Getting runtime before delivery

Each trigger calls the same idempotent `refresh()`. Runs that come close
together are coalesced: skip if the last successful refresh was < 2 min ago,
unless forced.

| Trigger | When it fires | Notes |
|---|---|---|
| App launch and `scenePhase == .active` | Whenever the user opens the app | Most reliable source of fresh data |
| `BGAppRefreshTask` `dev.pedrocordeiro.Verkeier.commuteRefresh` | When iOS decides | Request `earliestBeginDate` ≈ trigger − 20 min. Reschedule after every run. Note: the roadmap says GTFS uses `BGAppRefreshTask`, but there is no `BGTaskScheduler` or `UIBackgroundModes` in the current source, so this adds the first one (`fetch` mode + `BGTaskSchedulerPermittedIdentifiers`) |
| `EKEventStoreChanged` | Calendar edits while the app is running | Replan straight away |
| Significant location change / `CLMonitor` (optional, phase 3) | Leaving home and similar | Wakes the app in the background. **Needs Always location**, which the app doesn't request today. Make it a separate opt-in with its own explanation |
| Live Activity updates | During an active route | Out of scope. The rider is already travelling |

The background budget is short (≈ 30 s for app refresh, a few seconds for
location wakes). The refresh must:

- open the routing dataset lazily and avoid launch-time route preparation;
- time out live data and fall back to the timetable after ~8 s;
- use the cached destination, never geocode on a location wake.

Measure the background path with `xctrace` before shipping. If on-device
planning is too slow for a location wake, re-check only the departures of the
already chosen option's first leg (`LiveTransitService`) and keep the planned
route.

As built in phase 2:

- `.backgroundTask(.appRefresh(...))` on the app's scene runs
  `CommuteReminderService.refreshInBackground(preferences:)`. It uses the last
  foreground origin and an 8 s live-data limit, after which it plans again from
  the timetable (`liveDataTimeout`).
- Every refresh, and going to the background, asks for the next run through
  `CommuteRefreshScheduling` (`BackgroundTaskCommuteRefreshScheduler` in
  production). `CommuteBackgroundSchedule.nextRefresh` picks 20 min before the
  reminder fires, at least 5 min away, or hourly when nothing is planned.
  Turning reminders off cancels the request.
- The app's own `init` (watch sync, intents, services) runs on a background
  launch too. The scene's launch-time route preparation should not, because
  no UI is shown, but this is unmeasured.
- Not yet verified: the simulator refuses `BGTaskScheduler` requests, so the
  background run has only been tested through the service with fakes. Check
  on a device with `_simulateLaunchForTaskWithIdentifier:` from the debugger,
  then profile it with `xctrace`.

As built in phase 3 (location wakes):

- Settings → Calendar Events → **Update When You Move** (off by default,
  `CommuteReminderSettings.updatesWhenMoving`) asks for Always location.
  Settings saved before the key existed still decode.
- `SignificantChangeLocationWakes` (`Services/Location/`) uses
  significant-change monitoring (about 500 m). It needs Always location but
  not the `location` background mode, and relaunches the app if it was not
  running, so the app creates it in `init` and restarts monitoring there.
- `CommuteLocationWakePolicy` monitors only while the leave time of a planned
  reminder is ahead, with reminders on, the opt-in on and Always granted.
  Every refresh, settings change, turning off and authorization change
  re-applies it.
- A wake runs `refreshAfterMove(to:preferences:)` inside a UIKit background
  task: the new location is the origin, live data gets 5 s, and places are
  never looked up (`EventDestinationResolver.resolve(_:allowLookup:)`). An
  event that would need a lookup keeps what is scheduled.
- The phase-gating note above ("ship only if phase 2 data shows reminders go
  out stale") was overridden: it was built on request. It stays opt-in.
- Not yet verified on a device: real wakes, battery use, and whether a full
  route plan fits the wake's time. If not, fall back to re-checking only the
  first leg's departures.

## 6. Code layout

Follows `Screen → Feature Model → Service Protocol → … → Domain Model`.

```
Verkéier/Models/
  CommuteReminder.swift              CalendarEventSnapshot, CommuteDestination,
                                     CommuteReminderState, CommuteReminderSettings
Verkéier/Services/Calendar/
  CalendarEventService.swift         protocol + EventKitCalendarEventService,
                                     UnavailableCalendarEventService, FixtureCalendarEventService
  EventDestinationResolver.swift     geoLocation → geocode → coverage check, cached
Verkéier/Services/Notifications/
  CommuteReminderService.swift       @MainActor @Observable; refresh(), cancelAll()
  CommuteReminderPlanner.swift       pure planning and notification decisions
  CommuteReminderNotificationContent.swift
Verkéier/Storage/
  CommuteReminderStore.swift         UserDefaults (app group) JSON: state, geocode cache
Verkéier/App/
  CommuteBackgroundRefresh.swift     BGTaskScheduler registration and scheduling
Verkéier/Features/Settings/
  Screens/CalendarRemindersScreen.swift
Verkéier/Features/Root/Components/
  CommuteReminderRefresh.swift       refresh on active, first location fix, calendar change
```

As built in phase 1: the planner and event selector share
`CommuteReminderPlanner.swift`, notification building and the tap handler
(`AppNotificationResponder`) live in `CommuteReminderNotification.swift`, and the
words are in `CommuteReminderContent.swift`. The settings screen reads the
`@Observable` service directly, as screens do with `DepartureReminderService`,
so there is no separate settings model.

- `CalendarEventService` returns `CalendarEventSnapshot` values
  (identifier, title, start, end, location text, optional coordinate, calendar
  id, status flags). EventKit types never leave the service.
- `CommuteReminderService` takes its notification centre through the existing
  `DepartureReminderNotificationCenter` protocol. Rename it to a shared name if
  a third client appears.
- DI: add `@Entry var calendarEventService` and
  `@Entry var commuteReminderService` in `AppDependencies.swift`, with
  `Unavailable` defaults. Background tasks can't read the SwiftUI environment,
  so `CommuteBackgroundRefresh` builds the production graph the same way
  `VerkéierApp` does. Share that factory so the two can't drift.
- Notification taps: there is no `UNUserNotificationCenterDelegate` in the
  source today. Add one that turns the response's `userInfo` into a
  `verkeier://plan?...&arriveBy=...&event=...` URL and passes it to the existing
  link handling. The Not going action marks the event in the store.

## 7. Permissions and configuration

| Item | Value |
|---|---|
| `NSCalendarsFullAccessUsageDescription` | "Verkéier reads the time and location of your upcoming events to tell you when to leave by public transport. Calendar data stays on this iPhone." |
| Request | `EKEventStore.requestFullAccessToEvents()` (write-only access can't read events) |
| Notifications | Existing `.alert, .sound, .badge` + Time Sensitive Notifications capability |
| Background | `UIBackgroundModes: fetch`, `BGTaskSchedulerPermittedIdentifiers: [dev.pedrocordeiro.Verkeier.commuteRefresh]` |
| Location (phase 3) | `NSLocationAlwaysAndWhenInUseUsageDescription`, requested only from the **Update When You Move** toggle. Significant-change monitoring needs no `location` background mode |
| App Review notes | Explain why the app needs full calendar access and that nothing leaves the device besides route coordinates |

## 8. States and edge cases

| Case | Behaviour |
|---|---|
| Calendar access denied or limited | Feature off, Settings shows a "Turn on in Settings" row |
| Notifications denied | Same, with its own row |
| Offline / proxy unset | Timetable plan, "timetable only" line |
| Feed not installed yet | No reminder. Settings says routes are still being prepared |
| No route arrives in time | "No route found" notification once (§3) |
| Event moved | New key: old requests removed, new plan |
| Event deleted or declined | Requests removed on the next refresh |
| Back-to-back events | Only the first one gets a reminder (§4.1) |
| Travel abroad | Destination outside coverage, no reminder |
| Device time zone change | Plan with absolute `Date`s. Use a `UNTimeIntervalNotificationTrigger` computed at schedule time, or a `UNCalendarNotificationTrigger` including `.timeZone` |
| Low Power Mode / Background App Refresh off | Fewer refreshes. Settings shows "Background App Refresh is off: reminders may use older data" |
| Active route already started for this destination | Skip the reminder |

## 9. Tests (Swift Testing)

No live network, EventKit or notification centre. Use fixtures and fakes.

- `CommuteReminderPlannerTests`: trigger time and leave-by time, choosing the
  latest feasible option, buffer and lead time, send-now when the trigger
  has passed, skip when the leave-by time has passed, earlier-departure threshold
  (fires once), cancellation replanning, back-to-back events, rounding walking
  minutes up in the text.
- `EventDestinationResolverTests`: prefers `geoLocation`, geocoding cache hit,
  outside-coverage rejection, non-place text, with a fake geocoder.
- `CalendarEventFilteringTests`: all-day, declined, cancelled, no location,
  suppressed, look-ahead window, calendar selection.
- `CommuteReminderServiceTests`: replacing pending requests by identifier,
  removing everything on disable, coalescing runs, with the fake notification
  centre and `FixtureCalendarEventService`.
- `CommuteReminderNotificationContentTests`: title and body per state
  (live, late, cancelled, timetable only).
- Previews: `CalendarRemindersScreen` in all permission states via
  `previewEnvironment`.

## 10. Phases

1. **Foreground only.** Calendar service, resolver, planner, notification
   content, settings screen, tap handling. Refresh on launch, on foreground and
   on `EKEventStoreChanged`. Useful by itself: a timetable-correct reminder,
   refreshed whenever the app is opened.
2. **Background app refresh.** `BGAppRefreshTask` registration, shared
   production dependency factory, time limits, `xctrace` check of the
   background path.
3. **Location wakes (optional).** Always-location opt-in and `CLMonitor` or
   significant change. Ship only if phase 2 data shows reminders often go
   out stale.

Each phase is a separate commit series with its tests. Update
`FEATURE_ROADMAP.md` §6 and `APPLE_INTEGRATION.md` when a phase lands.

## 11. Open questions

- Should the reminder offer a bike-share or walking-only option when the best
  transit option needs no vehicle?
- Should the user's saved commute presets (home and work) be used as the origin
  when no recent location is known, instead of skipping?
- Is a reminder for the *return* journey (event end → home) worth a later
  phase?

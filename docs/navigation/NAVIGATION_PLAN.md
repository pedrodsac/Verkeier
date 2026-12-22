# Navigation

Plan for step-by-step guidance along a route: walking turns, boarding, riding,
getting off, changing and bikes, in the app and in the Live Activity.

Status: **built, not yet tried outside** (22 December 2026). Phases 1 to 5 are done
and checked in the simulator. Phase 0's recordings and Phase 6 need real trips.
Start appears in every build, because the app is not released yet. Do Phase 6
before the first release.

- Designs: [interactive canvas](https://claude.ai/artifact/Jn5uCVJB8gBkAYJhtBbWir)
  (private to the owner), with picture copies in `docs/design/navigation/`.
  Design names in this document, such as `WalkTurn` or `LA-Board`, are the
  artboard names on the canvas.
- Kept for later: `later/BIKE_TURN_BY_TURN.md` and `later/WATCH_NAVIGATION.md`.

## 1. Decisions

| Topic | Decision |
|---|---|
| Main screen | Changes with the step. Walking shows a large map and the next turn. On board, the map shrinks and the stop list takes over. |
| Leaving the screen | Navigation shrinks to a bar over the normal app. Tapping it returns. |
| Disruptions | The app finds the best alternative and offers it with its arrival time. One tap switches, also from the Live Activity. |
| Alerts | Sound and vibration through the Live Activity at key moments. **Nothing is spoken.** |
| Lock Screen | One instruction, as large as possible. No "then" line, no arrival time, no progress bar. |
| Bikes | Guided from station to station, without announced turns. Turn-by-turn is planned separately. |
| Apple Watch | Mirrors the Live Activity. A full watch app flow is planned separately. |
| Early start | Guidance starts at once, however far away departure is. |
| Selected route | Keep the app's existing screen. Start goes at the top right of its navigation bar. |

Out of scope: speech, a backend, push updates, accounts, driving directions, and
a moving vehicle on the map (no vehicle position feed exists).

### Assumptions to confirm or change

These were not asked about. Each is easy to reverse.

1. Starting navigation stops departure tracking, so Verkéier shows one Live
   Activity at a time.
2. A wrong turn on foot recalculates silently. It is not a "disruption" and
   shows no question.
3. All four alert types are on by default.
4. If Live Activities are switched off, alerts arrive as time-sensitive
   notifications, if the rider allows notifications.
5. A finished or ended trip is deleted from the phone. There is no trip history.

## 2. What was verified, and what was not

Checked on 21 December 2026 with the routing data already in the app
(`luxembourg-walking-tiles.tar`, Valhalla through `valhalla-mobile` 0.6.3), in
the iPhone 18 Pro simulator.

| Finding | Evidence | Consequence |
|---|---|---|
| Turn-by-turn works offline today | One walk takes 1.3 to 2.4 ms after a 118 ms first call | No new data, server or cost |
| Many instructions are tiny | 600 random walks in Luxembourg City, Kirchberg, Esch and Junglinster: 44% of instructions cover less than 35 m | Quick turns must be joined. This cuts the median walk from 7 turns to 4, and the longest from 26 to 14 |
| Most have no street name | 67% of instructions; 81 of 600 walks have no name at all | Every sentence needs a version without a name |
| Crossings are only in the English sentence | "Turn left onto the crosswalk". There is no field for it, and the crossed street is not named | The step says "Use the crossing" and never names the street |
| Stairs and lifts are reported | Types 40 (188 times) and 39 (20 times) | Both have their own symbol |
| No Luxembourgish sentences | The engine falls back to English for `lb-LU` | The app writes its own sentences in all five languages |
| Bike routing works on the same data | 4.4 km in 7.6 ms, with cycle paths and turns | See the bike plan |
| Every stop of a ride is available | `TripDetailService` returns coordinates, live times and platforms per stop, and joined lines | The on-board screen needs no new data source |

**Not verified. All of this needs a real iPhone, and Phase 0 exists to settle it:**

- how often iOS lets the app update a Live Activity in the background. This
  decides how live "80 m" can be on the Lock Screen;
- location quality inside trams, trains and buses, and in the Pfaffenthal area;
- how a Live Activity alert sounds and feels on iPhone and on Apple Watch;
- whether a Live Activity button works without unlocking the phone;
- battery use.

## 3. Screens

One black panel holds the current instruction everywhere. It always reads in
the same order: **one large value, what to do, where.** It turns the line's
colour only when the rider must act now: "Board now" and "Next stop".

| State | Design | Large value | Leaves when |
|---|---|---|---|
| Selected route | `Main` | none | Start is tapped |
| Location missing or imprecise | `LocationNeeded` | none | Allowed, or "Start without location" |
| Walk, turn ahead | `WalkTurn` | Distance to the turn | The turn is passed |
| Walk, two quick turns | `WalkShortTurns` | Distance to the first | The second is passed |
| Walk, stop in sight | `WalkArrivingStop` | Distance to the stop | At the stop |
| Walk, wrong turn | `WalkReroute` | Distance on the new path | Shown for 8 seconds |
| Waiting | `Waiting` | Departure time | 60 seconds before departure |
| Board now | `BoardNow` | "Board now" | On board |
| On board | `OnBoard` | Stops left | One stop left |
| Get off next | `GetOffNext` | "Next stop" | Off the vehicle |
| Same vehicle, new number | `StayOn` | "Stay on" | The number has changed |
| Changing | `Change` | Distance to the turn | At the next stop |
| Bike | `BikePickup`, `BikeRide`, `BikeDockFull` | Distance to the station | Bike taken or returned |
| Last walk | `WalkLast` | Distance to the turn | At the destination |
| Arrived | `Arrived` | "You're here" | Done, or after 5 minutes |
| Will miss a connection | `MissedConnection` | Stops left, late | A choice is made |
| Ride cancelled | `Cancelled` | The struck-out time | A choice is made |
| Stayed on too long | `MissedStop` | "Next stop" | Off the vehicle, or "I'm not on this tram" |
| Weak signal | `WeakSignal` | The turn, no distance | Good location again |
| No connection | `Offline` | Timetable time | Live data again |
| No location | `NoLocation` | Departure time | Back and Next buttons |
| Around navigation | `MapMoved`, `AllSteps`, `Minimised`, `EndConfirm`, `Settings` | | |
| Variants | `WalkTurnDark`, `OnBoardDark`, `LargeText`, `Landscape`, `iPad` | | |

**Selected route is the app's existing screen, `RouteTimelineScreen`.** Its summary
card, timeline and Share button do not change. The only addition is a Start button
on the right of the navigation bar, which is empty today. There it stays visible at
both sheet heights and while the timeline scrolls. It is a prominent toolbar button
in the app's tint. The French title is the longest, so check that title and button
fit together there and at the largest text size.

Rules that hold on every navigation screen:

- **Clock times, not countdowns, for departures.** "14:16" is still right if an
  update is late. "4 min" is not.
- **Time colours** match the rest of the app: green on time, amber late, red
  cancelled, white or black without live data. The words say it too.
- **Line badges** use darker shades than `TransportMode.tint`. White on system
  orange has a contrast of about 2.2:1; the tram badge uses `#C2500A`.
- **Never show a distance the app does not know.** Weak signal hides it.
- The bottom sheet shows the next ride with the minutes to spare, arrival time,
  minutes left and End.
- The map button opens the whole route with All steps. Dragging the map shows
  "Follow me".
- If no alternative exists, the problem sheet says "No other route found" and
  offers "Keep my route" and "See other routes".
- "Turn on" in `LocationNeeded` asks for precise location for this trip. If
  location is denied, it becomes "Open Settings".

## 4. Live Activity

Designed as Lock Screen, expanded island, compact, minimal, and Apple Watch and
CarPlay.

| Moment | Designs |
|---|---|
| Walking | `LA-Turn`, `LA-ShortTurns`, `LA-Straight`, `LA-StopAhead`, `LA-LastWalk` |
| Waiting | `LA-Board`, `LA-Late`, `LA-Timetable`, `LA-Platform`, `LA-BoardNow` |
| Riding and changing | `LA-Ride`, `LA-NextStop`, `LA-StayOn`, `LA-Change` |
| Bikes | `LA-BikeTake`, `LA-BikeRide`, `LA-BikeFull` |
| Problems | `LA-Missed`, `LA-Cancelled`, `LA-Passed`, `LA-NoGPS`, `LA-Stale` |
| End | `LA-Arrived` |

### Limits set by iOS

- 160 pt high at most. All Lock Screen cards measure 153 pt or less in the
  designs, and all expanded islands 156 pt or less.
- The Dynamic Island background is always black. Only the Lock Screen card takes
  the line's colour. The island uses an amber value and `keylineTint`.
- Attributes and state together stay under 4 KB.
- It must start while the app is open, runs for 8 hours at most, and cannot read
  location or the network itself. The app sends every change.
- Compact views can be narrower in landscape, on iPhone Duo, and on iPhone 18
  Pro beside another activity (`isDynamicIslandLimitedInWidth`). They then show
  the short value alone.

### When it updates

| Change | Sent |
|---|---|
| New step, platform, time or problem | At once |
| Distance only | When the rounded value changes, at most every 8 seconds (tuned in Phase 0) |
| Nothing | Every 45 seconds, to move the stale date |

Rounding: 10 m steps below 300 m, 50 m steps to 1 km, then 0.1 km. Below 20 m
the distance disappears and the turn itself becomes the value. Imperial units
use 50 ft steps to 1,000 ft, then 0.1 mi.

`staleDate` is 90 seconds after each update, the same as departure tracking.
When stale, distances disappear and `LA-Stale` shows the departure time and
"Open Verkéier to continue".

### When it alerts

| Setting | Alerts |
|---|---|
| Turns | 25 m before each turn. Joined turns alert once |
| Boarding | 60 seconds before departure when at the stop. Platform changes |
| Your stop | Leaving the second-to-last stop. On longer gaps, 1.2 km or 90 seconds before, whichever comes later |
| Problems | Missed connection, cancellation, passed stop, full return station |

Each event alerts once and is remembered across a relaunch. While the
navigation screen is open, the app plays the same moment as a haptic and a
short sound instead of an `AlertConfiguration`.

### Buttons

`LA-Missed`, `LA-Cancelled` and `LA-BikeFull` have two buttons: take the
alternative, or keep. Both are `LiveActivityIntent`s that carry the
alternative's id, so a late tap on an old offer does nothing. Tapping elsewhere
opens the navigation screen.

A trip has to continue without live data, so `LA-Timetable` shows the time in
white. `APPLE_INTEGRATION.md` lists this as an exception to "Timetable times are
never tracked".

## 5. How the app knows which step you are on

One pure function decides everything:

```swift
nonisolated enum NavigationEngine {
    static func reduce(
        _ state: NavigationState,
        _ event: NavigationEvent
    ) -> (state: NavigationState, effects: [NavigationEffect])
}
```

Events are a location, a clock tick, a new path, fresh live times, stop details,
an alternative, or a rider's tap. Effects are requests such as "load a walking
path", "find an alternative", "alert", or "change location accuracy". The engine
does no networking, reads no clock and has no UI, so every rule below is a unit
test.

All numbers live in one `NavigationTuning` value. They are starting points, to be
corrected with recorded trips from Phase 0.

### Walking

- Each walk gets a fresh path from the rider's position when it starts. It does
  not reuse the planner's line.
- The position is matched to the path within 30 m, and progress never jumps
  backwards by more than 20 m.
- **Off the path:** more than 40 m plus the location's own error, for 3 fixes in
  a row and at least 8 seconds. A new path is then calculated on the phone.
- **Facing the wrong way** at the start by more than 120° shows "Turn around".
- **At the stop:** within 35 m of the boarding stop, or 25 m of path left.
- **Weak signal:** error above 65 m, or no fix for 15 seconds.
- Time to spare is departure minus remaining walk, using the app's existing
  `WalkingDurationCalibration`. If it falls below minus 60 seconds for 45
  seconds, the walk itself raises "You'll miss T1".

### Boarding

- "Board now" starts 60 seconds before the live departure.
- **On board:** at least 120 m from the stop, within 60 m of the ride's line,
  faster than 15 km/h for 2 fixes, no earlier than 90 seconds before departure.
  A vehicle in traffic may never get that fast, so 300 m along the line at more
  than 8.5 km/h on average since the stop also counts. "I'm on board" does the
  same at once.
- **Still at the stop 2 minutes after departure:** if live data now gives a later
  time, return to waiting. If it reports the vehicle has left, offer the next
  one. Without live data, wait until 5 minutes, then offer the next one.
- **Without usable location,** the clock decides, and the rider can correct it.

### Riding

- Position is matched to the run's line from `TripDetailSnapshot`. A stop counts
  as passed 30 m after it.
- When location error is above 100 m, the live stop times decide instead, and the
  map follows the stop they reached. The next good position corrects a count that
  ran ahead of a late vehicle, and "Next stop" comes again at the right moment.
- Joined legs (`continuesInSeatFromTripID`) are one ride with one stop count.
  `StayOn` appears at the last stop before the number changes.
- **Off the vehicle:** within 80 m of the stop and slower than 7 km/h, or on the
  next walking path and more than 40 m from the line. "I got off" does the same.
  The next walk starts at the rider, or at the stop when the last position is
  older than 15 seconds.
- **Passed the stop:** more than 150 m beyond it on the run's line and faster than
  15 km/h. "I'm not on this tram" undoes it.
- **Stop times and delays** come from two requests. When the delay changes, every
  stop ahead moves with the arrival at once. Stops already passed keep their time.

### Not on the ride

- **In another vehicle,** while waiting or riding: more than 200 m plus the
  location's own error from the ride's line, faster than 15 km/h, for 15 seconds.
  The screen says "Get off". It cannot be noticed while both lines share a street,
  and not for a line without a drawn shape.
- **Off too early:** the vehicle stopped, and for 60 seconds the rider was never
  faster than 8.5 km/h, but got more than 100 m away. Slower than 0.5 m/s is a
  traffic jam. Between two stops, the rider must also be off the line.
- Starting on foot from the first stop means the rider never got on.
- Stops are not counted meanwhile, and nothing else about this ride is announced.
- It ends when the rider is back at the boarding stop, rides along the line again,
  or taps "I'm on bus 211".

### Bikes

- **The ride's line comes from bicycle routing**, also in the planner. It used to
  be a walking path, and walking paths here often use stairs (188 stair
  instructions in 600 walks). No bicycle setting avoids short stairs, so a path
  with stairs is searched again without them. Announced turns are left for later.
- Taken: more than 100 m from the station and faster than 9 km/h, or a tap.
- Returned: within 40 m of the station and still for 20 seconds, or a tap.
- Free bikes and docks refresh every 60 seconds. If the count is unknown, the
  screen says so and does not guess. "Full" needs a reported zero.
- A station without bikes shows its zero in amber. No other station is offered,
  only when the return station is full.

### End

- Arrived: within 30 m of the destination, or 20 m of path left.
- A trip with no progress ends by itself 60 minutes after its planned arrival.

## 6. When something goes wrong

1. **Detect.** Cancelled leg, spare time below minus 60 seconds in two refreshes
   in a row, passed stop, missed ride, off too early, another vehicle, or full
   station. Spare time between 0 and 2 minutes only turns amber.
2. **Search** with the existing `RouteService`, using the rider's transport
   settings:
   - on foot or waiting: from the current position, now;
   - on board, next connection lost: from the stop where they get off, at the
     live arrival time;
   - passed the stop: from the next stop of the same run;
   - off too early: from the current position, now;
   - in another vehicle: from where the rider gets off, once they are slow for 10
     seconds. Driving on takes the offer back.
3. **Choose** the earliest arrival. On a tie, fewer changes. Drop anything that
   repeats the problem.
4. **Offer** it with its arrival time and the difference from the old one.
5. **Switch** by keeping the finished and current legs and replacing the rest.
6. **Keep my route** silences that problem until it changes by 3 minutes or
   affects another ride.

Searches run on the phone and work offline with timetable times. A newer search
always cancels an older one.

## 7. Code

```
VerkéierShared/Navigation/        app and widgets
  NavigationActivityAttributes    what the Live Activity gets: finished text only
  NavigationCard                  the text and symbol of one card
  NavigationGlyphView             symbols, line badges and colours, on both sides
  NavigationIntents               the two Live Activity buttons
Verkéier/Models/Navigation/
  NavigationTrip, NavigationRide  the route as steps; joined lines are one ride
  NavigationState                 where the rider is now, Codable
  PathGeometry, WalkGuidance      distance along a line, turns, street names
  NavigationInstruction           symbol, value, sentence, place, tone, spoken text
  NavigationProblem               what went wrong, and the offer
  NavigationSheetContent, NavigationMapState   what the card and the map show
Verkéier/Services/Navigation/
  NavigationEngine (+Walking, +Riding, +Biking, +Problems)   section 5
  NavigationTuning                every threshold
  NavigationGuidanceService       runs the trip: location, paths, live times, saving
  NavigationInstructionComposer (+…)   all sentences, for screen, card and VoiceOver
  NavigationText, NavigationFormat     strings and units (`Navigation.xcstrings`)
  NavigationRerouter              section 6
  NavigationRideDetailsBuilder    stop times and later stops of a run
  WalkGuidanceBuilder             joins quick turns, picks symbols
  NavigationMapBuilder            lines, turn arrow and camera
  NavigationLocationService       Core Location behind a protocol
  NavigationActivityPace          when a Live Activity update is worth sending
  NavigationFeedback, NavigationPresenting   haptic, sound, notifications
Verkéier/Storage/NavigationTripStore         the trip under way, one JSON file
Verkéier/Features/Navigation/     model, screens and components
Verkéier/Features/LiveActivities/NavigationActivityPresenter
Verkéier/Features/Map/Components/ NavigationMapContent, NavigationMapCamera
Verkéier/Features/Sheet/Models/   SheetRouter+Navigation
Verkéier/App/
  NavigationGuidanceSetup         connects the service at launch
  SimulatorNavigationPlayer       plays a planned route in the simulator, section 11
Verkéier/Services/NavigationSimulation/, Verkéier/Features/NavigationSimulation/
                                  made-up trips for every situation, section 11
VerkéierWidgets/NavigationActivityWidget
```

**`NavigationGuidanceService`** is created once in `VerkéierApp.init`. It does not
depend on a view, because Live Activity buttons and background location reach it
when no screen exists. It owns the trip, performs the engine's effects and reports
each change to `NavigationModel`.

**`NavigationModel`** is in `FeatureModels`. It turns the state into what the
screens show, and holds screen state: minimised, camera, open sheet.

**One composer** writes the sentences for the panel, the Live Activity, VoiceOver
and All steps, so they cannot disagree. The widget only lays out finished text.

**The same map** stays on screen. `MapScreen` shows the panel and the card over it.
While navigation is open the main sheet is closed, and the card is the app's own
view instead of a system sheet: the landscape and iPad designs put it beside the
map, which a system sheet cannot do.

**Walking turns** use a second Valhalla request with instructions switched on. The
planner keeps its small request, so search speed does not change. The English
sentence is read for one thing only: whether it contains "crosswalk". A test
guards that, and without it the step becomes a normal turn.

**Live refresh** reuses `RouteRealtimeService` for the whole route and
`TripDetailService` for the current ride: every 30 seconds while riding or within
10 minutes of a departure, otherwise every 60. After 90 seconds without success
the screen says so. A new timetable is not installed during a trip.

**Saving.** The trip is stored after every step change, with
`.completeFileProtectionUntilFirstUserAuthentication` so a locked phone can still
read it. After a relaunch, navigation resumes if the trip can still be going.

## 8. Permissions and privacy

- **"While Using the App" is enough.** Navigation starts with the app open, so
  Core Location may continue in the background. "Always" is not requested.
- `location` in `UIBackgroundModes` is needed. Without it,
  `allowsBackgroundLocationUpdates = true` crashes the app.
  `InfoPlistTests` checks it.
- Set `pausesLocationUpdatesAutomatically = false` and hold a
  `CLBackgroundActivitySession` during a trip only. iOS shows its location
  indicator.
- `Info.plist` also has the temporary precise location purpose, and a
  "While Using" text that mentions guidance.
- Position, paths and new routes stay on the phone. Live times are requested by
  trip, never by position. `LocationNeeded` promises this, so nothing in this
  feature may send a position to a server.
- "Delete local data" also deletes the saved trip.

Location accuracy follows the step, to save battery:

| Step | Accuracy | Distance between updates |
|---|---|---|
| Walking, on a bike | Best | Every position |
| Waiting | 10 m | 15 m |
| Riding, more than 3 km and 4 minutes from the stop | 100 m | 50 m |
| Riding, closer | 10 m | 25 m |
| Your stop is next | 10 m | Every position |
| Arrived | Off | |

Goal: 10% battery or less per hour with the screen off. Phase 0 measures whether
this is realistic.

## 9. Language and accessibility

- Each sentence is a whole string in the String Catalog, with one version with a
  street name and one without. Never join fragments: German and Luxembourgish
  change the word order.
- Stop names and directions use `stationDisplayName(hidingLocality:)`. Do not use
  `headsignDisplayName` here: its capitals are for line signs and are hard to read
  inside a sentence.
- Reuse the existing "Platform" strings.
- VoiceOver reads the panel as one element, for example "In 80 metres, turn left
  onto Rue Michel Rodange". It announces new steps, not each distance change.
- Largest text sizes follow `LargeText`: the next ride and arrival stay visible,
  secondary lines go.
- With Reduce Motion, the map moves without animation.
- Colour is never the only sign. Late and cancelled are also written.

## 10. Phases

Each phase ends in something that works and is tested. A ticked item was checked in
a test or in the simulator. Open ones need a real iPhone.

### Phase 0: Try it on a real iPhone

A debug-only recorder that saves location, speed and accuracy to a file, plus a
bare Live Activity with a changing number.

- [ ] Record a walk, a T1 ride, a bus ride and a train ride, phone locked.
- [ ] Measure how often the Live Activity really changes when updated every 1, 5
      and 10 seconds.
- [ ] Try the alert on iPhone and Apple Watch, with sound on and off.
- [ ] Try a button from the locked screen.
- [ ] Measure battery for an hour.

**Decides:** the update interval and rounding, the thresholds in section 5, and
whether rides can rely on location or need the clock. If updates come through
less often than every 15 seconds, use 25 m steps and alert at 40 m.
The recordings become test fixtures. Remove home addresses from them first.

### Phase 1: The logic, without screens

`WalkGuidance`, `PathGeometry`, `WalkGuidanceBuilder`, `NavigationEngine` and the
composer in five languages.

- [x] Every state in section 3 is reached in a test, and every rule in section 5
      has one.
- [ ] Each recorded trip replays from start to arrival with the right steps.
- [x] No sentence is missing in any language, with or without a street name.

### Phase 2: The navigation screen

Start, panel, sheet, following map, All steps, shrinking, ending, resuming.
App open only.

- [x] Selected route looks the same as before, apart from Start.
- [x] Full trips run in the simulator with the trip player: tram, two buses with a
      change, and a bike.
- [x] Shrinking and returning keeps the map and the step.
- [x] Closing and reopening the app resumes the right step.
- [x] Dark, largest text and landscape work. The app is for iPhone only, so an iPad
      shows the phone's screen in a window and the iPad design is not used.

### Phase 3: Background and Live Activity

Background location, all states in section 4 except problems, alerts, settings.

- [ ] A real walk and tram ride with the phone locked needs no unlocking.
- [ ] Every alert arrives once, at the right moment.
- [x] A trip with two buses runs in the simulator with the phone locked, to arrival.
- [x] Location stops at once when the trip ends.
- [x] Removing the Live Activity does not end the trip.

### Phase 4: Problems and new routes

Section 6, offline, weak signal, no location, Live Activity buttons.

- [x] Delay, cancellation, platform change, passed stop and missed bus each
      replay from a fixture and end in the right offer.
- [x] Switching from the Lock Screen changes the route in the app.
- [x] Without a connection it keeps guiding, in a test. Not tried in airplane mode.

### Phase 5: Bikes and finishing

Bike states, bicycle lines, VoiceOver, Reduce Motion, translations, docs updated.

- [ ] A speaker of each language has read the German, French, Luxembourgish and
      Portuguese sentences. Claude wrote them.
- [x] No bike line in 600 random rides uses stairs.
- [ ] VoiceOver completes a trip without looking. Every control has a label and new
      steps are announced, but nobody has listened to it yet.
- [x] Contrast is at least 4.5:1 for text in light and dark.
- [x] `ARCHITECTURE`, `APPLE_INTEGRATION`, `PRD` and `FEATURE_ROADMAP` match.

### Phase 6: Field test

At least ten real trips: train, tram, bus, a joined line such as 7 to 25, a bike,
rain, rush hour, and one deliberate mistake of each kind. Fix the thresholds from
recordings, not from memory.

## 11. Tests

Swift Testing, beside the existing suites. No live network.

| Suite | Covers |
|---|---|
| `PathGeometryTests` | Matching a position to a line: loops, parallel streets, jumps |
| `WalkGuidanceBuilderTests` | Joining turns, crossings, no names; real walks; 600 random bike rides without stairs |
| `NavigationEngineWalkTests`, `...RideTests`, `...BikeTests` | Section 5, alerts once each |
| `NavigationEngineOffRideTests` | Off too early, another vehicle, and what must not look like it |
| `NavigationProblemTests`, `NavigationReroutingTests` | Section 6, joining old and new legs |
| `NavigationRideDetailsTests` | Stops and live times of a ride, joined lines |
| `NavigationInstructionComposerTests` | Every sentence in five languages, rounding, units |
| `NavigationSheetAndMapTests`, `NavigationModelTests` | Sheet, map, shrinking, All steps |
| `NavigationGuidanceServiceTests` | Whole trips from a made-up walk and ride, screen off, relaunch, alerts, offline |
| `NavigationActivityStateTests` | Under 4 KB with the longest real names, how often it updates, stale content |
| `NavigationTripStoreTests` | Saving, resuming, unreadable files |
| `InfoPlistTests` | What navigation needs from `Info.plist` |
| `NavigationSimulationTests`, `NavigationSimulatorTests` | 29 whole trips, each with what must appear and in which order |

Still missing: `NavigationReplayTests`, with trips recorded in Phase 0.

### The simulator

`SimulationScenario` describes a situation as data: a trip, what happens on it, and
the moments the rider has to see. `SimulationRun` plays it second by second with the
real `NavigationGuidanceService`, engine, rerouter and composer. Only `SimulatedWorld`
(times, platforms, docks) and `SimulatedRider` (positions) are made up. The app shows
the same scenarios the tests check. See
[Watching every situation](FIELD_TEST.md#watching-every-situation-without-going-outside).

One test fails when a phase, problem, turn, notice, alert or rider action is never
shown. Whoever adds one adds a scenario for it too.

The code is inside `#if DEBUG || targetEnvironment(simulator)`, because the scheme
runs tests in the Release configuration.

## 12. Risks

| Risk | What we do |
|---|---|
| iOS limits Live Activity updates, so distances lag | Phase 0 first. Larger steps, earlier alerts, clock times where possible |
| Poor location in vehicles | Live stop times take over. Buttons to correct |
| Waiting beside a road looks like boarding | Needs distance, line, speed and time together |
| A timetable update replaces trip ids mid-trip (`obsoleteFeed`) | Do not install a new timetable during navigation |
| Too many alerts on winding paths | Joined turns, and a Turns setting |
| "Board now" when the vehicle is late but not reported | It appears by time, not by seeing the vehicle. Falls back after 2 minutes |
| Rider force-quits the app | Guidance stops, as iOS requires. The Live Activity goes stale and says so |
| Street data is wrong or missing | Sentences without names. The map always shows the line |
| More requests to the relay | One per remaining ride per refresh. Check limits before release |

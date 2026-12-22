# Later: full navigation on Apple Watch

Status: **not planned for now** (21 December 2026). Apple Watch mirrors the Live
Activity from iPhone. This document keeps what is needed for a real watch flow.

Read `../NAVIGATION_PLAN.md` first. This reuses its engine and sentences.

## Why it would be worth it

The mirrored Live Activity shows the instruction and alerts, but every alert feels
the same. watchOS has separate taps for **turn left, turn right and new step**
(`navigationLeftTurn`, `navigationRightTurn`, `navigationGenericManeuver`). They
only work while a watch app runs its own continuous background location session.
With them, a rider can follow a walk without looking at anything.

## What exists

| Part | Where |
|---|---|
| Asking iPhone for a route to a favourite stop | `WatchTripRequest`, `WatchTripPlanner`, `PhoneWatchSync` |
| Showing the route, with the step taken from the clock | `WatchRoute`, `RouteScreen`, `RouteNowCard` |
| Location, and departures without iPhone | `WatchLocationService`, `RelayWatchDepartureService` |

Missing: starting navigation from the watch, following location during a trip,
turns, sending changes during a trip, and background running.

## Two ways to build it

| | A. iPhone leads | B. Watch leads |
|---|---|---|
| Route, turns and new routes | iPhone, sent to the watch | On the watch |
| Works without iPhone nearby | No | Partly |
| Size | Small | Large. The timetable is on iPhone and the walking data alone is 40 MB |

**Recommended: A, with one difference.** iPhone plans, detects problems and finds
new routes. The watch receives the path and its turns once per leg and follows
them with its own location. It then gives the turn taps on time, and keeps going
for the current leg if iPhone is out of reach.

## Screens to design

1. **Now:** symbol, large value, sentence. The same order as the Live Activity.
2. **Map:** the path and position, turning with the rider.
3. **On board:** stops left, next stop, arrival.
4. **Steps:** the whole trip, scrolled with the Digital Crown.
5. **Problem:** the new route and arrival, Take it or Keep.
6. **iPhone out of reach:** the last known step and the timetable time.
7. **Always On:** the value and symbol only, dimmed.
8. A complication and Smart Stack card for the current step.

## What to build

1. **Share the logic.** Move `NavigationEngine`, `PathMatcher`, `NavigationTuning`,
   the composer and their models to `VerkéierShared/`. They have no UI and no
   networking, so this should be a move, not a rewrite. Keep that true while
   building the main plan.
2. **Messages:** trip started, leg path and turns, step changed, live times,
   problem, choice made, ended. Give each trip a version number so an old message
   never overwrites a newer one. Use `sendMessage` when reachable and application
   context otherwise.
3. **Who decides the step.** Only one device may. iPhone leads. The watch may move
   ahead on turns inside a walk, and iPhone confirms.
4. **Background running.** Add the location background mode to the watch target and
   start the session in the foreground.
5. **One alert, not two.** While the watch app is guiding, iPhone sends its Live
   Activity updates without an alert.
6. **Opening the watch app** from the mirrored Live Activity needs `Supports Launch
   for Live Activity Attribute Types` in the watch target.

## Check before starting

- [ ] Battery for a one-hour trip on the oldest supported watch.
- [ ] Whether the three turn taps are easy to tell apart on the wrist.
- [ ] How late messages arrive with the phone in a bag.
- [ ] watchOS 10 against newer versions. The watch app supports watchOS 10.

## Done when

- A 20-minute walk with three turns works without looking at either device.
- Losing iPhone mid-walk does not stop guidance for that walk.
- No moment ever causes an alert on both devices.

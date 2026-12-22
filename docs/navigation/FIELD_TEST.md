# Navigation field test (Phase 0)

What only a real iPhone can answer before navigation can be trusted: how often
iOS really redraws a Live Activity, how good location is inside vehicles, how
alerts feel, whether buttons work while locked, and what it costs in battery.

The tool is in **Settings → Debug → Navigation field test**. It exists only in
Debug builds.

## Install it

1. Connect the iPhone and choose it as the run destination in Xcode.
2. Run the `Verkeier` scheme. The Run action uses the Debug configuration.

Two things to know first:

- It replaces the Verkéier that is installed now, because it has the same
  identifier. Favourites and settings stay. Run the scheme `Verkeier (Release)`
  afterwards to go back.
- A Debug build plans routes much more slowly. Plan the trip before you leave.

Allow location "While Using the App" with Precise on, and choose "Allow" the first
time the Lock Screen asks about Live Activities.

## The trips

Leave **Update** on "1, 5, 10 s in turn". It changes every 3 minutes, so a trip
needs at least 9 minutes to measure all three.

| Trip | Length | Set "Travelling by" |
|---|---|---|
| A walk with several turns, some between tall buildings | 10 min | Walking |
| T1, including the Pfaffenthal area if possible | 10 min or more | Tram, once on board |
| A bus | 10 min or more | Bus, once on board |
| A train | 10 min or more | Train, once on board |

On each trip:

1. Tap **Start test**, lock the phone and put it away.
2. Tap **Mark** on the Lock Screen when you board and when you get off, without
   unlocking. The number on the button goes up when it worked.
3. Once per trip, tap **Alert in 10 s** and lock the phone again. Try it once with
   sound on, once on silent, and once with the phone locked and the watch on your
   wrist. Note what you heard and felt.
4. Open the app and tap **Stop test**.

One more: a test of a full hour, unplugged, screen off, for battery.

## The results

Open a recording in the same screen.

| Row | What it means | What it decides |
|---|---|---|
| 95% came within | How soon nearly every redraw arrived | Above 15 s: use 25 m steps and alert at 40 m |
| Longest pause in the app | iOS stopped the app from running | Above about 5 s: background guidance is not reliable |
| Longest time without a position | Gaps in location, per way of travelling | Above 30 s: that kind of ride must follow the clock |
| 95% better than | Location error | Above 100 m: that kind of ride must follow the clock |
| Marks, phone locked | A button worked without unlocking | 0 after tapping: the buttons need another design |
| Battery | Start and end | Goal: 10% or less for an hour |

"Drawn on the iPhone" counts how often iOS asked the widget to draw. The Lock
Screen also shows how old the drawn update is, so a look at it confirms the count.

## Sharing a recording

Keep **Hide start and end** on. It leaves out every position within 200 m of where
the test began and ended. Recordings stay on the iPhone and are not backed up.
Delete one by swiping it.

A recording becomes a test fixture only with both ends hidden.

## Trying navigation itself

Start appears at the top right of a selected route. Use a Release build, because a
Debug build plans routes too slowly for real use. Run the scheme
`Verkeier (Release)` in Xcode, or install it from the command line. Both replace the
Verkéier on the iPhone:

```sh
xcodebuild -project Verkeier.xcodeproj -scheme Verkeier -configuration Release \
  -destination 'platform=iOS,name=IPHONE' -allowProvisioningUpdates \
  -derivedDataPath build/navigation build
xcrun devicectl device install app --device IPHONE \
  build/navigation/Build/Products/Release-iphoneos/Verkeier.app
```

Replace `IPHONE` with the iPhone's name. The field test screen itself stays in
Debug builds.

## Watching every situation without going outside

**Settings → Debug → Navigation simulator** plays 29 made-up trips in the real
navigation screens: every turn, a missed bus, the wrong bus, getting off too early,
new platforms, cancelled trains, a full vel'OH! station, no location, and more. The
blue dot, times and vehicles are simulated. The Live Activity, alerts and buttons are
the real ones.

It works in the simulator and in Debug builds on an iPhone, at home and at any
time. Release builds for an iPhone do not contain it. A trip of your own that is
under way or saved is never touched.

The bar marked **Simulated** has, from left to right: pause, jump to the next
moment, next scenario, speed, and stop. Tap its top edge to make it small. It
starts small when the text size is one of the accessibility sizes.

- **Auto** is slow when something happens and fast while waiting. 1×, 5× and 20×
  are fixed.
- **Taps for me**, in the same menu, takes a new route after about six seconds.
  Tap first to choose yourself, or turn it off.

To start with one at launch, set `NAVIGATION_SCENARIO` in the scheme's environment
variables to its id from `SimulationScenarios.swift`, such as `everything-wrong`,
or to `all`.

"See other routes" opens the real planner, with your real location and times.

### A real route in the simulator

A route you planned can also be played, at any time of the day. Set
`NAVIGATION_PLAYER` to a speed, such as 10, in the scheme's environment variables,
then start any route. `NAVIGATION_PLAYER_PROBLEM` adds `late`, `platform`,
`cancelled` or `missed` to the first ride, and `NAVIGATION_PLAYER_ACCESS` pretends
that location is `denied` or `reduced`.

## For developers

The scheme runs tests in the Release configuration, where this code does not
exist. Test it with:

```sh
xcodebuild -project Verkeier.xcodeproj -scheme Verkeier -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test \
  -only-testing:VerkeierTests/NavigationTestSummaryTests \
  -only-testing:VerkeierTests/NavigationTestStoreTests
```

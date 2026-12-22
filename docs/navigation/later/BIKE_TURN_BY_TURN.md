# Later: turn-by-turn on vel'OH! bikes

Status: **not planned for now** (21 December 2026). Navigation guides a rider from
station to station and shows the line, without announcing turns. This document
keeps what is needed to add turns.

Read `../NAVIGATION_PLAN.md` first. This builds on its engine and its Phase 5.

## What already works

- The routing data in the app supports bikes. No new data or server is needed. A
  4.4 km ride from Hamilius to Kirchberg took 7.6 ms and returned turns and cycle
  paths.
- The instruction types are the same as for walking, so `WalkGuidanceBuilder`,
  the symbols and the composer can be reused.
- After Phase 5 of the main plan, the ride's line already comes from bicycle
  routing.

## What it would look like

`BikeRide` and `LA-BikeRide` use the same panel as walking:

| Now | With turns |
|---|---|
| 1.9 km, Ride to Philharmonie | 120 m, Turn right onto Boulevard Royal |
| 7 free docks | Then straight on for 400 m |

The station and its free docks stay in the bottom sheet. The note "Turns are not
announced on a bike" goes away.

## What to build

1. **Guidance for bikes.** Add a transport argument to `WalkGuidanceProviding` and
   rename it `PathGuidanceProviding`. Bicycle type "city", moderate speed, low use
   of hills and big roads.
2. **Different numbers.** A bike covers 25 m in 6 seconds, so a second
   `NavigationTuning`:

   | Rule | Walking | Bike, to test |
   |---|---|---|
   | Alert before a turn | 25 m | 80 m, and again at 25 m |
   | Joined turns | 35 m | 60 m |
   | Off the path | 40 m, 8 s | 50 m, 6 s |
   | Distance steps | 10 m | 20 m below 300 m |

3. **Wording.** "Turn right onto the cycle path", "Walk your bike here", "At the
   roundabout, take the second exit". Five languages, with and without names.
   Roundabouts need a new symbol. They did not appear in the walking survey.
4. **Looking at the phone.** A rider cannot read a phone safely. Alerts matter
   more than the screen, and the Apple Watch plan makes this much better.
   Reconsider spoken directions for bikes only.
5. **Planning.** `BikeShareRoutePlanner` assumes 15 km/h and adds 2 minutes.
   Compare with the engine's own bicycle times, which include hills, and choose
   one. Kirchberg and the Pétrusse valley are the test cases.

## Check before starting

- [ ] One-way streets and contraflow cycle lanes on 20 known streets. A wrong
      instruction here is dangerous, not only annoying.
- [ ] Stairs, lifts and pedestrian zones. The Pfaffenthal lift takes bikes;
      stairs must never be used.
- [ ] Steep streets between the city and the valleys.
- [ ] Survey 600 random rides, as was done for walks, for the number of turns and
      missing names.
- [ ] Ride ten routes with a recorder before showing it to anyone.

## Done when

- No ride in the survey uses stairs or a street against its direction.
- Ten real rides finish without a wrong or late instruction.
- Every alert comes early enough to signal and turn.

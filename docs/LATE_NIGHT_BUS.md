# Late Night Bus (LNB) lines

Status: implemented (13 December 2026) in `verkeier-relay` (harvester and
supplement routes), MobilitéitKit (supplemental archives in the installer)
and the app (`MobiliteitGTFSService+NightBus.swift`). The relay still needs
its KV namespace and a deploy; MobilitéitKit still needs pushing.

## Problem

The national GTFS feed has no Late Night Bus lines. Neither
`gtfs-20261111-20261212.zip` nor `gtfs-20261209-20270702.zip` contains
`LNB NA` (Luxembourg → Niederanven) or any other commune-run night line. The
feed's six agencies are RGTR, AVL, CFL, TICE, Luxtram and SNCF; the commune
operators are missing. The commune city buses are missing for the same reason,
for example `CB NA1` and `CB NA2` in Niederanven.

So these lines have no line detail, no map trace, no search result and no
place in routing, even though they are often the only way home after midnight.

## Where the data lives

| Source | What it has | Fit |
| --- | --- | --- |
| **ATP OpenAPI (HAFAS)**, the API the app already uses through `verkeier-relay` | Full scheduled trips for all LNB lines, with operator codes (`CNA`, `CBD`, `CDU`, …), line IDs (`0308872079_LNBNA`), journey references, passlists and real time where available | **Use this.** Official, CC BY 4.0, already contracted and proxied |
| mobiliteit.lu website (`/wp-json/mobiliteit/v1/line-list?type[]=nuit`, `/departures`) | A list of 43 night lines (8 City Night Bus, 35 LNB-style), operators, communes, stop counts, line page URLs | Undocumented internal website API; useful only as a cross-check by hand |
| PDF timetables (`/wp-content/uploads/horaires-new/nightbus/NLB_<Commune>.pdf`) | Printed timetables | Last resort, for lines missing from HAFAS |
| Operator and commune sites (Emile Weber Nightlifebus, niederanven.lu) | Marketing pages, Night Card fare rules | Context only |

Checked against the live relay on 13 December 2026:

- At `Senningen, Um Kiem`, HAFAS lists `LNB NA` to
  `Senningerberg, Charlys Statioun` at 00:50, 01:50, 02:50 and 03:50 on the
  nights after Friday 18 and Saturday 19 December.
- One board at `Centre, F.D. Roosevelt` (Friday 23:30, 5 h, `passlist=1`) returns
  25 LNB lines: 222, BD, BE, BIMA, BS, DU, EA, FM, FW, GR, HE, JU, KAE, KR, LE,
  LM, LWS, MA, NA, ROE, SC, SG, ST, WBRS, WD, WL.
- Lines that do not touch Roosevelt (`LNB CBB`, `LNB CE`, `LNB PE`) need other
  seed stops. The four "Bus des communes" lines (NightHop, Nuetseil,
  Nuetseil Helperknapp, NLB Rosport-Mompach) show 0 stops on mobiliteit.lu and
  are probably not in HAFAS at all.
- HAFAS stop IDs differ from GTFS stop IDs: `Senningen, Um Kiem` is `302479001`
  in HAFAS and `000200507003` in GTFS. The app already matches them by name and
  distance (`LiveTransitService.resolvedStop`, `GTFSService.matchLiveStop`).

## What already works

`MobiliteitLiveTransitService.map` does not drop departures whose line is
missing from GTFS, so live stop boards already show LNB NA on Friday and
Saturday nights (verified with recorded boards in a temporary probe test).
Everything that reads the installed GTFS database needs the supplement below:
line detail, line search, offline schedules, trip detail and on-device
routing.

## Design: a supplementary feed built by the relay

The relay builds a small, standard GTFS supplement from ATP departure boards
and the app imports it into the same database as the national feed. Every
GTFS-based feature then picks the lines up with no special cases.

### Relay (`verkeier-relay/src/nightbus/`)

- A cron trigger runs every 30 minutes and harvests the stalest of 43 service
  nights (last night, which is harvested once, plus the next 42).
- Each night asks the departure board, 18:00 for 720 minutes, at 9 seed stops
  (`NIGHT_BUS_SEEDS` in `harvest.ts`): Roosevelt, Hamilius, Gare Centrale,
  Kirchberg Luxexpo, Ettelbruck, Colmar-Berg, Pétange, Kehlen and
  Junglinster. Together they reach all 30 LNB lines found on
  18 December 2026.
- Night operators are the operator codes of rows named `LNB …` or `NLB …`.
  They are rediscovered weekly from unfiltered boards. Otherwise each seed
  costs one board filtered with `operators=` and `passlist=1`, about
  100–200 KB at Roosevelt.
- A journey seen at several seeds keeps its longest pass list (merged by
  `JourneyDetailRef`). Times count from midnight of the service night, so
  01:10 the next morning is `25:10:00`.
- Stops use the national id, `000` plus the ATP main mast id. 433 of the 443
  stops harvested on 18 December exist in the national feed, so transfers
  work at shared stops. The other 10 are stops only LNB lines serve, and the
  supplement adds them.
- Supplement ids for agencies, routes, trips and services start with `lnb:`.
  Identical runs on several nights share one trip and one service.
- Nights are kept in the `NIGHT_BUS` KV namespace for 60 days. Each run
  rebuilds the ZIP and serves it at:
  - `/supplement/night-bus.json`: version, covered nights, lines, trips;
  - `/supplement/night-bus.zip`, with an `ETag`.

  An archive that would lose more than half its trips is held back for up
  to a week.
- One night (18 December) produced 89 trips on 30 lines, a 24 KB ZIP.

### MobilitéitKit

`GTFSArchiveInstaller.install(archiveAt:supplementalArchivesAt:databaseAt:generation:)`
imports supplements in the same transaction as the main archive:

- Agencies, stops and routes that already exist keep the national row.
- Calendars are merged.
- Trips and stop times are added.
- A trip id that is already taken fails the whole install and leaves the
  installed database untouched.

### App

`MobiliteitGTFSService` takes the relay URL (`API_PROXY_URL`). On each daily
check it reads `/supplement/night-bus.json` as well as the data.public.lu
catalogue:

- **The national feed changed:** download it, download the supplement,
  install both.
- **Only the supplement changed:** re-import the national ZIP that is now
  kept at `Application Support/Mobiliteit/national-gtfs.zip` (about 16 MB)
  with the new supplement, as a new generation.
- **No supplement** (no relay, 404, 503, a failed download or a failed
  import): install the national feed alone. A failed supplement never blocks
  the national timetable.

`GTFSLocalMetadata` records `supplementVersion` and `supplementLastNight`.

### Tests

- Relay: `tests/nightbus.test.ts`, with a reduced recorded board from
  Roosevelt for 18 December. It covers parsing, times past midnight,
  pass-list merging, operator discovery, GTFS output, the ZIP round trip,
  the scheduler with an in-memory KV, outage protection and the endpoints.
- MobilitéitKit: `SupplementalArchiveTests` covers shared stops and a
  journey from a national line onto a night line, and checks that a trip id
  collision is rejected.
- App: `NightBusSupplementImportTests` covers the first install, a
  supplement-only re-import, an unpublished supplement and a broken archive.
- One-off check with real data: the national ZIP plus the live supplement
  routes Roosevelt → Senningen Um Kiem on LNB NA, arriving 00:50, 01:50,
  02:50 and 03:50. This matches the live departure board.

### Known gaps

- No shapes yet: map traces for LNB trips have no geometry.
- `validThrough` covers the supplement's last night as well. If the national
  feed ran out before the supplement, the app would treat the timetable as
  current a few weeks too long.
- Lines run by a commune whose ATP operator code is not ASCII (`CKÄ`) pass
  through the harvester's direct ATP call, but not through the public relay
  route. **TODO:** confirm ATP accepts `operators=CKÄ` after deploying.
- The four "Bus des communes" lines (NightHop, Nuetseil, Nuetseil
  Helperknapp, NLB Rosport-Mompach) seem to be missing from HAFAS
  altogether.

## Alternatives considered

- **Parse the PDF timetables:** brittle layouts, manual updates and no stop
  coordinates. Use only for lines that HAFAS lacks.
- **Query HAFAS on demand in the app** (no supplement): would add LNB to
  line detail but not to routing, search or offline use. It would also cost
  many more requests per user.
- **Use the mobiliteit.lu website API:** undocumented, could change any time,
  and not covered by the ATP data licence.
- **Hand-entered static data:** goes stale and would break the rule against
  presenting fake data as production data.

## Open questions

- Does ATP allow derived, cached timetables? `DATA_SOURCES.md` already notes
  that caching terms must be agreed with ATP. **TODO:** confirm before shipping.
- Should the commune city buses (`CB NA1/NA2` and similar) come in with the
  same supplement? They are missing for the same reason, and the harvester
  would get them almost for free.

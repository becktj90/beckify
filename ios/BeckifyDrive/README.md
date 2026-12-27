# Beckify Drive

Native iPhone and iPad dashboard for a Bluetooth LE OBD-II adapter, plus a CarPlay scene. Bundle ID `com.beckify.drive`, display name **Beckify Drive**, iOS 17+.

The **Drive** tab in **Beckify** (`com.beckify.toolbox`) and the standalone **BeckifyDrive** app share the dashboard under `ios/Beckify/Drive`. Use the **Beckify** scheme for the combined app. Each app keeps its own preferences and saved trips.

The phone screen is the dense dashboard. CarPlay uses a `CPTabBarTemplate` with a `CPGridTemplate` Gauges tab and a `CPListTemplate` Readings tab, gauge detail cards, and a dashboard shortcut scene. There is no `WKWebView`.

## Using Drive without an adapter

Open **Drive** and tap **Allow Location** to use GPS speed. If permission was denied, use **Enable in Settings**. The phone shows a waiting message when speed is unavailable, even if earlier trip totals or estimates are present. The dashboard and CarPlay tiles use live OBD speed first, then live GPS. Only the detailed phone speed gauge can show a dimmed, labeled stale speed.

## Trips

While parked, tap the history icon in the toolbar or tap the phone dashboard’s Trip tile. After five seconds of movement, the review shows distance, elapsed time, moving average, peak speed and stops. A time bar separates movement, stops and missing readings. Drive needs the dashboard or CarPlay open to keep measuring.

- The review spans the first through last moving intervals. It excludes parking at either end. For each interval it uses the mean of the two speed readings. Below 2 km/h it adds stopped time and excludes that distance. The legacy running trip gauge still integrates all valid speeds.
- A stop needs three continuous seconds below that threshold to count. Invalid samples and gaps over eight seconds break continuity. Missing time within the trip stays visible and disables the comparison breakdown.
- **Save and start new trip** saves the summary locally, resets the trip gauges and opens the saved record. Use the same name to compare with the previous drive, or choose any saved drive. The comparison separates stopped time, extra distance at the reference pace, and the remaining change in moving time. After three complete drives with the same name, the report includes median elapsed and stopped times and the observed range of elapsed times.
- The journal holds 50 summaries and never evicts older ones automatically. Open a saved trip to delete it. No route or sensor trace is saved. Unsaved readings reset on a vehicle profile change or app termination.

## What it reads

Generic profile: SAE J1979 Mode 01 (speed, RPM, coolant, load, throttle, fuel level, 12 V module voltage, ambient, and PID 015B when the ECU answers). Fuel level is fuel level. PID 015B is hybrid battery remaining life, not state of charge.

Bolt EV and Bolt EUV share one published PID set:

- Displayed SoC `228334`, header `7E4`, A×100/255
- Pack temperature `22434F`, header `7E4`, A−40
- Capacity `2241A3`, header `7E4`, ((A×256)+B)/10 Ah (the revised 2020 scale)
- Remaining-life HD `2243AF`, header `7E4` — not a warranty state of health
- HV current `222414`, header `7E1`, signed 16-bit / 20
- Motor temperature `2228CB`, header `7E1`, A−40

Pack voltage is never decoded. Public pack-voltage scales disagree, and the one-byte charger voltage/current formulas top out below a real pack and a DC fast-charge current, so those requests are not sent. Power appears only as a labeled estimate (see the data policy below). Planning range appears only after displayed SoC is read and you type pack kWh and Wh/mi. 60 kWh and 65 kWh buttons are GM nominal assumptions, not measurements.

Decode and the 10-second CarPlay publish rule live in `BeckifyMath` (`OBDSessionMath`). Linux runs `swift test` there. This environment does not compile the iOS UI.

## Vehicles

| Profile | Dashboard | PIDs | Estimates |
|---|---|---|---|
| Generic OBD | Vehicle (coolant, load, throttle, fuel, ambient, 12 V, remaining life) + phone | Mode 01 | none |
| Generic EV | Speed hero + Vehicle (ambient, 12 V, battery remaining life 015B) + phone | Mode 01 | none (no HV current) |
| Ram 1500 2026 | Same as Generic OBD (speed and RPM dial, coolant, load, throttle, fuel, ambient, 12 V) + phone; no EV cards, no range | Mode 01 only, no Mode 22 | none (`VehicleFacts` only) |
| Bolt EV / Bolt EUV | Power / torque / regen hero, Battery, Motor, Power electronics, Energy & range, phone | Mode 01 + published Bolt Mode 22 | yes, from `VehicleSpec.bolt` |

Generic EV works on any EV that answers standard Mode 01. It never sends maker-specific requests, so charge, pack temperature, current, and every estimate stay off. To add a specific EV, add:

1. Its verified Mode 22 rows to `DriveSignalTable` (header, request, decode, range, source).
2. A `VehicleSpec` with sourced pack volts, wheel radius, mass, and drag (`DriveEstimateMath.swift`).
3. A `VehicleProfile` case that maps to both.

**Ram 1500 2026** is an ICE pickup, so it follows the same recipe without the EV steps: a `VehicleProfile` case (`ram1500_2026`) and a `VehicleFacts` entry instead of a `VehicleSpec`. It is generic to the model year, not a trim: the 3.6L Pentastar V6, 5.7L Hemi V8 and 3.0L Hurricane inline-6 (standard and High Output) are all 2026 options, so nothing engine-specific is entered. Verified and kept: the engine list, the factory tire sizes seen across trims (275/65R18, 275/55R20, 275/70R18, 285/45R22, 325/65R18), and Ram's published curb-weight range (about 4,820 to 6,440 lb across the lineup). Left unset: mass, drag, wheel radius, power, torque, fuel-tank size. Sources: ramtrucks.com FAQ and 2026 engine pages, Goodyear's 2026 Ram 1500 tire table, Edmunds' 2026 trim table (URLs in `VehicleFacts.ram1500_2026`). There are no Mode 22 rows and no EV pack or range estimates; the Adapter sheet hides the planning-range fields for it. Fuel level is the standard Mode 01 fuel-level PID that Drive already reads.

Nothing is added from guesswork. The Bolt EUV uses the Bolt EV spec because its own mass and drag are not entered.

## Dashboard layout

Gauges are sized from the screen, not fixed. `GaugeLayoutMath` (in `BeckifyMath`, tested) turns the viewport into the dial size and column count.

- Portrait: the hero dial is the full content width (capped at 55 % of the height). Cards sit below in as many columns as fit (170 pt minimum, 240 pt on wide screens, one column at accessibility text sizes).
- Landscape (phone or iPad): the dial takes a left pane as tall as the screen; the cards scroll in the right pane.
- The last row of cards stretches to the full width (`FillGridLayout`), so there is no empty cell.
- Speed, RPM, charge and card numbers scale with the dial or card width and with Dynamic Type (capped so they stay inside the ring). Arc thickness scales with the dial.
- CarPlay grid tiles and the Gauges card use larger digits, thicker segments and less padding.
- Accessibility labels and Reduce Motion behavior are unchanged.

## Data policy: measured vs estimated

This replaces the old "traction kW stays blank" rule.

- **Measured** values come straight from a PID or a phone sensor: displayed charge, temperatures, HV current, speed, 12 V, GPS, barometer. They are shown as read. Unknown is an em dash and a muted card, never a zero or a guess.
- **Estimated** values are allowed only when all three of these hold:
  1. They carry the **est.** badge.
  2. The card states the assumption.
  3. The constants live in `BeckifyMath` with a source comment and a test.

  Estimates use the violet `DriveTheme.estimated` token; measured values use `DriveTheme.measured`, so the two never look alike. Color is never the only cue: the badge is always there.
- Estimates today, with their assumptions (all in `DriveEstimateMath.swift` / `DriveInsightMath.swift`):

| Estimate | Built from | Assumption |
|---|---|---|
| Power kW, regen kW | HV current `222414` | 350 V nominal Bolt pack (96s × 3.65 V) |
| Wheel torque | power, OBD speed | 0.32 m wheel radius (215/50R17); no drivetrain loss; dash under 3 m/s |
| Efficiency Wh/mi | displayed-charge drop, GPS distance | the pack kWh you type; needs 1 % drop and 1 mi |
| Regen score | HV current sign, speed deltas | 1,696 kg (curb + driver), 350 V |
| Trip energy split | current, speed, altitude | 350 V, 1,696 kg; climate and conditioning share the "stopped" bucket |
| Weather-adjusted range | planning range, Open-Meteo, GPS course | AAA 2019 temperature curve; Cd 0.308, assumed 2.4 m² frontal area, Crr 0.009 |
| Grade | barometer or GPS altitude, GPS distance | fit over the last 200 m |
| Fast-charge ETA | pack temp trend | BU-410 window 5–45 °C (cell guidance, not GM's map) |
| Capacity trend | daily `2241A3` readings | straight-line fit; needs a month |

PID 015B is hybrid battery remaining life, not state of charge. Fuel level is fuel level. The PID set, headers, and decode formulas in `OBDSessionMath.swift` do not change for estimates.

## Phone dashboard

`Dashboard/DashboardView.swift` is the root. From the top:

1. **Link pill.** Adapter state and vehicle profile. Tap it to open the adapter sheet. Under it is the line CarPlay is showing.
2. **The big three** (Bolt profiles, `Dashboard/PowerHero.swift`):
   - **Regen state** banner: REGEN / DRIVE / IDLE from the sign of measured HV current, or a dash. During regen it shows the regen kW (est.).
   - **Power**: a semicircle centered on zero, with drive sweeping right in teal and regen left in green, plus retro seven-segment digits (`RetroDigits.swift`).
   - **Wheel torque**: retro digits and a bar centered on zero. Gauge scales round up from the session peak and are display scales, not limits.
3. **Charge and speed.** Combustion: speed inside an RPM arc. EV: displayed charge ring, speed, and Drive / Regen. Speed is OBD when it is read, else GPS, and says which.
4. **Card sections.** Combustion profiles get **Vehicle** (coolant, engine load, throttle, fuel, ambient, 12 V). Bolt profiles get:
   - **Battery:** HV current (signed bar centered on zero, drive vs regen color, 60 s trace), pack temp with a band gauge, capacity Ah, remaining life (HD), planning range.
   - **Motor:** motor temp (neutral gauge, no published limit), Drive / Regen from the sign of HV current only.
   - **Power electronics:** 12 V bus (Mode 01 `0142`, the accessory bus the DC-DC keeps up). Inverter temp, DC-DC output, and onboard charger are **Not reported by this vehicle** cards until a published, verified request exists.
   - **Energy & range** (estimates): efficiency, weather-adjusted range, regen score, trip energy, fast-charge temp, capacity trend.
5. **Phone sensors** (all profiles): GPS speed, altitude, heading, G-force, barometer, phone battery, grade, trip.

Every value has one of four states, from `DriveFreshness` in `BeckifyMath`: **live**, **stale** (over 5 s old, dimmed with its age), **out of range** (decoded outside the signal's plausibility range: dash and warning glyph, never the number), and **not reported** (dash). Values expire from the reading book after 20 s.

Thresholds live in `DriveThresholds` with their sources: displayed charge under 15 % (app convention), 12 V under 12.2 V / 11.9 V (lead-acid resting levels), and pack bands at 0 / 45 / 60 °C (generic Li-ion cell guidance, not GM limits). Motor, coolant, and oil temperature have no published limit, so they get no warning color.

HV current is measured in amps. Power, torque, and Wh/mi are estimates under the policy above.

### Weather

`Net/WeatherService.swift` asks Open-Meteo (`api.open-meteo.com`, no key) for current temperature, wind and rain. It runs only on Bolt profiles with Location allowed, and sends the location rounded to 0.01° (about 1 km). When there is no live fix, it can use the last GPS fix saved on the device if it is under two hours old; the same age limit applies to a fix retained in memory after backgrounding; Location permission is still required. Only the latest fix is retained, not a location history. It refreshes after 15 min or 10 km and retries no sooner than 2 min after a failure. The last reading is cached in UserDefaults. Older than 3 h, the card says so and stops adjusting range. The dashboard never waits on the network. Weather-adjusted range also works without weather: with no GPS fix, no network, or no Location permission, it uses the car's own outside-air temperature (OBD, when the car reports it) for the temperature term and leaves wind out (the tile reads "Temp only"). When it can't compute at all, the CarPlay tile says why instead of "Not read": "Needs charge", "Allow location", "Location off", "Waiting for GPS", "Loading" or "Offline".

The charger finder from the feature list is not built.

### Signal table

`BeckifyMath/DriveSignalTable.swift` lists every signal: name, header, request, decode, unit, valid range, and source. A test checks each row decodes the same as `OBDDecode`. Adding a verified Mode 22 PID takes an `OBDReading` case plus one table row; the Bolt live cycle requests it and `OBDDecode` decodes it through the table. Today that hook adds nothing, and the cycle is unchanged.

HV current sign: + leaves the pack (drive), − enters it (regen or charge). That matches the published signed decode and the existing regen test. Confirm it on a car.

### Phone sensors

`Sensors/PhoneSensorStore.swift`. Location (When In Use) and Motion & Fitness (barometer) are asked for only when the user taps a card's button. When denied, the card offers **Enable in Settings**. Sensors stop when the app leaves the foreground.

The G-force plot turns phone axes into car axes with the attitude (true-north frame) and the GPS course. It needs Location and some speed. Until then it says so instead of guessing which way the car points. It is smoothed, the trail is about 3 s, and the peak resets with a tap.

The trip adds up the best speed each second: OBD when live, else GPS. It drops gaps over 8 s and averages over moving time only.

### Settings and layout

The slider button opens **Dashboard**. It covers units (mph / km/h, °F / °C, kW / hp, Nm / lb-ft, defaulting to the region: US gets mph, °F, hp, and lb-ft; distance, altitude, and pressure follow the speed unit), appearance (Dark by default, or Match System), and the cards. **Edit** reorders cards within a section; toggles hide them. Everything is stored in UserDefaults on the device.

### Debug PID inspector

Debug builds add a ladybug button. It lists each table signal with its request, the last raw reply, the decoded value, and its age. It is compiled out of Release (`#if DEBUG`).

### Previews

`Dashboard/DashboardPreviews.swift` has fixture states: no adapter, partial data (generic), full Bolt EV, Bolt EV driving, Bolt EV regen, Bolt EV partial replies (stale, out of range, and missing), ICE generic, and light mode. The driving fixtures run 34 minutes of synthetic stops through the real estimators. Nothing scans or asks for permission.

### Files

```
BeckifyDrive/
  BeckifyDriveApp.swift          scenes; phone root is DashboardView
  DriveTheme.swift               adaptive tokens (surface, elevated, accent, regen, warning, critical)
  OBDBluetoothSession.swift      BLE session (unchanged apart from a debug-only raw reply log)
  CarPlayDriveScene.swift        CarPlay templates (unchanged)
  Dashboard/                     DashboardView, DashboardModel, PowerHero, RetroDigits,
                                 InsightCards, DashboardCards, MetricCard, SpeedHero,
                                 EVSections, GForceView, TripCard, AdapterSheet,
                                 DashboardSettingsSheet, DashboardLayoutStore,
                                 PIDInspectorSheet (debug), DashboardPreviews (debug)
  Sensors/PhoneSensorStore.swift Core Location, Core Motion, altimeter, battery
  Net/WeatherService.swift       Open-Meteo, cached, offline-tolerant
  Net/CabinAirService.swift      Outdoor air, suggestions, cabin filter log
BeckifyMath/Sources/BeckifyMath/
  DriveSignalTable.swift  DriveDashboardMath.swift  DriveMotionMath.swift  DashboardLayoutMath.swift
  DriveEstimateMath.swift DriveInsightMath.swift
```

## CarPlay

Entitlement stub: `BeckifyDrive/BeckifyDrive.entitlements` → `com.apple.developer.carplay-driving-task`.

Scene manifest: `BeckifyDrive/Info.plist` (`CPTemplateApplicationScene` and the dashboard scene).

CarPlay copy refreshes at most once every 10 seconds. CarPlay is a primary screen, not an extra. Its root has four tabs: **Gauges**, **Map**, **Readings** and **Car**. Map is Apple's `CPPointOfInterestTemplate`: the current destination and recent places as pins, each with a Directions button that opens Apple Maps on the car's screen. A driving-task app may not draw its own map, route or turns there, so destinations are picked in the phone's Map and Beckify's own guidance stops when Apple Maps takes over. Compare routes lists MapKit's routes with estimated kWh or gallons for the chosen vehicle and marks the most efficient (`RouteEfficiency`; from distance and average speed in traffic, not hills). Directions on a route that is not the fastest passes Apple Maps a via point on it (iOS 18.4+), which Maps treats as a stop. Pins refresh at most once a minute (`CarPlayMap`). Car shows the chosen vehicle and its specs, recent vehicles, and every catalog vehicle by make and model, paged to CarPlay's row limit (`CarPlayVehiclePicker`); a car that is not listed is typed in on the phone and then appears here. Choosing one changes the OBD profile and the range and economy figures together (`DashboardModel.choose`). Gas and hybrid cars that report a fuel level get a range from that vehicle's tank size and mpg. On iOS 26 and later, Gauges is a set of large cards (`CPListImageRowItemCardElement`), one reading each: a short label, a big number, its unit ("est." when estimated) and a level bar. They go in a single wrapping row, so CarPlay fills the display's real width; the app never works the width out itself (`CarPlayCardPacking`). `CarPlayCardFace` sets the words and the order: speed, charge or fuel, range and power first, and cards that come and go last. Before iOS 26 Gauges uses `CPGridTemplate` to fill the template area with eight retro gauge buttons on Bolt profiles: charge, power (est.), regen score, speed, range, weather-adjusted range (est.), efficiency (est.), and pack temperature. Generic profiles keep their six gauges (speed, RPM, coolant, fuel, 12 V, and outside temperature). CarPlay controls button placement, normally two rows of four for the eight-gauge cluster; exact spacing and size depend on the car. Driving-task apps can't draw a custom full-screen HUD. Artwork uses `CPGridTemplate.maximumGridButtonImageSize` at runtime on iOS 26; iOS 17/18 use the legacy 40-point size. Each button carries its full spoken reading for VoiceOver. The **Readings** tab gives the grouped list its own screen and list budget instead of squeezing it below the home gauges. A 2 s tick republishes (still at most every 10 s) so GPS speed, weather, and efficiency changes show without an OBD reply. On iOS 26, tapping a card opens that gauge's own readings as list rows (speed shows average, top speed and trip), refreshed on the same cadence; missing ones are left out. Earlier iOS opens the text view instead. The small grid tiles keep the 90s vacuum-fluorescent look. In the Readings tab (and under a gauge's own readings) every other reading appears as list rows, grouped Battery, Range and energy, Drive, Outside and link, as many as the car allows; "All readings" appears when some had to be left off. Range uses the pack size and Wh/mi you type, else this trip's measured Wh/mi, else published Bolt figures (65 kWh usable; EPA 259 mi Bolt EV, 247 mi Bolt EUV), marked "EPA default". **Driver score** (phone card and a CarPlay tile): a 0–100 smoothness score from the phone's G sensor (braking, launch and cornering peaks each second, lined up to the car by GPS course), vehicle speed (OBD, else GPS), and pedal movement when the car reports it. Over the comfort limits (0.15 g braking and launch, 0.20 g cornering) the excess builds penalty points that fade with a 90 s half-life, so one hard stop dents the score and smooth miles heal it. Tiers: Chauffeur (90+), Smooth, Steady, Spirited, Rough, Reckless (under 20). It shows nothing until 20 s of moving data, ignores time below 8 km/h, and falls back to the change in speed when the G sensor isn't lined up yet. It is a smoothness label only, not a safety or impairment test. The debug launch argument `-BeckifyDriveCarPlayPreview YES` shows an illustrative four-column grid and the detail artwork on the phone; it is not a screenshot of the actual CarPlay template; CI screenshots it as `carplay-tiles.png`. The dashboard shortcuts are charge and power (est.). CarPlay text uses the iPhone's region units (Settings → General → Language & Region): US is mph, °F, mi, and hp; metric regions get km/h, °C, km, and kW; the UK gets mph and °C. The phone dashboard's own unit toggles do not change CarPlay. Both CarPlay scenes attach to the shared `DashboardModel`, so the trip, efficiency, regen, grade, and weather estimators keep running with the phone locked in a mount (Location is "in use" while the CarPlay scene is up). There are no charger features. That is Apple’s driving-task limit (no live engine strip). The phone gauges update as PID replies arrive.

Trevor has to turn the capability on before a signed device build will succeed. Steps are in [`docs/APP_STORE.md`](docs/APP_STORE.md).

## Privacy

No account, no analytics, no OBD upload, and no location history. The latest GPS fix is saved on the device for the weather fallback above. The network calls are the Open-Meteo weather and air quality lookups and the US National Weather Service smoke check, which send a location rounded to about 1 km. Location and Motion & Fitness are optional and requested from a card. See [`docs/PRIVACY.md`](docs/PRIVACY.md).

## Mac

```bash
cd ios
xcodebuild \
  -project Beckify.xcodeproj \
  -destination 'generic/platform=iOS Simulator' \
  -scheme BeckifyDrive \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Team `9TR6R5LV8M` is already `DEVELOPMENT_TEAM`. Repo version is **1.0 (1)**.

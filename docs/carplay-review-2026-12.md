# CarPlay and Drive review, December 2026

The single record for this review. Line numbers refer to `main` at `83d2b9e`.

**Not verified on a car display.** Everything here comes from the code, unit tests, replays of real MapKit routes, and the iPhone simulator. No CarPlay display, simulated or real, was used. The Bolt still needs the test drive at the end of this page.

App Store Connect, signing, entitlements and background modes were not touched. The location permission text changes in 585.

## Pull requests

All are drafts waiting for Glimmer's review. Merge in the order 581, 582, 583, 585, 587; 585 contains the first three, and 587 is stacked on 585. 586 is based on `main` and can merge at any point. That combined branch builds and its 1,669 `BeckifyMath` tests pass.

| PR | What it does |
|---|---|
| [581](https://github.com/becktj90/beckify/pull/581) | Stops Beckify Drive crashing at launch once Location is allowed |
| [582](https://github.com/becktj90/beckify/pull/582) | Correct turn directions, and guidance that continues off the Map tab |
| [583](https://github.com/becktj90/beckify/pull/583) | CarPlay updates as soon as Apple's 10-second floor allows |
| [585](https://github.com/becktj90/beckify/pull/585) | Outdoor air quality card, recirculation and fresh-air suggestions, cabin filter log |
| [587](https://github.com/becktj90/beckify/pull/587) | Ray Delgado, a recorded navigation voice |
| [586](https://github.com/becktj90/beckify/pull/586) | Ray Delgado in Crew Talk, server side only |

## Decisions for Trevor

| Decision | Recommendation | Risk |
|---|---|---|
| Location keeps running while a route is active, even with the phone locked (582) | Accept | Uses more battery. Uses the `location` background mode Beckify already declares. |
| Update CarPlay early when something changes state, such as the adapter connecting | Wait | Apple's rule covers periodic refresh. Whether a state change is exempt is our interpretation, and App Review could disagree. |
| Live Activity on the CarPlay Dashboard | Best next step for a faster surface | Needs a widget extension with its own App ID and provisioning. |
| Switch to the navigation entitlement | Do not | Replaces the driving-task entitlement and would remove the gauges. |
| Add background audio so prompts play with the phone locked | Decide after the test drive | Changes `Info.plist` and draws App Review attention. |
| New location permission text (585) | Accept, or reword before the next submission | App Review reads it. It already named the weather lookup; it now adds air quality, smoke alerts and Apple Maps. |
| Air lookups on by default for every vehicle (585) | Accept | More drivers' rounded locations go to Open-Meteo, and in US areas with poor air to the National Weather Service. Turning off Air suggestions stops both. |
| Air suggestions under the driving-task entitlement (585) | Accept | They are short, need no interaction and relate to driving. Apple has not reviewed them, so rejection is possible. |
| Add the `location` background mode to Beckify Drive | Only if that app will ship | Changes `Info.plist`. Without it, GPS stops in the background. |

## Ray Delgado voice pack (586, 587)

| Item | Value |
|---|---|
| Voice ID | `DESKFuIe2uBJLpPcYIAH`, saved in ElevenLabs as "Ray Delgado" (audition A) |
| Model | `eleven_v4` |
| Text rendered | 6,064 characters across 30 takes, two per prompt |
| Credits | Account use rose by 3,151 (165,116 to 168,267), voice design included. 34,992 were left afterwards. |
| Recordings | 93: 83 fragments and 10 lines, 138 seconds |
| Size | 1.7 MB on disk |
| Loudness | -16.3 to -16.0 LUFS, trimmed at render time |

**How it behaves.** A prompt plays from the pack only when every part of it is recorded. Otherwise, or if playback fails, the system voice reads the whole prompt. Phones not set to English always get the system voice.

**Street names.** Removed on 2026-12-27 after the owner heard them in the car: a second voice was not cohesive, so `speaksStreetNames` is now `false`. Originally kept: the system voice says them straight after Ray on advance notices, and the turn itself is the maneuver alone. The stitched audio transcribed correctly, but nobody has listened to it. If the change of voice sounds broken, set `speaksStreetNames` to `false` in `pack.json` for maneuver-only.

**Choices to check**

- Ray is the default. Settings offers "Navigation voice: Ray Delgado / System".
- Arrival plays the fact ("you have arrived", or which side), then "There you are. Home safe. That's the whole job." at every destination, not only at home.
- The destination's name is no longer spoken at departure or arrival when Ray is on.
- The traffic line is recorded but unused: the app has no traffic-delay announcement, and the cabin-air traffic advice says something else.
- Smoke, fog, hot-cabin and long-recirculation advice stays in the system voice, because no recorded line says the same thing.
- Departure and off-route alternate between two lines.

**Crew Talk.** Ray is registered on the API server, with a translator prompt that forbids military wording and added profanity. He is live only after merge and deploy, and the app's crew picker does not list him: it needs portrait and talk sprites first.

**Checked.** 1,676 `BeckifyMath` tests; both app builds; API server tests and typecheck. A scripted simulator drive covered departure, the 1000, 400 and 150 m bands, the turn, one off-route event and arrival. The audio the pack played was captured and transcribed on device. The capture does not include the system voice.

**Not checked.** No human listen test, no car, no CarPlay head unit, no live call to the server's Ray voice.

## Refresh rate

**Apple's limit applies to every Beckify CarPlay screen.** The CarPlay Developer Guide (13 October 2026), driving task guideline 4, says: "Do not periodically refresh data items in the CarPlay UI more than once every 10 seconds (for example, no real-time engine data)." It makes no exception for lists, grids or dashboard shortcuts. Point-of-interest templates are slower still, at 60 seconds.

**Beckify was slower than the limit.** A free-running 1 s timer (`ios/Beckify/Drive/CarPlayDriveScene.swift:85` and `:521`) checked whether 10 s had passed, which added up to a second each time.

| | Gaps between updates |
|---|---|
| Before | 10.25, 11.00, 10.99, 10.00, 11.00 s |
| After (583) | 10.03, 10.02, 10.02, 10.02, 10.01 s |

These come from replaying both timers on a Mac, not from a car.

**What else 583 does within the rule:**

- Opening a gauge or "All readings" draws the values at that moment. This is a response to a tap, not a periodic refresh. Each screen then waits its own 10 s.
- Cards whose values did not change are reused. A typical 18-card refresh took 23 ms instead of 53 ms in the simulator (debug build).

### Routes to something faster

**Live Activity (recommended to explore).** From iOS 26, Live Activities appear on the CarPlay Dashboard, and the guide says the app "does not need to be a CarPlay app". The app can update one in the background but must start it in the foreground, and it lasts at most 8 hours. Apple does not publish a local update rate and discourages frequent updates, so measure it before promising a speed. Open PR [559](https://github.com/becktj90/beckify/pull/559) already contains a Drive Live Activity, but it conflicts with `main`.

**Navigation entitlement (not recommended).** The 10-second line is not in the navigation rules. However:

- An app cannot combine CarPlay entitlements in these categories, so `com.apple.developer.carplay-maps` would replace driving task.
- The app must be designed primarily for turn-by-turn directions.
- The base view may draw only the map, so gauges are not allowed there.
- Apple must approve the request, and the provisioning profile changes.

Asking for it could put the working driving-task entitlement in question.

**Dead ends.** A second scene, the dashboard shortcuts or a different template do not avoid the limit. All are part of "the CarPlay UI".

## Cabin air (585)

Drive shows outdoor air quality near the car and suggests when to recirculate and when to let fresh air in. Beckify cannot change or see the car's climate settings, so cards ask ("RECIRC?") and never report a status.

![Four cabin air cards: clean air, AQI 120, tunnel approach and fresh-air break](images/carplay-cabin-air-2026-12.png)

*Simulator preview of the CarPlay cards. The production suggestion code chose each state. This is not a CarPlay display.*

### Data sources

| Source | Used for | Limits |
|---|---|---|
| Open-Meteo air quality (CAMS) | AQI, PM2.5, PM10, ozone, pollen | A model, not a measurement. The grid is about 45 km outside Europe, so it cannot see smog on one road. Fetched at most every 30 minutes or 15 km. |
| US National Weather Service | Smoke alerts | Asked only in US areas when PM2.5 pushes AQI above 100. |
| Car or GPS speed | Slow traffic | Infers exhaust from low speed. |
| Route instructions | Tunnels | Finds only tunnels the directions name. MapKit does not mark tunnels. |

Both services are free and need no key. Open-Meteo's free tier is for non-commercial use and allows tip jars; **recheck this if Beckify ever charges or shows ads.** Settings credits Open-Meteo and Copernicus.

### Thresholds

All but the off levels and the smoke pattern can be changed in Drive settings, Cabin Air.

| Setting | Default | Why |
|---|---|---|
| AQI | On above 100, off at 85 | 100 is where the EPA scale becomes unhealthy for sensitive groups. The gap stops flapping. |
| PM2.5 | On above 35 µg/m³, off at 28 | Top of the EPA moderate band |
| Slow traffic | 10 mph or less on average for 4 minutes | Ignores red lights and parking. The value is a judgment; tune it in the car. |
| Tunnel | Within 800 m (fixed) | About 30 seconds at highway speed |
| Smoke | AQI above 150, mostly fine particles, or an alert that mentions smoke | Heavy city haze can look the same, so the text says "likely" |
| Fresh air | 25 minutes after the suggestion, if the air has cleared | From the brief |
| Repeat limit | 20 minutes | Prevents nagging |
| Pollen | Grass 20, trees 90, ragweed 50 grains/m³ | Start of "high" on the US National Allergy Bureau scale |
| Cabin filter | 22,500 miles or 24 months | Bolt manual. Miles count up to 6 times more in dirty air; that weighting is an estimate. |

### Decisions

- **A brief fresh-air suggestion comes at 50 minutes even if the air never clears.** Beckify suggested closing the cabin, so it should not leave it closed indefinitely.
- **Overlapping reasons are announced once.** Slow traffic during an AQI warning adds nothing, because the advice is the same. Smoke is the exception.
- **The card keeps a fixed place** instead of jumping forward, so other cards do not move under a driver's finger.
- **Voice is off by default** and stays silent during route guidance.
- **No carbon monoxide figure is requested or shown**, and Settings says Beckify cannot warn about it.
- **A future in-car sensor plugs into `CabinAirSensing`.** CO₂, PM2.5, humidity and temperature readings then replace the estimates.

### Cut or inactive

- **Pollen in the US:** the source covers Europe only. No free US source was found in this work.
- **Defog and hot-cabin suggestions:** the logic is tested, but no supported car reports cabin humidity or temperature, so they never appear.

### Not tested

A live smoke alert, spoken suggestions and a live drive. The simulator gave no valid GPS speed. A live air lookup did work and appeared on the phone card.

## Findings: defects fixed

1. **High: Beckify Drive crashes at launch once Location is allowed.** `ios/Beckify/Drive/Sensors/PhoneSensorStore.swift:176` turns on background location, but `ios/BeckifyDrive/Info.plist:9` does not declare that mode. Reproduced in the simulator, and fixed in 581. The main Beckify app declares the mode and is not affected.
2. **High: turn directions were one step off.** MapKit's text describes the maneuver at the end of a step; `DriveNavigationMath.swift` used it as the start. On real routes the text matched the bend at the step's end 12 of 12 times, and at its start 7 of 12. Fixed in 582.
3. **High: the banner always showed a right arrow**, even for "Turn left" (`ios/Beckify/Drive/Map/DriveMapView.swift:350`). Fixed in 582.
4. **High: guidance stopped off the Map tab.** GPS fixes reached it only through the view (`DriveMapView.swift:125`). Fixed in 582.
5. **Medium: the adapter did not reconnect after Bluetooth was turned off and on.** The session kept a peripheral iOS had invalidated, so `OBDBluetoothSession.swift:482` returned early. Fixed in 583; found from code, not tested with an adapter.
6. **Medium: closing one CarPlay scene could stop the other's sensors.** Both used the same client (`CarPlayDriveScene.swift:46` and `:492`). Fixed in 583; found from code.
7. **Medium: CarPlay refresh ran up to a second late.** Fixed in 583.
8. **Medium: "All readings" opened from a gauge made a third template level** (`CarPlayDriveScene.swift:345` then `:464`). Apple allows two through iOS 26.3 and three from 26.4. Fixed in 583; found from code.
9. **Low: urgent voice prompts waited behind older ones.** Fixed in 582.

## Findings: risks not fixed

1. **Medium: OBD speed is read once per polling cycle** (`OBDSessionMath.swift:196`), about 15 commands on the Bolt. Reading `010D` twice per cycle would freshen it. Measure the cycle time in the car first, because it slows every other reading.
2. **Medium: readings up to 20 s old look live on CarPlay** (`OBDSessionMath.swift:122`). Fix: dim or label cards older than about 5 s.
3. **Medium: the CarPlay scenes, voice and adapter lifecycle have no automated tests.** Fix: move the remaining decisions into `BeckifyMath`, as 583 does for timing.
4. **Medium: voice does not check the CarPlay prompt style.** The guide asks apps to check `promptStyle` before each prompt. `VoiceGuidance.swift:50` also activates audio synchronously, which can stall the interface.
5. **Low: poor GPS fixes can trigger a re-route.** `PhoneSensorStore.swift:331` accepts any valid horizontal accuracy. Fix: ignore fixes worse than about 50 m for off-route checks.
6. **Low: arrival needs a fix within 30 m of the end** (`DriveNavigationMath.swift:193`), so a large parking lot may never count as arrived.
7. **Low: the 0–60 tile may read as real-time performance data** to App Review. Trevor's call; it has not been raised by Apple as far as this review knows.

## Findings: polish

- Gauge cards shift position when a reading disappears, for example at a stop.
- Gentle maneuvers ("slight right", exits, "keep left") can show a straight arrow. The text and voice are right.
- Custom vehicles accept any Wh/mi above zero, but values under 50 are later ignored without a message. Decimal commas are rejected (`VehicleSelectionSheet.swift:159`).
- One catalog entry covers several battery sizes, such as the Leaf 2018–2026 at 40 kWh (`VehicleCatalog.swift:299`). Catalog figures were not checked against published sources.
- Voice mute resets each time. This matches `PRIVACY.md`, so it may be intended.
- The search region is reset on every GPS fix (`DriveMapModel.swift:101`).

## Verified good

- Card packing across display widths is covered by tests.
- Range inputs follow typed, then measured, then vehicle, then profile values. Tests cover this.
- Tesla stays out of the CarPlay catalog, and a test enforces it.
- Weather runs only on the Bolt EV and EUV profiles and rounds location to 0.01°, as `PRIVACY.md` says.
- Altitude is ignored unless GPS vertical accuracy is 15 m or better, which addresses the -48 ft reading.
- Missing readings are left out rather than shown as placeholder data.

## Engineering decisions

- **Three PRs, not one.** The crash, guidance and refresh fixes can be reviewed and reverted separately.
- **Maneuver arrows come from the route line**, not from parsing instruction text, so they work in any language.
- **Refresh timing lives in `BeckifyMath`** (`CarPlayPublishClock`), where it can be tested without CarPlay.
- **Dependencies added: none.**

## Deferred

- Everything under "risks not fixed" and "polish".
- Live Activity work, until Trevor decides on the extension.
- Viewing the CarPlay screens in the simulator's CarPlay window.

## Bolt test drive

Have a passenger do the checks, or do them parked. Use a build that contains all four PRs.

**Parked**

1. Connect CarPlay and open Beckify. Cards fill the width, nothing is clipped, and Driver Score labels do not overlap.
2. With the adapter unplugged, no card shows made-up OBD values.
3. Plug in the adapter. Speed changes its source to OBD, and charge matches the car.
4. Altitude is plausible or absent.
5. Open a gauge, then "All readings", then go back. Nothing freezes or closes.
6. Turn the phone's Bluetooth off for 10 seconds, then on. If CarPlay is wireless it will drop too. The adapter reconnects without opening the adapter sheet.
7. Show Beckify on the CarPlay Dashboard, then open and close the full app. The shortcuts keep updating.

**Driving**

8. Time five updates on one screen. Expect about 10 seconds each, never less.
9. Open a gauge while moving. It shows the current speed at once.
10. Start a route on the phone with at least three turns. Each arrow and prompt matches the turn, and the prompt comes before it.
11. Switch to the Drive tab mid-route. Prompts continue.
12. Lock the phone mid-route. Note whether prompts continue; this is not known.
13. Miss a turn on purpose. The route updates, and old prompts stop.
14. Play music. It gets quieter for each prompt and then recovers.
15. End the route. The phone's location indicator behaves as it did before the route.
16. The Outdoor air card appears and its AQI is close to a local report for the area.
17. In Drive settings, Cabin Air, set "AQI above" to 50 on a day above that. One "RECIRC?" card appears once you are moving, and it does not repeat. Set it back to 100.
18. In stop-and-go traffic, a "RECIRC?" card appears after several minutes, and none appears at an ordinary red light.
19. Route through a tunnel the directions name. The card appears before the entrance.

Record the iOS version, whether CarPlay was wired or wireless, and a photo of anything wrong.

For Ray: listen for a clear "fifteen" against "fifty", the join between Ray and the street name, volume against music, and that prompts still come through after a phone call and after CarPlay connects.

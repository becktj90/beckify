# CarPlay guidance: findings

Written after a retest in a Bolt: "It doesn't actually navigate, it just shows a map."

## What build 560 does

With directions running on the iPhone, the car's screen showed Apple's map with a pin, and "12.3 mi, arrive 3:40 PM" in the pin's details.

| Guidance state | Known on the phone | Sent to CarPlay |
|---|---|---|
| Next turn | Yes | No |
| Distance to the turn | Yes | No |
| Street name | Yes | No |
| Off route, finding a new route | Yes | No |
| Arrival | Yes | No |
| Distance left, arrival time | Yes | Yes, at most once a minute |

The chain broke in three places:

1. **The engine was not published to the car.** `CarPlayDriveScene` listened to the destination, the recent places and the routes. It never listened to `DriveMapModel.engine`, `phase` or `isRerouting`.
2. **Nothing could draw it.** The only map-related screen was a point-of-interest template, which Apple limits to one refresh every 60 seconds.
3. **Directions could not start from the car.** The Directions button opened Apple Maps, and that ended Beckify's own directions.

## What changed

- **Go** on a pin starts Beckify's directions.
- While they run, a **Turns** tab opens beside the Map tab, which stays (Apple allows a driving-task app five tabs). It appears as soon as the driver taps Go, while the route is still being found. It lists the next turn with its distance, the turn after that, the current road, and the distance left with the arrival time. It also shows "Finding a new route" and "You've arrived".
- The driver can end directions or hand the trip to Apple Maps from that tab.
- It refreshes on the same 10-second cadence as the other CarPlay screens.

## What the driving-task category does not allow

| Element | Rule (Apple's CarPlay Developer Guide) |
|---|---|
| A moving map, or the route drawn on it | Custom maps are not possible outside the navigation category. `CPMapTemplate` is a navigation template. |
| Turn cards, lane guidance | These are part of the navigation session, which needs `CPMapTemplate`. |
| Turns in the instrument cluster or head-up display | Navigation metadata, same category. |
| A countdown that ticks every second | "Do not periodically refresh data items in the CarPlay UI more than once every 10 seconds." |
| Typing an address on the car's screen | The search template is not offered to driving-task apps. |

**Consequence of the 10-second rule:** the screen can be up to 10 seconds behind, about 200 m at 45 mph. The spoken directions are on time.

**Open decision:** the rule is about *periodic* refreshes. A new turn, going off route and arriving are single events, so showing those at once may be acceptable. That is a reading of the rule, not something Apple states, so this change does not do it.

**Review risk of this change:** the guide does not say that a driving-task app may list turns, and it does not say that it may not. A reviewer could decide that this belongs in the navigation category.

## Should Beckify ask for the navigation entitlement?

Not requested here. This is for Trevor and Glimmer to decide.

**What it unlocks:** Beckify's own map on the car's screen with the route drawn, turn cards with a live countdown, lane guidance, the CarPlay Dashboard map, and turns in the instrument cluster of cars that support it.

**What Apple requires:** a request at developer.apple.com/carplay for `com.apple.developer.carplay-maps`, accepting the CarPlay Entitlement Addendum, and Apple's approval. The app must then:

- provide turn-by-turn directions with upcoming maneuvers;
- offer a panning button;
- stop at once when the system says another app has started directions;
- mix its voice correctly with the car's audio;
- have maps suitable for every country it is sold in.

**Risk for this app (judgment, not an Apple statement):**

- Beckify is a trade toolbox with a driving section. Apple may say it is not a navigation app.
- Reviewers would hold directions to the standard of a full navigation app. Beckify has no lane data, and MapKit's routes don't include it.
- The driving-task screens would need rework around a map as the base view.
- Until approval, nothing changes: the present build keeps its driving-task entitlement.

## Remaining trip and controls

Turns uses the same vehicle economy and prices as route comparison. It applies them to the distance and estimated time left on the current route. The amount and optional cost are estimates. A fresh battery or fuel level and known capacity are required to show the arrival reserve. During a reroute the estimate disappears until a route is available again.

A voice toggle controls the same setting as the iPhone map. Its label responds to a tap immediately. Periodic sensor updates still follow the ten-second interval. The list reserves room for Cancel, End directions or Done before adding optional rows.

### Repeating the Device Hub check

1. Build Beckify for a connected iPhone. Run `scripts/verify_carplay_entitlement.sh` on the signed app.
2. Launch the Debug build with `-BeckifyCarPlayDemo YES`. In Xcode’s Device Hub, select the USB-connected phone and choose Device → CarPlay Simulator. Open Beckify.
3. Confirm that Turns opens alongside Map. Tap the charge tile and return. Check the decreasing distance and energy estimate, toggle voice twice, and check the change of route followed by arrival and Done. The script feeds sample positions and gauge readings. It does not exercise a live MapKit route calculation or an adapter.
4. Relaunch without the argument. Check the live gauges, Map, Readings and Car. With an adapter, compare the arrival estimate against the phone and verify that losing the level reading removes the reserve on the next eligible refresh.

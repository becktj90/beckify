# Privacy Policy — Beckify Drive

**Product:** Beckify Drive (bundle ID `com.beckify.drive`)  
**Platforms:** iPhone, iPad, and CarPlay when the driving-task entitlement is enabled  
**Developer:** Trevor Beck  
**Contact:** trevorjohnbeck@gmail.com  
**Public URL:** https://beckify.com/privacy  
**Last updated:** 26 December 2026 (optional charge sharing in owner builds)

Beckify Drive is a separate app from Beckify Toolbox (`com.beckify.toolbox`). The public policy page covers both. This file is the Drive-specific text.

## What the app does

Beckify Drive connects to a Bluetooth Low Energy OBD-II adapter you choose (ELM327-class). It shows vehicle readings on the phone and, after Apple enables CarPlay for this bundle ID, on the CarPlay screen.

## What leaves the device

Nothing the app reads from the car is uploaded, with one exception that exists only in builds the owner sets up with a private key (House Explorer, below). There is no account, no analytics SDK, no advertising identifier, and no cloud OBD log.

The other network requests are the weather and air lookups (below). They carry a location rounded to about 1 km and nothing else: no vehicle data and no identifier.

- No analytics or crash-reporting SDKs
- No tracking
- No ads and no in-app purchases
- The app does not load beckify.com in a web view

Optional links you tap (https://beckify.com and `mailto:trevorjohnbeck@gmail.com`) open in the system browser or mail app.

## House Explorer (owner builds only)

A build made with a House Explorer key has a setting, **Share charge level with House Explorer**, which is on by default. While it is on and a Bolt profile is connected, the app sends the battery charge level, the estimated range and the time the reading arrived from the car to `home.beckify.com`, over HTTPS. It does this at most every 15 minutes during a drive, and again when the car stops answering. It sends no location, trip data, VIN or adapter identifier. Like any web request, it reaches the server with your IP address. Turn the setting off and nothing is sent.

A build without a key has no such setting and never makes this request.

## Bluetooth

Permission is requested when you open Beckify Drive, because the app’s job is the adapter session. The system sheet is Apple’s. The app scans for nearby BLE devices, connects to the one you pick, and reads ELM327 text replies.

Stored on this device only (`UserDefaults`):

- Vehicle profile (generic, Bolt EV, Bolt EUV, or Ram 1500 2026)
- Planning pack kWh and Wh/mi, if you type them
- The identifier of the last adapter, so the phone can reconnect
- Dashboard preferences: units, appearance, and which cards show in what order
- One battery-capacity reading per day (amp-hours and date) for the capacity trend chart
- The latest GPS fix and timestamp for the weather fallback
- The last weather reading described above

Deleting the app removes that store, subject to device backup. The adapter identifier is not sent to Beckify.

`bluetooth-central` background mode keeps the session alive while CarPlay is on screen and the phone is locked. Those bytes stay on the device, apart from the charge sharing described above.

## Saved trips

Drive saves a trip summary only when you choose **Save and start new trip**. Up to 50 summaries stay in the app’s local preferences, subject to device backup. Each contains an optional name, start time, duration, distance, moving and stopped times, stop count, longest stop and peak speed. Summaries contain no coordinates, route traces or adapter identifiers. Drive groups repeat trips by the name you entered. Open a saved trip and choose **Delete saved trip** to remove it.

## Location

Beckify Drive asks for Location **While Using the App** only when you tap a card that needs it (GPS speed, altitude, heading, G-force, or trip). It is not requested at launch, and every vehicle card works without it.

Location is used on the phone to show speed, altitude, heading, and grade, to add up the trip, and to tell forward from sideways on the G-force plot. Only the latest GPS fix and its timestamp are saved on this device for weather while a new fix is unavailable; the fallback expires after two hours and still requires Location permission. There is no map and no route history. Location stops when the app leaves the screen.

## Weather (network)

On Bolt profiles with Location allowed, the app asks Open-Meteo (open-meteo.com) for the current temperature and wind, to adjust the range estimate. The request sends a latitude and longitude rounded to two decimal places (about 1 km) over HTTPS, at most every 15 minutes or 10 km. It sends no vehicle readings, no account, and no device identifier. Like any web request, it reaches Open-Meteo's servers with your IP address. Their privacy terms are at https://open-meteo.com/en/terms.

Air quality and cabin air: on every vehicle profile, with Location allowed and **Air suggestions** on (the default), the app asks Open-Meteo (`air-quality-api.open-meteo.com`) for modelled outdoor air quality and, in Europe, pollen. The request sends a latitude and longitude rounded to two decimal places (about 1 km) over HTTPS, at most every 30 minutes or 15 km (after a failure, at most every 2 minutes). When that answer shows poor air from fine particles and smoke suggestions are on, it also asks the US National Weather Service (`api.weather.gov`) whether a smoke alert covers the same rounded point. Neither request sends vehicle readings, an account, or a device identifier. Like any web request, each reaches those servers with your IP address. The last air reading, your air settings, and the cabin filter record (change date and distance) are kept in UserDefaults on the phone. Turn off Air suggestions in Drive settings, Cabin Air, or deny Location, and no air request is made. Air data: Copernicus Atmosphere Monitoring Service, through Open-Meteo.

The last weather reading (temperature, wind, time, and that rounded location) is kept in UserDefaults so the card works offline. Deny Location and no weather request is made.

## Motion & Fitness

The barometer card asks for Motion & Fitness the first time you tap it. The app reads air pressure and altitude change on the phone. The G-force plot uses the motion sensors, which do not need that permission. Motion data is not stored or uploaded.

## Phone battery

The phone battery card reads the battery level the system already shows. It is not stored or uploaded.

## Vehicle data

Speed, temperatures, state of charge, current, and the other PIDs are processed on device to draw the gauges. Apart from the charge sharing described above, they stay on the device. They are not a diagnostic report and they are not sold or shared.

Planning range uses a pack size and Wh/mi you enter. Those numbers are assumptions, not a reading from GM. Power, torque, efficiency, regen score, trip energy, and weather-adjusted range are on-device estimates, labeled "est." in the app.

## Children’s privacy

The app is rated 4+ and does not collect data from anyone, including children.

## Contact

Questions: trevorjohnbeck@gmail.com
